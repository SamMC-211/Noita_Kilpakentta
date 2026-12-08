"""Arena music: build the mod's sound bank from the songs in <project>/music (0.3.18, CR-062).

    .venv\\Scripts\\python tools\\audio\\build_music.py            # check the songs, generate the FMOD project, build, install
    .venv\\Scripts\\python tools\\audio\\build_music.py --check    # only list what would be built (no FMOD needed)
    .venv\\Scripts\\python tools\\audio\\build_music.py --generate-only   # make build\\fmod_music\\noita-mods.fspro and stop
    .venv\\Scripts\\python tools\\audio\\build_music.py --install-only    # copy an already built bank into the mod
    .venv\\Scripts\\python tools\\audio\\build_music.py --clean     # take the music out of the mod again

Noita plays sound only from FMOD Studio banks, and the bank format is tied to the FMOD version: Noita 2025 runs FMOD
2.01.05, so the bank must come from FMOD Studio 2.01.05 (free; the download at fmod.com needs a free account). Point
this tool at its command-line builder with --fmod or the FMOD_STUDIO_CL environment variable if it isn't found under
C:\\Program Files\\FMOD SoundSystem\\FMOD Studio 2.01.05\\.

What it does
  1. Reads every song in music/ (.wav .ogg .mp3 .flac .aif/.aiff) - length, channels, sample rate - and the optional
     music/song_settings.txt (per-song volume change in dB, a title, or "off").
  2. Copies Nolla's FMOD template project (<Noita>\\tools_modding\\noita-fmod-project - read from your install, nothing
     of it goes into the mod) to build\\fmod_music\\ and adds, per song, one event music/nk_arena/<NN> in a new bank
     nk_music:
       - the song streamed from the bank (one SingleSound on the timeline, no loop)
       - its output on the game's own bus:/music (the template carries the game's bus GUIDs), so the game's Music
         volume applies to it - the same as the game's own music
       - a volume of -10 dB (the template's music events use the same) plus the song's own change
       - the volume automated by the parameter "intensity" (0..1, 40*log10 dB): the game sets it every frame through
         GameEntityPlaySoundLoop, which is how the mod's Music volume slider works (files/scripts/audio/music.lua)
  3. Runs FMOD Studio's command-line builder on that project.
  4. Copies the bank into mods/noita_kilpakentta/files/audio/ and writes the event mapping (nk_music_guids.txt, read by
     init.lua) and the playlist (nk_music_playlist.lua: ids, titles, lengths).
The GUIDs are derived from the song's id and file name, so rebuilding the same songs gives the same project.
package_mod.ps1 -NoMusic leaves the bank out of a zip (then nobody playing that zip hears music; nothing breaks).
"""
from __future__ import annotations

import argparse
import os
import re
import shutil
import struct
import subprocess
import sys
import uuid
import xml.etree.ElementTree as ET
from dataclasses import dataclass, field
from datetime import datetime
from glob import glob
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from noita_paths import MOD_FILES, PROJECT_ROOT, find_noita_dir  # noqa: E402

MUSIC_DIR = PROJECT_ROOT / "music"
SETTINGS_FILE = "song_settings.txt"
WORK = PROJECT_ROOT / "build" / "fmod_music"
AUDIO_OUT = MOD_FILES / "audio"
BANK_NAME = "nk_music"
EVENT_FOLDER = "nk_arena"                 # event:/music/nk_arena/01 ...
EXTS = {".wav", ".ogg", ".mp3", ".flac", ".aif", ".aiff"}
BASE_DB = -10.0                           # the template's music events sit at -10 dB
MAX_SONGS = 99
NS = uuid.UUID("6b9c1d1e-8f4a-4c5e-9a57-6e6b6b5f6d01")   # this project's GUID namespace

# the template's objects (Noita 2025-01-25's noita-fmod-project); looked up by class/name first, these are the fallback
TEMPLATE_IDS = {
    "master_event_folder": "{10e6d6ec-60e7-4ef7-bc59-7b52daafd30a}",
    "music_event_folder": "{25f5264c-bec2-4611-a130-93d39fdc7f56}",
    "master_bank_folder": "{4bb0a508-e74c-455d-9cab-f38f6313e76d}",
    "master_asset_folder": "{eb2a4d4a-1287-481b-8086-c8771a725107}",
    "master_param_folder": "{c03d01cf-62f6-0ef3-2c07-637e5abd50da}",
    "music_bus": "{4686115c-5062-400a-b903-d03d5c45527e}",
}
SERIAL = "Studio.02.01.00"


