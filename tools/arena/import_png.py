"""Import a hand-drawn arena PNG into the mod.

Paint with the palette from vendor/palette/ (pencil tool, no anti-aliasing). Mark each spawn point with ONE
pixel of the spawn marker colour (#FF00FF) where the player's feet should stand. Fully transparent pixels become air.

Usage (project root):
  .venv\\Scripts\\python tools\\arena\\import_png.py arenas_src\\hand\\my_arena.png --name "My Arena" --author Sam
  options: --id my_arena (default: file name)  --players 2 4  --tags small,caves  --keep-transparent  --dry

Writes mods/noita_kilpakentta/files/arenas/<id>/..., refreshes the index and renders arenas_src/previews/<id>.png.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from arenalib import arena_from_png, load_palette, rebuild_index, render_preview, validate, write_arena  # noqa: E402


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("png", type=Path)
    ap.add_argument("--id")
    ap.add_argument("--name")
    ap.add_argument("--author", default="unknown")
    ap.add_argument("--description", default="")
    ap.add_argument("--players", nargs=2, type=int, default=[2, 4])
    ap.add_argument("--tags", default="", help="comma separated")
    ap.add_argument("--keep-transparent", action="store_true", help="treat transparent pixels as 'keep existing' (not recommended)")
    ap.add_argument("--dry", action="store_true", help="validate + preview only")
    args = ap.parse_args()

    arena_id = (args.id or args.png.stem).lower().replace(" ", "_").replace("-", "_")
    pal = load_palette()
    arena, notes = arena_from_png(args.png, pal, arena_id, args.name or arena_id.replace("_", " ").title(),
                                  transparent_as_air=not args.keep_transparent)
    arena.author, arena.description = args.author, args.description
    arena.players = (args.players[0], args.players[1])
    arena.tags = [t.strip() for t in args.tags.split(",") if t.strip()]
    rep = validate(arena, pal)
    for n in notes:
        (rep.errors if n.startswith("ERROR") else rep.warnings).append(n.removeprefix("ERROR: "))
    rep.print(f"{arena.id} <- {args.png.name}")
    print(f"   preview: {render_preview(arena, pal)}")
    if not rep.ok:
        return 1
    if not args.dry:
        print(f"   wrote  : {write_arena(arena, pal)}")
        print(f"index  : {rebuild_index()}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
