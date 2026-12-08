"""Generate arenas from JSON specs (arenas_src/specs/*.json) into the mod.

Usage (project root):
  .venv\\Scripts\\python tools\\arena\\generate.py arenas_src\\specs\\layer_mines.json
  .venv\\Scripts\\python tools\\arena\\generate.py --all            # every spec in arenas_src/specs
  .venv\\Scripts\\python tools\\arena\\generate.py spec.json --dry   # validate + preview only, don't write into the mod

Writes mods/noita_kilpakentta/files/arenas/<id>/{materials.png, arena.json, arena.lua}, refreshes arenas/index.lua and
renders arenas_src/previews/<id>.png. Exit code 1 if any arena fails validation (nothing is written for it).
Spec format: see docs/ARENA_TOOLING.md ("Spec reference").
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from arenalib import (ARENAS_SRC, build_from_spec, load_palette, rebuild_index, render_preview, validate,  # noqa: E402
                      write_arena, write_shared_assets)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("specs", nargs="*", type=Path)
    ap.add_argument("--all", action="store_true", help="build every arenas_src/specs/*.json")
    ap.add_argument("--dry", action="store_true", help="validate and preview only")
    args = ap.parse_args()
    specs = sorted((ARENAS_SRC / "specs").glob("*.json")) if args.all else args.specs
    if not specs:
        ap.error("give one or more spec files, or --all")
    pal = load_palette()
    failed = 0
    for sp in specs:
        spec = json.loads(sp.read_text(encoding="utf-8"))
        try:
            arena = build_from_spec(spec, pal, sp.resolve())
        except (ValueError, KeyError) as e:
            print(f"[FAILED] {sp.name}: {e}")
            failed += 1
            continue
        rep = validate(arena, pal)
        rep.print(f"{arena.id} <- {sp.name}")
        preview = render_preview(arena, pal)
        print(f"   preview: {preview}")
        if not rep.ok:
            failed += 1
            continue
        if not args.dry:
            out = write_arena(arena, pal)
            print(f"   wrote  : {out}")
    if not args.dry:
        print(f"shared : {write_shared_assets()}")
        print(f"index  : {rebuild_index()}")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