class MusicError(Exception):
    pass


# --------------------------------------------------------------------------------------------- reading the songs
@dataclass
class Song:
    path: Path
    channels: int
    rate: int
    seconds: float
    trim_db: float = 0.0
    title: str = ""
    off: bool = False
    sid: str = ""                         # "01".. (set when the list is final)
    asset: str = ""                       # file name inside the FMOD project's Assets folder
    guids: dict = field(default_factory=dict)


def _wav(f) -> tuple[int, int, float]:
    head = f.read(12)
    if head[:4] != b"RIFF" or head[8:12] != b"WAVE":
        raise MusicError("not a RIFF/WAVE file")
    ch = rate = block = None
    data = None
    while True:
        h = f.read(8)
        if len(h) < 8:
            break
        cid, size = h[:4], struct.unpack("<I", h[4:])[0]
        if cid == b"fmt ":
            body = f.read(size)
            _fmt, ch, rate = struct.unpack_from("<HHI", body, 0)
            block = struct.unpack_from("<H", body, 12)[0]
            if size & 1:
                f.read(1)
        elif cid == b"data":
            data = size
            f.seek(size + (size & 1), 1)
        else:
            f.seek(size + (size & 1), 1)
    if not (ch and rate and block and data is not None):
        raise MusicError("WAV without fmt/data chunks")
    return ch, rate, data / (rate * block)


def _ext80(b: bytes) -> float:
    """IEEE 754 80-bit extended (big-endian) -> float (AIFF sample rate)"""
    exp = ((b[0] & 0x7F) << 8) | b[1]
    mant = int.from_bytes(b[2:10], "big")
    if exp == 0 and mant == 0:
        return 0.0
    v = mant * 2.0 ** (exp - 16383 - 63)
    return -v if b[0] & 0x80 else v


def _aiff(f) -> tuple[int, int, float]:
    head = f.read(12)
    if head[:4] != b"FORM" or head[8:12] not in (b"AIFF", b"AIFC"):
        raise MusicError("not an AIFF file")
    while True:
        h = f.read(8)
        if len(h) < 8:
            break
        cid, size = h[:4], struct.unpack(">I", h[4:])[0]
        if cid == b"COMM":
            body = f.read(size)
            ch, frames = struct.unpack_from(">hI", body, 0)
            rate = _ext80(body[8:18])
            return ch, int(round(rate)), frames / rate
        f.seek(size + (size & 1), 1)
    raise MusicError("AIFF without a COMM chunk")


def _skip_id3(b: bytes) -> int:
    if b[:3] == b"ID3" and len(b) >= 10:
        size = (b[6] << 21) | (b[7] << 14) | (b[8] << 7) | b[9]
        return 10 + size + (10 if b[5] & 0x10 else 0)
    return 0


def _flac(b: bytes) -> tuple[int, int, float]:
    pos = _skip_id3(b)
    if b[pos:pos + 4] != b"fLaC":
        raise MusicError("not a FLAC file")
    pos += 4
    while pos + 4 <= len(b):
        btype, length = b[pos] & 0x7F, int.from_bytes(b[pos + 1:pos + 4], "big")
        if btype == 0:
            s = b[pos + 4:pos + 4 + length]
            rate = (s[10] << 12) | (s[11] << 4) | (s[12] >> 4)
            ch = ((s[12] >> 1) & 0x7) + 1
            total = ((s[13] & 0x0F) << 32) | int.from_bytes(s[14:18], "big")
            if not rate or not total:
                raise MusicError("FLAC without a length in its STREAMINFO")
            return ch, rate, total / rate
        if b[pos] & 0x80:
            break
        pos += 4 + length
    raise MusicError("FLAC without STREAMINFO")


