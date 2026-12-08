"""Build material palettes for arena painting from materials.xml (vanilla) + the mod's custom materials.

Outputs (vendor/palette/, gitignored because they derive from game data):
  materials.json       every material: name, English name, wang color, look color, tags, durability, role hints
  noita_arena.gpl      curated arena palette  (GIMP / Aseprite / LibreSprite / Krita / Inkscape)
  noita_arena.txt      curated arena palette  (Paint.NET, max 96 colours)
  noita_arena.hex      curated arena palette  (Aseprite/Lospec .hex import)
  noita_all.gpl        every material colour  (GIMP-style; big)
and docs/generated/arena_palette.md (human reference table).

Fails (exit 1) if two materials share an RGB value that is used in the curated palette, if a custom material
collides with any vanilla material, or if a marker/reserved colour collides with a material.

Usage: .venv\\Scripts\\python tools\\arena\\palette.py
"""
from __future__ import annotations

import json
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from noita_paths import DOCS_GENERATED, MOD_FILES, PALETTE_DIR, load_english_strings, require_extracted_data  # noqa: E402

CURATED = HERE / "arena_palette.json"
MOD_MATERIAL_FILES = sorted((MOD_FILES / "materials").glob("*.xml"))


def norm_color(raw: str | None) -> str | None:
    """'ff353923 ' -> 'FF353923'; returns None for missing/invalid values."""
    if raw is None:
        return None
    s = raw.strip().upper().removeprefix("0X")
    if len(s) == 6:
        s = "FF" + s
    if len(s) != 8 or any(c not in "0123456789ABCDEF" for c in s):
        return None
    return s


def parse_materials(path: Path, source: str) -> list[dict]:
    root = ET.parse(path).getroot()
    out = []
    for el in root:
        if el.tag not in ("CellData", "CellDataChild"):
            continue
        g = el.find("Graphics")
        out.append({
            "name": el.get("name"),
            "parent": el.get("_parent"),
            "attrs": dict(el.attrib),
            "graphics_color": norm_color(g.get("color")) if g is not None else None,
            "texture": g.get("texture_file") if g is not None else None,
            "source": source,
            "file": str(path),
        })
    return out


def resolve(mats: list[dict], en: dict) -> dict[str, dict]:
    by_name = {m["name"]: m for m in mats}

    def get(m: dict, key: str, depth: int = 0):
        if key in m["attrs"]:
            return m["attrs"][key]
        if m["parent"] and m["parent"] in by_name and depth < 20:
            return get(by_name[m["parent"]], key, depth + 1)
        return None

    def look(m: dict, depth: int = 0):
        if m["graphics_color"]:
            return m["graphics_color"]
        if m["parent"] and m["parent"] in by_name and depth < 20:
            return look(by_name[m["parent"]], depth + 1)
        return None

    def texture(m: dict, depth: int = 0):
        if m["texture"]:
            return m["texture"]
        if m["parent"] and m["parent"] in by_name and depth < 20:
            return texture(by_name[m["parent"]], depth + 1)
        return None

    out = {}
    for m in mats:
        wang_raw = m["attrs"].get("wang_color")
        wang = norm_color(wang_raw)
        tags = get(m, "tags") or ""
        ui = (get(m, "ui_name") or "").strip()
        out[m["name"]] = {
            "name": m["name"],
            "ui_name": en.get(ui.lstrip("$"), ui.lstrip("$")) if ui.startswith("$") else ui,
            "wang": wang,
            "wang_raw": wang_raw,
            "rgb": wang[2:] if wang else None,
            "look": look(m),
            "texture": texture(m),         # path inside data.wak; previews tile it (local only, never shipped)
            "tags": tags,
            "cell_type": get(m, "cell_type"),
            "liquid_static": get(m, "liquid_static"),
            "liquid_sand": get(m, "liquid_sand"),
            "durability": get(m, "durability"),
            "hp": get(m, "hp"),
            "parent": m["parent"],
            "source": m["source"],
            "box2d": "[box2d]" in tags,
        }
    return out


