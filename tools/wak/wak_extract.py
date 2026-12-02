"""List or extract Noita's data.wak archive into vendor/noita-data (read-only on the game install).

Format (uncompressed "WizardPak"):
  header  : u32 0, u32 file_count, u32 toc_end_offset, u32 0          (16 bytes, little endian)
  entries : u32 offset, u32 size, u32 name_len, name (UTF-8, e.g. "data/materials.xml")

Usage (from the project root):
  .venv\\Scripts\\python tools\\wak\\wak_extract.py                 # extract everything (skips unchanged files)
  .venv\\Scripts\\python tools\\wak\\wak_extract.py --list gun_     # list paths matching a regex
  .venv\\Scripts\\python tools\\wak\\wak_extract.py --filter "scripts/gun/" --force
  .venv\\Scripts\\python tools\\wak\\wak_extract.py --cat data/scripts/gun/gun_actions.lua

The extracted files are Nolla Games' copyrighted data: they stay local (vendor/ is gitignored) and
must never be committed or redistributed (Noita Modding Agreement).
"""
from __future__ import annotations

import argparse
import json
import re
import struct
import sys
import time
from pathlib import Path, PurePosixPath

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from noita_paths import NOITA_DATA, find_noita_dir  # noqa: E402


def read_toc(data: bytes) -> list[tuple[str, int, int]]:
    if len(data) < 16:
        raise ValueError("file too small to be a .wak archive")
    _zero, count, toc_end, _zero2 = struct.unpack_from("<IIII", data, 0)
    if count == 0 or count > 1_000_000:
        raise ValueError(f"implausible file count {count}")
    entries = []
    p = 16
    for _ in range(count):
        off, size, name_len = struct.unpack_from("<III", data, p)
        p += 12
        name = data[p:p + name_len].decode("utf-8", "replace")
        p += name_len
        if off + size > len(data):
            raise ValueError(f"entry {name!r} points outside the archive")
        entries.append((name, off, size))
    if p > toc_end:
        raise ValueError(f"table of contents overran its declared end ({p} > {toc_end})")
    return entries


def safe_rel_path(name: str) -> PurePosixPath:
    """Reject absolute paths, drive letters and '..' so extraction can't escape the output dir."""
    rel = PurePosixPath(name.replace("\\", "/"))
    if rel.is_absolute() or ":" in name or any(part in ("..", "") for part in rel.parts):
        raise ValueError(f"unsafe path in archive: {name!r}")
    return rel


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--wak", type=Path, help="path to data.wak (default: <Noita>/data/data.wak)")
    ap.add_argument("--out", type=Path, default=NOITA_DATA, help="output folder (default: vendor/noita-data)")
    ap.add_argument("--list", metavar="REGEX", help="list archive paths matching REGEX and exit")
    ap.add_argument("--cat", metavar="PATH", help="print one archive file to stdout and exit")
    ap.add_argument("--filter", metavar="REGEX", help="only extract paths matching REGEX")
    ap.add_argument("--force", action="store_true", help="overwrite files even if size matches")
    args = ap.parse_args()

    noita = None
    wak = args.wak
    if wak is None:
        noita = find_noita_dir()
        wak = noita / "data" / "data.wak"
    raw = wak.read_bytes()  # read-only access to the game install
    entries = read_toc(raw)

    if args.list is not None:
        rx = re.compile(args.list)
        for name, _off, size in entries:
            if rx.search(name):
                print(f"{size:>10}  {name}")
        return 0

    if args.cat is not None:
        for name, off, size in entries:
            if name == args.cat:
                sys.stdout.buffer.write(raw[off:off + size])
                return 0
        print(f"not found: {args.cat}", file=sys.stderr)
        return 1

    rx = re.compile(args.filter) if args.filter else None
    out_root: Path = args.out
    out_root.mkdir(parents=True, exist_ok=True)
    written = skipped = 0
    t0 = time.time()
    for name, off, size in entries:
        if rx and not rx.search(name):
            continue
        dest = out_root.joinpath(*safe_rel_path(name).parts)
        if dest.is_file() and dest.stat().st_size == size and not args.force:
            skipped += 1
            continue
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(raw[off:off + size])
        written += 1

    manifest = {
        "source": str(wak),
        "source_size": len(raw),
        "file_count": len(entries),
        "written": written,
        "skipped_unchanged": skipped,
        "filter": args.filter,
        "extracted_at": time.strftime("%Y-%m-%d %H:%M:%S"),
    }
    if noita is not None:
        for key, fname in (("branch", "_branch.txt"), ("version_hash", "_version_hash.txt")):
            f = noita / fname
            if f.is_file():
                manifest[key] = f.read_text(encoding="utf-8", errors="replace").strip()
    (out_root / ".manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(f"{len(entries)} files in archive; wrote {written}, unchanged {skipped} "
          f"-> {out_root} ({time.time() - t0:.1f}s)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