def _ogg(b: bytes) -> tuple[int, int, float]:
    if b[:4] != b"OggS":
        raise MusicError("not an Ogg file")
    if b"OpusHead" in b[:256]:
        raise MusicError("Ogg Opus - FMOD Studio 2.01 imports Ogg Vorbis, not Opus (convert it to .ogg Vorbis or .wav)")
    i = b.find(b"\x01vorbis", 0, 512)
    if i < 0:
        raise MusicError("Ogg without a Vorbis header")
    ch = b[i + 11]
    rate = struct.unpack_from("<I", b, i + 12)[0]
    j = b.rfind(b"OggS")
    while j >= 0:
        if j + 14 <= len(b) and b[j + 4] == 0:              # stream structure version 0
            gran = struct.unpack_from("<q", b, j + 6)[0]
            if gran > 0:
                return ch, rate, gran / rate
        j = b.rfind(b"OggS", 0, j)
    raise MusicError("Ogg without a granule position")


_MP3_BR = {1: [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320],
           2: [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160]}
_MP3_SR = {3: [44100, 48000, 32000], 2: [22050, 24000, 16000], 0: [11025, 12000, 8000]}


def _mp3_header(b: bytes, i: int):
    if i + 4 > len(b) or b[i] != 0xFF or (b[i + 1] & 0xE0) != 0xE0:
        return None
    ver = (b[i + 1] >> 3) & 3            # 3 = MPEG1, 2 = MPEG2, 0 = MPEG2.5
    layer = (b[i + 1] >> 1) & 3          # 1 = Layer III
    bri, sri, pad = b[i + 2] >> 4, (b[i + 2] >> 2) & 3, (b[i + 2] >> 1) & 1
    if ver == 1 or layer != 1 or bri in (0, 15) or sri == 3:
        return None
    br = _MP3_BR[1 if ver == 3 else 2][bri] * 1000
    sr = _MP3_SR[ver][sri]
    spf = 1152 if ver == 3 else 576
    size = (144 if ver == 3 else 72) * br // sr + pad
    ch = 1 if (b[i + 3] >> 6) == 3 else 2
    return {"ver": ver, "sr": sr, "spf": spf, "size": size, "ch": ch}


def _mp3(b: bytes) -> tuple[int, int, float]:
    i = _skip_id3(b)
    limit = min(len(b), i + 65536)
    while i < limit and _mp3_header(b, i) is None:
        i += 1
    first = _mp3_header(b, i)
    if first is None:
        raise MusicError("no MP3 frame found")
    # Xing / Info (VBR and LAME CBR) or VBRI: the frame count is written down
    side = (32 if first["ch"] == 2 else 17) if first["ver"] == 3 else (17 if first["ch"] == 2 else 9)
    x = i + 4 + side
    if b[x:x + 4] in (b"Xing", b"Info"):
        flags = struct.unpack_from(">I", b, x + 4)[0]
        if flags & 1:
            frames = struct.unpack_from(">I", b, x + 8)[0]
            return first["ch"], first["sr"], frames * first["spf"] / first["sr"]
    if b[i + 36:i + 40] == b"VBRI":
        frames = struct.unpack_from(">I", b, i + 36 + 14)[0]
        return first["ch"], first["sr"], frames * first["spf"] / first["sr"]
    # otherwise count the frames
    frames, pos = 0, i
    while True:
        h = _mp3_header(b, pos)
        if h is None:
            break
        frames += 1
        pos += h["size"]
    return first["ch"], first["sr"], frames * first["spf"] / first["sr"]


def read_audio(path: Path) -> tuple[int, int, float]:
    ext = path.suffix.lower()
    if ext == ".wav":
        with path.open("rb") as f:
            return _wav(f)
    if ext in (".aif", ".aiff"):
        with path.open("rb") as f:
            return _aiff(f)
    b = path.read_bytes()
    if ext == ".flac":
        return _flac(b)
    if ext == ".ogg":
        return _ogg(b)
    if ext == ".mp3":
        return _mp3(b)
    raise MusicError(f"unsupported file type {ext}")


def title_from_name(name: str) -> str:
    stem = Path(name).stem
    stem = re.sub(r"^\s*\d{1,3}\s*[-._)]\s*", "", stem)          # "01 - Song", "03_song", "7. Song"
    stem = re.sub(r"[_]+", " ", stem).strip()
    return stem or Path(name).stem