def write_gpl(path: Path, title: str, entries: list[tuple[str, str]], columns: int = 8) -> None:
    lines = ["GIMP Palette", f"Name: {title}", f"Columns: {columns}", "#"]
    for rgb, label in entries:
        r, g, b = int(rgb[0:2], 16), int(rgb[2:4], 16), int(rgb[4:6], 16)
        lines.append(f"{r:3d} {g:3d} {b:3d}\t{label}")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> int:
    data = require_extracted_data()
    en = load_english_strings()
    curated = json.loads(CURATED.read_text(encoding="utf-8"))

    mats = parse_materials(data / "materials.xml", "vanilla")
    for f in MOD_MATERIAL_FILES:
        mats += parse_materials(f, "mod")
    table = resolve(mats, en)

    errors: list[str] = []
    warnings: list[str] = []

    # bad / missing wang colours
    for m in table.values():
        if m["wang_raw"] is not None and m["wang"] is None:
            warnings.append(f"{m['name']}: invalid wang_color {m['wang_raw']!r} (ignored)")

    # RGB collisions
    by_rgb: dict[str, list[str]] = {}
    for m in table.values():
        if m["rgb"]:
            by_rgb.setdefault(m["rgb"], []).append(m["name"])
    curated_names = [x["name"] for grp in curated["groups"] for x in grp["materials"]]
    for rgb, names in by_rgb.items():
        if len(names) > 1:
            srcs = {table[n]["source"] for n in names}
            msg = f"RGB {rgb} shared by {', '.join(names)}"
            if "mod" in srcs or any(n in curated_names for n in names):
                errors.append(msg)
            else:
                warnings.append(msg + " (vanilla pair, not in curated palette - harmless)")

    # markers / reserved must not collide with any material
    special = {v["rgb"].upper(): f"marker '{k}'" for k, v in curated["markers"].items()}
    special.update({k.upper(): "reserved colour" for k in curated["reserved"]})
    for rgb, what in special.items():
        if rgb in by_rgb:
            errors.append(f"{what} {rgb} collides with material(s) {by_rgb[rgb]}")

    # curated names must exist
    for n in curated_names:
        if n not in table:
            errors.append(f"curated material '{n}' not found in materials.xml or mod materials")
        elif table[n]["wang"] is None:
            errors.append(f"curated material '{n}' has no usable wang_color")

    PALETTE_DIR.mkdir(parents=True, exist_ok=True)
    (PALETTE_DIR / "materials.json").write_text(json.dumps({
        "materials": table,
        "markers": curated["markers"],
        "reserved": curated["reserved"],
        "curated": curated["groups"],
    }, indent=1), encoding="utf-8")

    cur_entries = []
    for grp in curated["groups"]:
        for x in grp["materials"]:
            m = table.get(x["name"])
            if m and m["rgb"]:
                cur_entries.append((m["rgb"], x["name"]))
    cur_entries += [(v["rgb"].upper(), f"MARKER:{k}") for k, v in curated["markers"].items()]
    write_gpl(PALETTE_DIR / "noita_arena.gpl", "Noita Kilpakentta - arena materials", cur_entries)
    (PALETTE_DIR / "noita_arena.hex").write_text("\n".join(rgb.lower() for rgb, _ in cur_entries) + "\n", encoding="utf-8")
    pdn = ["; Paint.NET palette - Noita Kilpakentta arena materials (order = arena_palette.json)",
           "; " + ", ".join(label for _, label in cur_entries)]
    pdn += [f"FF{rgb.upper()}" for rgb, _ in cur_entries[:96]]
    (PALETTE_DIR / "noita_arena.txt").write_text("\n".join(pdn) + "\n", encoding="utf-8")
    all_entries = sorted((m["rgb"], m["name"]) for m in table.values() if m["rgb"])
    write_gpl(PALETTE_DIR / "noita_all.gpl", "Noita - all materials", all_entries, columns=16)

    # human reference
    DOCS_GENERATED.mkdir(parents=True, exist_ok=True)
    md = ["# Arena palette (generated)", "",
          "Generated by `tools/arena/palette.py` from the installed game's `materials.xml` + `mods/noita_kilpakentta/files/materials/*.xml`.",
          "Paint these RGB values **exactly** (opaque, no anti-aliasing). The `.gpl/.hex/.txt` palette files are in `vendor/palette/`.",
          "", "| Group | Material | In-game name | Paint (RGB) | Durability | Notes |", "|---|---|---|---|---|---|"]
    for grp in curated["groups"]:
        for x in grp["materials"]:
            m = table.get(x["name"], {})
            md.append(f"| {grp['group']} | `{x['name']}` | {m.get('ui_name', '?')} | `#{m.get('rgb') or '??????'}` | "
                      f"{m.get('durability') or '-'} | {x.get('note', '')} |")
    md += ["", "| Marker / reserved | Paint (RGB) | Meaning |", "|---|---|---|"]
    md += [f"| marker `{k}` | `#{v['rgb'].upper()}` | {v['desc']} |" for k, v in curated["markers"].items()]
    md += [f"| reserved | `#{k}` | {v} |" for k, v in curated["reserved"].items()]
    (DOCS_GENERATED / "arena_palette.md").write_text("\n".join(md) + "\n", encoding="utf-8")

    print(f"{len(table)} materials ({sum(m['source'] == 'mod' for m in table.values())} from the mod); "
          f"curated palette: {len(cur_entries)} colours -> {PALETTE_DIR}")
    for w in warnings:
        print("warning:", w)
    for e in errors:
        print("ERROR:", e)
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
