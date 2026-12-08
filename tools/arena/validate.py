"""Validate arenas already built into the mod (and optionally re-render previews / rebuild the index).

Usage (project root):
  .venv\\Scripts\\python tools\\arena\\validate.py               # all arenas in mods/noita_kilpakentta/files/arenas
  .venv\\Scripts\\python tools\\arena\\validate.py layer_mines --preview
  .venv\\Scripts\\python tools\\arena\\validate.py --index       # just rebuild arenas/index.lua
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from arenalib import (ARENAS_DIR, load_built_arena, load_palette, rebuild_index, render_preview, validate,  # noqa: E402
                      write_arena, write_shared_assets)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("ids", nargs="*")
    ap.add_argument("--preview", action="store_true")
    ap.add_argument("--index", action="store_true", help="only rebuild index.lua")
    ap.add_argument("--rewrite", action="store_true",
                    help="re-write each arena's runtime files (arena.lua, tiles, lamps) from its arena.json + PNGs - "
                         "use after a tool update for arenas that have no spec (hand-drawn imports)")
    args = ap.parse_args()
    if args.index:
        print(rebuild_index())
        return 0
    pal = load_palette()
    dirs = [ARENAS_DIR / i for i in args.ids] if args.ids else sorted(p for p in ARENAS_DIR.iterdir() if (p / "arena.json").is_file())
    failed = 0
    for d in dirs:
        if not (d / "arena.json").is_file():
            print(f"[FAILED] {d.name}: not a built arena folder")
            failed += 1
            continue
        arena = load_built_arena(d)
        rep = validate(arena, pal)
        rep.print(arena.id)
        if args.rewrite and rep.ok:
            print(f"   rewrote: {write_arena(arena, pal)}")
        if args.preview:
            print(f"   preview: {render_preview(arena, pal)}")
        failed += 0 if rep.ok else 1
    write_shared_assets()
    print(f"index: {rebuild_index()}")
    print(f"{len(dirs) - failed}/{len(dirs)} arenas valid")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