def read_settings(music_dir: Path) -> dict[str, dict]:
    """music/song_settings.txt: '<file> = <dB> [| <title>]' or '<file> = off' -> { lowercase file: {...} }"""
    out: dict[str, dict] = {}
    p = music_dir / SETTINGS_FILE
    if not p.is_file():
        return out
    for n, raw in enumerate(p.read_text(encoding="utf-8-sig").splitlines(), 1):
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        if "=" not in line:
            raise MusicError(f"{SETTINGS_FILE} line {n}: expected '<file name> = <dB> [| <title>]' or '= off'")
        name, rhs = (s.strip() for s in line.split("=", 1))
        entry: dict = {}
        val, _, title = (s.strip() for s in rhs.partition("|"))
        if val.lower() == "off":
            entry["off"] = True
        elif val:
            try:
                entry["trim_db"] = float(val.replace("dB", "").replace("db", ""))
            except ValueError:
                raise MusicError(f"{SETTINGS_FILE} line {n}: '{val}' is not a number of dB (e.g. -3) or 'off'")
        if title:
            entry["title"] = title
        out[name.lower()] = entry
    return out


def collect(music_dir: Path) -> tuple[list[Song], list[str]]:
    if not music_dir.is_dir():
        raise MusicError(f"{music_dir} does not exist")
    settings = read_settings(music_dir)
    songs, problems = [], []
    files = sorted((p for p in music_dir.iterdir() if p.is_file() and p.suffix.lower() in EXTS),
                   key=lambda p: p.name.lower())
    known = {p.name.lower() for p in files}
    for name in settings:
        if name not in known:
            problems.append(f"{SETTINGS_FILE}: '{name}' is not a song in {music_dir.name}/")
    for p in files:
        try:
            ch, rate, sec = read_audio(p)
        except (MusicError, struct.error, IndexError, OSError) as e:
            problems.append(f"{p.name}: skipped - {e}")
            continue
        if sec < 1:
            problems.append(f"{p.name}: skipped - shorter than a second ({sec:.2f} s)")
            continue
        s = settings.get(p.name.lower(), {})
        songs.append(Song(path=p, channels=ch, rate=rate, seconds=sec, trim_db=s.get("trim_db", 0.0),
                          title=s.get("title") or title_from_name(p.name), off=s.get("off", False)))
    active = [s for s in songs if not s.off]
    if len(active) > MAX_SONGS:
        raise MusicError(f"{len(active)} songs - at most {MAX_SONGS}")
    for i, s in enumerate(active, 1):
        s.sid = f"{i:02d}"
        slug = re.sub(r"[^A-Za-z0-9]+", "_", s.path.stem).strip("_").lower()[:40] or "song"
        s.asset = f"nk_music_{s.sid}_{slug}{s.path.suffix.lower()}"
    return songs, problems


# --------------------------------------------------------------------------------------------- the FMOD project
def gid(*parts: str) -> str:
    return "{" + str(uuid.uuid5(NS, "/".join(parts))) + "}"


def _objects(xml_path: Path):
    try:
        root = ET.parse(xml_path).getroot()
    except ET.ParseError:
        return []
    return root.findall("object")


def _prop(obj, name):
    for p in obj.findall("property"):
        if p.get("name") == name:
            v = p.find("value")
            return v.text if v is not None else None
    return None


def _rel(obj, name):
    for r in obj.findall("relationship"):
        if r.get("name") == name:
            return [d.text for d in r.findall("destination")]
    return []


def template_ids(project: Path) -> dict[str, str]:
    """The template's folders and the music bus, found by class / name (fallback: TEMPLATE_IDS)"""
    ids = dict(TEMPLATE_IDS)
    meta = project / "Metadata"
    found = {}
    for xml in meta.rglob("*.xml"):
        for o in _objects(xml):
            cls, oid = o.get("class"), o.get("id")
            if cls == "MasterEventFolder":
                found["master_event_folder"] = oid
            elif cls == "MasterBankFolder":
                found["master_bank_folder"] = oid
            elif cls == "MasterAssetFolder":
                found["master_asset_folder"] = oid
            elif cls == "MasterParameterPresetFolder":
                found["master_param_folder"] = oid
            elif cls == "EventFolder" and _prop(o, "name") == "music":
                found.setdefault("_music_folders", []).append((oid, (_rel(o, "folder") or [None])[0]))
            elif cls == "MixerGroup" and _prop(o, "name") == "music":
                found["music_bus"] = oid
    for oid, parent in found.pop("_music_folders", []):
        if parent == found.get("master_event_folder", ids["master_event_folder"]):
            found["music_event_folder"] = oid
    ids.update(found)
    return ids


