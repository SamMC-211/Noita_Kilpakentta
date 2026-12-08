"""Small water pools for the arenas (0.3.20, user 2026-12-07: "Add pools of water to more maps (do this retroactively
without regenerating any of the maps if possible, some small pools to be able to put out fires would be nicer for
players)").

The arenas themselves are not touched (no regeneration, materials.png and the tiles stay as they are). For every designed
arena with little water of its own, this finds a few flat stretches of solid floor with open air above and writes:
  files/arenas/<id>/pools/pool_<k>.png   a small pixel scene: water where the pool is, #000000 ("keep what is there")
                                         everywhere else - stamped over the floor, it carves a basin full of water
  files/arenas/<id>/pools.lua            where they go (stamped coordinates, like arena.lua's)
The game stamps them right after the arena, and again with every clean-up stamp (scripts/arena/arena_loader.lua).
Re-run it after regenerating an arena (generate.py keeps these files, but the floor may have moved).

Usage (project root):
  .venv\\Scripts\\python tools\\arena\\add_pools.py               # every arena that needs some
  .venv\\Scripts\\python tools\\arena\\add_pools.py mossy_grotto   # just these
  .venv\\Scripts\\python tools\\arena\\add_pools.py --preview DIR  # also a picture per arena with the pools marked
  .venv\\Scripts\\python tools\\arena\\add_pools.py --clear ID     # remove an arena's pools
"""
from __future__ import annotations

import argparse
import json
import math
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from arenalib import AIR_RGB, KEEP_RGB, load_palette  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
ARENAS = ROOT / "mods" / "noita_kilpakentta" / "files" / "arenas"
MOD_PATH = "mods/noita_kilpakentta/files/arenas"

POOLS = 3                 # pools per arena (at most)
POOL_W = 26               # px of water across
DEPTH = 6                 # px deep in the middle (the basin's ends are shallower)
RIM = 3                   # px of solid floor kept on each side
FLOOR = 3                 # px of solid floor kept under the pool
CLEAR_H = 26              # px of open air above it (a player fits in and the water isn't buried)
MIN_APART = 150           # px between two pools
SPAWN_GAP = 18            # px from a spawn point
FEATURE_GAP = 40          # px from the arena's own hazards (orbs, turrets, fountains, saws, inflows, sea mines)
WATER_ENOUGH = 2000       # px of water of its own: an arena with this much needs no pools
SKIP = {"flooding_grounds": "it floods (water and polymorphine inflows)"}
FEATURE_KEYS = ("orbs", "turrets", "fountains", "saws", "streams", "seamines")


def basin_depths() -> list[int]:
    """The pool's depth per column: a basin, shallower at both ends."""
    out = []
    for i in range(POOL_W):
        edge = min(i, POOL_W - 1 - i)
        out.append(DEPTH - (2 if edge == 0 else 1 if edge == 1 else 0))
    return out


FLOORISH = ("solid", "wall", "powder")    # what a basin may be dug into (natural arenas have soil and grass on top)
BUMPS = 3                                 # px the floor may rise and fall along the pool


