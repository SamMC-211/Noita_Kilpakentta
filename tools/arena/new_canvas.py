"""Create a starter canvas for hand-drawing an arena (unbreakable ring, air inside, a floor, spawn markers).

Usage (project root):
  .venv\\Scripts\\python tools\\arena\\new_canvas.py my_arena --size M --spawns 4
  -> arenas_src/hand/my_arena.png   (open it in Aseprite/LibreSprite/GIMP/Paint.NET with vendor/palette/noita_arena.*)

Sizes: S=420x240 (~1 screen), M=640x360 (~1.5 screens), L=848x480 (~2 screens) or --wh 700 400.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from arenalib import ARENAS_SRC, SIZE_CLASSES, load_palette  # noqa: E402


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("id")
    ap.add_argument("--size", default="M", choices=list(SIZE_CLASSES))
    ap.add_argument("--wh", nargs=2, type=int, help="explicit width height")
    ap.add_argument("--spawns", type=int, default=4)
    ap.add_argument("--border", type=int, default=8)
    ap.add_argument("--force", action="store_true")
    args = ap.parse_args()

    w, h = args.wh if args.wh else SIZE_CLASSES[args.size]
    out = ARENAS_SRC / "hand" / f"{args.id}.png"
    if out.exists() and not args.force:
        print(f"{out} exists (use --force to overwrite)")
        return 1
    pal = load_palette()
    img = Image.new("RGB", (w, h), pal.rgb("air"))
    d = ImageDraw.Draw(img)
    t = args.border
    wall = pal.rgb("nk_arena_wall")
    d.rectangle([0, 0, w - 1, t - 1], fill=wall)
    d.rectangle([0, h - t, w - 1, h - 1], fill=wall)
    d.rectangle([0, 0, t - 1, h - 1], fill=wall)
    d.rectangle([w - t, 0, w - 1, h - 1], fill=wall)
    floor_top = h - t - 24
    d.rectangle([t, floor_top, w - t - 1, h - t - 1], fill=pal.rgb("rock_static"))
    spawn = pal.markers["spawn"]
    n = max(2, args.spawns)
    for i in range(n):
        x = int(t + 24 + i * (w - 2 * t - 48) / (n - 1))
        img.putpixel((x, floor_top - 1), spawn)
    out.parent.mkdir(parents=True, exist_ok=True)
    img.save(out)
    print(f"created {out} ({w}x{h}); spawn markers are single #FF00FF pixels on the floor line")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