def _xml(objs: list[str]) -> str:
    return '<?xml version="1.0" encoding="UTF-8"?>\n<objects serializationModel="' + SERIAL + '">\n' + "".join(objs) + "</objects>\n"


def _o(cls: str, oid: str, props: dict | None = None, rels: dict | None = None) -> str:
    out = [f'\t<object class="{cls}" id="{oid}">\n']
    for k, v in (props or {}).items():
        if isinstance(v, bool):
            v = "true" if v else "false"
        out.append(f'\t\t<property name="{k}">\n\t\t\t<value>{_esc(str(v))}</value>\n\t\t</property>\n')
    for k, dests in (rels or {}).items():
        if isinstance(dests, str):
            dests = [dests]
        out.append(f'\t\t<relationship name="{k}">\n')
        for d in dests:
            out.append(f"\t\t\t<destination>{d}</destination>\n")
        out.append("\t\t</relationship>\n")
    out.append("\t</object>\n")
    if not props and not rels:
        return f'\t<object class="{cls}" id="{oid}" />\n'
    return "".join(out)


def _esc(s: str) -> str:
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def _fmt(v: float) -> str:
    return repr(round(float(v), 6))


# the volume follows "intensity" v as 40*log10(v) dB (the slider's 50% = -12 dB), -80 dB at 0
VOLUME_CURVE = [(0.0, -80.0), (0.02, -68.0), (0.05, -52.0), (0.1, -40.0), (0.2, -28.0), (0.35, -18.2), (0.5, -12.0),
                (0.7, -6.2), (0.85, -2.8), (1.0, 0.0)]


def event_xml(s: Song, ids: dict, folder: str, bank: str, preset: str) -> str:
    g = s.guids
    k = lambda role: gid("event", s.sid, s.path.name.lower(), role)  # noqa: E731
    ev = g["event"]
    mixer, master, mtrack = k("mixer"), k("master"), k("master_track")
    minput, minput_fx, minput_fader, minput_pan = k("input"), k("input_fx"), k("input_fader"), k("input_pan")
    mm_fx, mm_fader, mm_pan = k("master_fx"), k("master_fader"), k("master_pan")
    props_id, marker, gtrack, timeline, proxy = k("props"), k("markers"), k("group_track"), k("timeline"), k("proxy")
    group, g_fx, g_fader, g_pan = k("group"), k("group_fx"), k("group_fader"), k("group_pan")
    atrack, automator, curve, sound = k("auto_track"), k("automator"), k("curve"), k("sound")
    points = [k(f"point{i}") for i in range(len(VOLUME_CURVE))]
    vol = max(-80.0, min(10.0, BASE_DB + s.trim_db))
    objs = [
        _o("Event", ev, {"name": s.sid, "outputFormat": 1},
           {"folder": folder, "mixer": mixer, "masterTrack": mtrack, "mixerInput": minput,
            "automatableProperties": props_id, "markerTracks": [marker], "groupTracks": [gtrack],
            "timeline": timeline, "parameters": [proxy], "banks": [bank]}),
        _o("EventMixer", mixer, None, {"masterBus": master}),
        _o("MasterTrack", mtrack, None, {"mixerGroup": master}),
        _o("MixerInput", minput, None, {"effectChain": minput_fx, "panner": minput_pan, "output": ids["music_bus"]}),
        _o("EventAutomatableProperties", props_id),
        _o("MarkerTrack", marker),
        _o("GroupTrack", gtrack, None, {"automationTracks": [atrack], "modules": [sound], "mixerGroup": group}),
        _o("Timeline", timeline, None, {"modules": [sound]}),
        _o("ParameterProxy", proxy, None, {"preset": preset}),
        _o("EventMixerMaster", master, {"volume": _fmt(vol)}, {"effectChain": mm_fx, "panner": mm_pan, "mixer": mixer}),
        _o("MixerBusEffectChain", mm_fx, None, {"effects": [mm_fader]}),
        _o("MixerBusFader", mm_fader),
        _o("MixerBusPanner", mm_pan),
        _o("MixerBusEffectChain", minput_fx, None, {"effects": [minput_fader]}),
        _o("MixerBusFader", minput_fader),
        _o("MixerBusPanner", minput_pan),
        _o("AutomationTrack", atrack, None, {"automator": automator}),
        _o("SingleSound", sound, {"start": 0, "length": _fmt(s.seconds)}, {"audioFile": g["audio"]}),
        _o("EventMixerGroup", group, {"name": "song"},
           {"automators": [automator], "effectChain": g_fx, "panner": g_pan, "output": master}),
        _o("Automator", automator, {"nameOfPropertyBeingAutomated": "volume"}, {"automationCurves": [curve]}),
        _o("AutomationCurve", curve, None, {"parameter": preset, "automationPoints": points}),
    ]
    for pid, (pos, val) in zip(points, VOLUME_CURVE):
        objs.append(_o("AutomationPoint", pid, {"position": _fmt(pos), "value": _fmt(val)}))
    objs += [
        _o("MixerBusEffectChain", g_fx, None, {"effects": [g_fader]}),
        _o("MixerBusFader", g_fader),
        _o("MixerBusPanner", g_pan),
    ]
    return _xml(objs)