def find_spots(img: Image.Image, pal, avoid: list[tuple[int, int, int]]) -> list[tuple[int, int, float]]:
    """(x0, L, score) of every place a pool fits: x0 = its first water column, L = its water line (the top water row).

    The floor along the pool may be bumpy (natural terrain): the water line is the highest floor point under the
    water, dips below it fill with water, and the rims on both sides must reach at least that high - so the pool
    holds and no rock is left over the water."""
    w, h = img.size
    px = img.load()
    role = {}

    def r(x, y):
        c = px[x, y]
        v = role.get(c)
        if v is None:
            v = role[c] = pal.role_of(c)
        return v

    def floor(x, y):
        return r(x, y) in FLOORISH

    # every floor surface per column: a floor pixel with air right above
    surfaces: list[set[int]] = [set() for _ in range(w)]
    liquid_near = set()
    for x in range(w):
        for y in range(1, h):
            if floor(x, y) and px[x, y - 1] == AIR_RGB:
                surfaces[x].add(y)
            if r(x, y) == "liquid":
                liquid_near.add((x // 8, y // 8))
    span = POOL_W + 2 * RIM
    depths = basin_depths()
    spots = []
    for xl in range(1, w - span - 1):
        for ys in sorted(surfaces[xl]):
            if ys < CLEAR_H + 2 or ys > h - DEPTH - FLOOR - BUMPS - 2:
                continue
            # the surface of every column of the span, near ys
            prof = []
            for i in range(span):
                near = [y for y in surfaces[xl + i] if abs(y - ys) <= BUMPS]
                if not near:
                    break
                prof.append(min(near, key=lambda y: abs(y - ys)))
            if len(prof) < span:
                continue
            rims = prof[:RIM] + prof[-RIM:]
            water = prof[RIM:RIM + POOL_W]
            line = min(water)                              # the highest floor point under the water
            if max(rims) > line:                           # a rim lower than the water line: it would spill
                continue
            x0 = xl + RIM
            ok = True
            # under the water and its floor: diggable all the way (or the dips' air above their floor)
            for i, dep in enumerate(depths):
                x = x0 + i
                for y in range(line, line + dep + FLOOR):
                    if y >= water[i] and not floor(x, y):
                        ok = False
                        break
                if not ok:
                    break
            # the rims: floor from their top down past the pool's bottom
            if ok:
                for i in list(range(RIM)) + list(range(span - RIM, span)):
                    x = xl + i
                    if not all(floor(x, y) for y in range(prof[i], line + DEPTH + FLOOR)):
                        ok = False
                        break
            # open air over the water
            if ok:
                ok = all(px[x, y] == AIR_RGB for x in range(x0, x0 + POOL_W) for y in range(line - CLEAR_H, line))
            if not ok:
                continue
            cx, cy = x0 + POOL_W / 2, line
            if any(math.hypot(cx - ax, cy - ay) < gap for ax, ay, gap in avoid):
                continue
            if any((gx, gy) in liquid_near for gx in range((x0 - 8) // 8, (x0 + POOL_W + 8) // 8 + 1)
                   for gy in range((line - 8) // 8, (line + DEPTH + 8) // 8 + 1)):
                continue
            # lower floors first, flatter ones preferred (a pool where people walk and fight)
            spots.append((x0, line, line - 4 * (max(prof) - min(prof))))
    return spots


def choose(spots: list[tuple[int, int, float]], n: int) -> list[tuple[int, int]]:
    chosen: list[tuple[int, int]] = []
    for x0, y, _ in sorted(spots, key=lambda s: -s[2]):
        if all(math.hypot(x0 - cx, y - cy) >= MIN_APART for cx, cy in chosen):
            chosen.append((x0, y))
            if len(chosen) >= n:
                break
    return chosen


def clear(aid: str) -> None:
    d = ARENAS / aid
    shutil.rmtree(d / "pools", ignore_errors=True)
    (d / "pools.lua").unlink(missing_ok=True)


def build(aid: str, pal, preview_dir: Path | None) -> str:
    d = ARENAS / aid
    meta = json.loads((d / "arena.json").read_text(encoding="utf-8"))
    if meta.get("kind") == "wild":
        return "skipped: a wild arena (the game's own terrain)"
    if aid in SKIP:
        return "skipped: " + SKIP[aid]
    img = Image.open(d / "materials.png").convert("RGB")
    water_rgb = pal.rgb("water")
    water_static = pal.rgb("water_static")
    own = sum(c for c, rgb in (img.getcolors(1 << 24) or []) if rgb in (water_rgb, water_static))
    if own >= WATER_ENOUGH:
        clear(aid)
        return f"skipped: {own} px of water of its own"
    pad_x, pad_y = meta.get("pad", [0, 0])
    avoid = [(sx, sy, SPAWN_GAP) for sx, sy in meta.get("spawns", [])]
    for key in FEATURE_KEYS:
        for f in meta.get(key, []) or []:
            if isinstance(f, dict) and "x" in f and "y" in f:
                avoid.append((f["x"], f["y"], FEATURE_GAP))
    chosen = choose(find_spots(img, pal, avoid), POOLS)
    clear(aid)
    if not chosen:
        return "no flat solid floor with room above - no pools"
    (d / "pools").mkdir(parents=True, exist_ok=True)
    depths = basin_depths()
    lines = [f"-- GENERATED by tools/arena/add_pools.py (0.3.20): small water pools stamped over the arena {aid}",
             "-- (scripts/arena/arena_loader.lua). Coordinates: the stamped area's top-left, like arena.lua. Re-run the",
             "-- tool instead of editing.", "return {"]
    mark = img.copy() if preview_dir else None
    for k, (x0, y) in enumerate(chosen, 1):
        scene = Image.new("RGB", (POOL_W, DEPTH), KEEP_RGB)
        for i, dep in enumerate(depths):
            for j in range(dep):
                scene.putpixel((i, j), water_rgb)
        name = f"pool_{k}.png"
        scene.save(d / "pools" / name, optimize=True)
        lines.append(f"\t{{ x = {pad_x + x0}, y = {pad_y + y}, w = {POOL_W}, d = {DEPTH}, "
                     f"file = \"{MOD_PATH}/{aid}/pools/{name}\" }},")
        if mark is not None:
            for i, dep in enumerate(depths):
                for j in range(dep):
                    mark.putpixel((x0 + i, y + j), (60, 140, 255))
            ImageDraw.Draw(mark).rectangle((x0 - 6, y - 10, x0 + POOL_W + 5, y + DEPTH + 4), outline=(255, 230, 80))
    lines.append("}")
    (d / "pools.lua").write_text("\n".join(lines) + "\n", encoding="utf-8")
    if mark is not None:
        preview_dir.mkdir(parents=True, exist_ok=True)
        looks = Image.new("RGB", mark.size)
        lp, mp = looks.load(), mark.load()
        for yy in range(mark.size[1]):
            for xx in range(mark.size[0]):
                c = mp[xx, yy]
                lp[xx, yy] = c if c in ((60, 140, 255), (255, 230, 80)) else pal.look(c)
        looks.save(preview_dir / f"{aid}_pools.png")
    return f"{len(chosen)} pool(s): " + ", ".join(f"({x0},{y})" for x0, y in chosen)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("ids", nargs="*")
    ap.add_argument("--preview", type=Path)
    ap.add_argument("--clear", action="store_true", help="remove the pools of the given arenas")
    args = ap.parse_args()
    ids = args.ids or sorted(p.name for p in ARENAS.iterdir() if (p / "arena.json").is_file())
    if args.clear:
        for aid in ids:
            clear(aid)
            print(f"{aid}: pools removed")
        return 0
    pal = load_palette()
    for aid in ids:
        print(f"{aid:22s} {build(aid, pal, args.preview)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