def generate(songs: list[Song], template: Path, work: Path) -> dict:
    """Copies the template to `work` and adds the bank, the folder, the parameter and one event per song."""
    if not (template / "noita-mods.fspro").is_file():
        raise MusicError(f"Nolla's FMOD template project is missing: {template}")
    if work.exists():
        shutil.rmtree(work)
    shutil.copytree(template, work, ignore=shutil.ignore_patterns("Build", ".cache", ".user"))
    ids = template_ids(work)
    meta = work / "Metadata"
    defined = defined_ids(meta)
    for key in ("master_event_folder", "music_event_folder", "master_bank_folder", "master_asset_folder",
                "master_param_folder", "music_bus"):
        if ids[key] not in defined:
            raise MusicError(f"the template has no {key} ({ids[key]}) - another Noita version? See this tool's notes.")
    bank, folder = gid("bank", BANK_NAME), gid("folder", EVENT_FOLDER)
    pfolder, preset, gparam = gid("param_folder"), gid("preset", "intensity"), gid("param", "intensity")
    written: list[Path] = []

    def write(sub: str, oid: str, text: str) -> None:
        p = meta / sub / f"{oid}.xml"
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text, encoding="utf-8")
        written.append(p)

    write("Bank", bank, _xml([_o("Bank", bank, {"name": BANK_NAME}, {"folder": ids["master_bank_folder"]})]))
    write("EventFolder", folder, _xml([_o("EventFolder", folder, {"name": EVENT_FOLDER},
                                          {"folder": ids["music_event_folder"]})]))
    write("ParameterPresetFolder", pfolder, _xml([_o("ParameterPresetFolder", pfolder, {"name": "nk_music"},
                                                     {"folder": ids["master_param_folder"]})]))
    write("ParameterPreset", preset, _xml([
        _o("ParameterPreset", preset, {"name": "intensity"}, {"folder": pfolder, "parameter": gparam}),
        _o("GameParameter", gparam, {"minimum": 0, "maximum": 1, "initialValue": 1}),
    ]))
    assets = work / "Assets"
    assets.mkdir(exist_ok=True)
    for s in songs:
        if s.off:
            continue
        s.guids = {"event": gid("event", s.sid, s.path.name.lower()), "audio": gid("audio", s.sid, s.path.name.lower())}
        shutil.copy2(s.path, assets / s.asset)
        write("AudioFile", s.guids["audio"], _xml([_o("AudioFile", s.guids["audio"],
            {"assetPath": s.asset, "isStreaming": True, "frequencyInKHz": _fmt(s.rate / 1000.0),
             "channelCount": s.channels, "length": _fmt(s.seconds)},
            {"masterAssetFolder": ids["master_asset_folder"]})]))
        write("Event", s.guids["event"], event_xml(s, ids, folder, bank, preset))
    problems = check_references(meta, written)
    if problems:
        raise MusicError("the generated project refers to objects that don't exist:\n  " + "\n  ".join(problems[:20]))
    return {"bank": bank, "folder": folder, "preset": preset, "ids": ids, "files": written}


def defined_ids(meta: Path) -> set[str]:
    out = set()
    for xml in meta.rglob("*.xml"):
        for o in _objects(xml):
            out.add(o.get("id"))
    return out


def check_references(meta: Path, files: list[Path]) -> list[str]:
    """Every <destination> in the files we wrote must be an object somewhere in the project; every id we wrote is new."""
    defined = defined_ids(meta)
    problems, seen = [], set()
    for xml in files:
        objs = _objects(xml)
        if not objs:
            problems.append(f"{xml.parent.name}/{xml.name}: not readable XML")
        for o in objs:
            oid = o.get("id")
            if oid in seen:
                problems.append(f"{xml.parent.name}/{xml.name}: id {oid} written twice")
            seen.add(oid)
            for r in o.findall("relationship"):
                for d in r.findall("destination"):
                    if d.text not in defined:
                        problems.append(f"{xml.parent.name}/{xml.name}: {o.get('class')}.{r.get('name')} -> {d.text}")
    return problems


# --------------------------------------------------------------------------------------------- FMOD Studio
def find_fmodcl(explicit: str | None) -> Path | None:
    for c in [explicit, os.environ.get("FMOD_STUDIO_CL")]:
        if c:
            p = Path(c)
            if p.is_dir():
                p = p / "fmodstudiocl.exe"
            if p.is_file():
                return p
    patterns = [r"C:\Program Files\FMOD SoundSystem\FMOD Studio 2.01*\fmodstudiocl.exe",
                r"C:\Program Files (x86)\FMOD SoundSystem\FMOD Studio 2.01*\fmodstudiocl.exe"]
    hits = []
    for pat in patterns:
        hits += glob(pat)
    hits.sort()
    exact = [h for h in hits if "2.01.05" in h]
    if exact:
        return Path(exact[-1])
    return Path(hits[-1]) if hits else None


def build_bank(fmodcl: Path, work: Path) -> Path:
    fspro = work / "noita-mods.fspro"
    out = work / "Build" / "Desktop" / f"{BANK_NAME}.bank"
    attempts = [[str(fmodcl), "-build", "-banks", BANK_NAME, str(fspro)], [str(fmodcl), "-build", str(fspro)]]
    last = None
    for cmd in attempts:
        print("  $ " + " ".join(f'"{c}"' if " " in c else c for c in cmd))
        r = subprocess.run(cmd, capture_output=True, text=True, errors="replace")
        log = (r.stdout or "") + (r.stderr or "")
        tail = "\n".join(log.strip().splitlines()[-25:])
        if tail:
            print("    " + tail.replace("\n", "\n    "))
        last = (r.returncode, tail)
        if r.returncode == 0 and out.is_file():
            return out
    raise MusicError(f"FMOD Studio's builder failed (exit {last[0]}). Open {fspro} in FMOD Studio 2.01.05 to see "
                     f"what it says, build there (File > Build), then run this tool with --install-only.")


# --------------------------------------------------------------------------------------------- the mod's files
def lua_str(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


def install(songs: list[Song], bank_file: Path, guids: dict) -> None:
    AUDIO_OUT.mkdir(parents=True, exist_ok=True)
    shutil.copy2(bank_file, AUDIO_OUT / f"{BANK_NAME}.bank")
    active = [s for s in songs if not s.off]
    lines = [f"{guids['bank']} bank:/{BANK_NAME}"]
    for s in active:
        ev = s.guids.get("event") or gid("event", s.sid, s.path.name.lower())
        lines.append(f"{ev} event:/music/{EVENT_FOLDER}/{s.sid}")
    (AUDIO_OUT / f"{BANK_NAME}_guids.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    stamp = datetime.now().strftime("%Y-%m-%d %H:%M")
    rows = [f'\t\t{{ id = "{s.sid}", event = "music/{EVENT_FOLDER}/{s.sid}", title = {lua_str(s.title)}, '
            f'seconds = {s.seconds:.2f}, file = {lua_str(s.path.name)} }},' for s in active]
    lua = ("-- GENERATED by tools/audio/build_music.py - do not edit. The arena songs in files/audio/nk_music.bank\n"
           "-- (files/scripts/audio/music.lua reads this list; the host's game picks from it, everyone plays its own copy).\n"
           "return {\n"
           f'\tbuilt = "{stamp}",\n'
           "\ttracks = {\n" + "\n".join(rows) + ("\n" if rows else "") + "\t},\n}\n")
    (AUDIO_OUT / f"{BANK_NAME}_playlist.lua").write_text(lua, encoding="utf-8")


def clean() -> None:
    for name in (f"{BANK_NAME}.bank", f"{BANK_NAME}_guids.txt", f"{BANK_NAME}_playlist.lua"):
        p = AUDIO_OUT / name
        if p.exists():
            p.unlink()
            print(f"removed {p.relative_to(PROJECT_ROOT)}")


# --------------------------------------------------------------------------------------------- main
def mmss(sec: float) -> str:
    return f"{int(sec // 60)}:{int(sec % 60):02d}"


def report(songs: list[Song], problems: list[str]) -> None:
    active = [s for s in songs if not s.off]
    print(f"{len(active)} song(s) in {MUSIC_DIR.relative_to(PROJECT_ROOT)}/" +
          (f" ({sum(s.seconds for s in active) / 60:.1f} min)" if active else ""))
    for s in songs:
        flag = "off" if s.off else s.sid
        trim = f"{s.trim_db:+.1f} dB" if s.trim_db else ""
        print(f"  {flag:>3}  {mmss(s.seconds):>6}  {s.channels}ch {s.rate / 1000:g} kHz  {trim:>8}  {s.title}  ({s.path.name})")
    for p in problems:
        print("  ! " + p)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--check", action="store_true", help="only list the songs (no FMOD Studio needed)")
    ap.add_argument("--generate-only", action="store_true", help="generate the FMOD project and stop")
    ap.add_argument("--install-only", action="store_true", help="copy an already built bank into the mod")
    ap.add_argument("--clean", action="store_true", help="take the music out of the mod")
    ap.add_argument("--fmod", help="path to fmodstudiocl.exe (FMOD Studio 2.01.05)")
    ap.add_argument("--music-dir", default=str(MUSIC_DIR), help="the songs (default: <project>/music)")
    args = ap.parse_args()
    try:
        if args.clean:
            clean()
            return 0
        songs, problems = collect(Path(args.music_dir))
        report(songs, problems)
        active = [s for s in songs if not s.off]
        if args.check:
            return 0
        if not active:
            print("No songs to build. Put .ogg / .mp3 / .wav / .flac files into music/ (see music/README.txt).")
            return 1
        template = find_noita_dir() / "tools_modding" / "noita-fmod-project"
        if args.install_only:
            bank_file = WORK / "Build" / "Desktop" / f"{BANK_NAME}.bank"
            if not bank_file.is_file():
                raise MusicError(f"no built bank at {bank_file} - build the project first")
            for s in active:
                s.guids = {"event": gid("event", s.sid, s.path.name.lower())}
            install(songs, bank_file, {"bank": gid("bank", BANK_NAME)})
        else:
            print(f"FMOD project: {WORK.relative_to(PROJECT_ROOT)} (from {template})")
            guids = generate(songs, template, WORK)
            if args.generate_only:
                print("Generated. Open build\\fmod_music\\noita-mods.fspro in FMOD Studio 2.01.05 to look or build there;"
                      " then run with --install-only.")
                return 0
            fmodcl = find_fmodcl(args.fmod)
            if not fmodcl:
                raise MusicError("FMOD Studio 2.01.05 not found. Install it (fmod.com > Download > FMOD Studio, "
                                 "older versions: 2.01.05; a free account is needed), or give --fmod <fmodstudiocl.exe>.")
            if "2.01" not in str(fmodcl):
                print(f"  ! {fmodcl} may not be FMOD Studio 2.01 - Noita needs banks from 2.01.05")
            bank_file = build_bank(fmodcl, WORK)
            install(songs, bank_file, guids)
        size = (AUDIO_OUT / f"{BANK_NAME}.bank").stat().st_size / (1024 * 1024)
        print(f"Installed: files/audio/{BANK_NAME}.bank ({size:.1f} MB), {len(active)} song(s). "
              "Restart Noita; package with tools\\setup\\package_mod.ps1 (-NoMusic for a zip without it).")
        return 0
    except MusicError as e:
        print(f"ERROR: {e}")
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
