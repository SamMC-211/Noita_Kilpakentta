"""Bouncing Saw Prism (CR-045). Writes arenas_src/specs/bouncing_saw_prism.json from the user's sketch (drawn_arena_mockups/Bouncing Saw Prism.png),
idealised to an exact symmetric layout, then check it: sightlines between spawns at FIGHT!, the passages a player and
a disc need, the saw spawner's room. Parameters at the top; run, look at the report, adjust, run again; then
  .venv\\Scripts\\python tools\\arena\\generate.py arenas_src\\specs\\bouncing_saw_prism.json
builds it into the mod."""
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools"))
sys.path.insert(0, str(ROOT / "tools" / "arena"))
import arenalib as al  # noqa: E402
import reach  # noqa: E402

W = H = 720
C = (W - 1) / 2                 # 359.5: the exact centre (pixel x <-> W-1-x)
R = 322                         # diamond: |x| + |y| <= R around the centre (tips 38 px from the canvas edge)
A = 112                         # inner box: wall centre lines at +-A
T = 10                          # wall thickness (inner box, fins)
L = 64                          # inner box: each wall runs +-L along its side (corner gaps from L to A)
FIN_OUT = 0.86                  # fins: from FIN_OUT * (edge midpoint) ...
FIN_IN = 0.67                   # ... inwards to FIN_IN * (edge midpoint), along the diagonal
PRISM = (22, 27)                # centre prism half-diagonals (x, y)
SAW = (-69, -75)                # saw spawner, relative to the centre (the sketch's grey saw)
LEDGE_H = 8
LEDGES = {                      # spawn ledges: (centre x, top surface y, half width), relative to the centre
    "top": (0, -214, 20),
    "left": (-224, 2, 22),
    "right": (224, 2, 22),
    "bottom": (0, 250, 25),
}
MAT = "templebrick_static"


def P(x, y):
    return [round(C + x, 1), round(C + y, 1)]


ops = [
    {"op": "polygon", "material": "air", "points": [P(0, -R), P(R, 0), P(0, R), P(-R, 0)],
     "_why": "the diamond hall (sketch: the brown outline)"},
]
# inner box: four walls with open corners
for name, (x, y, w, h) in {
    "top": (C - L, C - A - T / 2, 2 * L, T), "bottom": (C - L, C + A - T / 2, 2 * L, T),
    "left": (C - A - T / 2, C - L, T, 2 * L), "right": (C + A - T / 2, C - L, T, 2 * L),
}.items():
    ops.append({"op": "rect", "material": MAT, "x": round(x + 0.5), "y": round(y + 0.5), "w": round(w), "h": round(h),
                "_why": f"inner box, {name} wall"})
# fins along the diagonals, from the hall's wall inwards
mid = R / 2
for sx, sy, name in ((-1, -1, "top-left"), (1, -1, "top-right"), (-1, 1, "bottom-left"), (1, 1, "bottom-right")):
    x1, y1 = sx * mid * FIN_OUT, sy * mid * FIN_OUT
    x2, y2 = sx * mid * FIN_IN, sy * mid * FIN_IN
    # a thick line as a polygon (a rotated rectangle), so its ends are square and exactly symmetric
    dx, dy = x2 - x1, y2 - y1
    n = math.hypot(dx, dy)
    px_, py_ = -dy / n * T / 2, dx / n * T / 2
    ops.append({"op": "polygon", "material": MAT, "points": [P(x1 + px_, y1 + py_), P(x2 + px_, y2 + py_),
                                                              P(x2 - px_, y2 - py_), P(x1 - px_, y1 - py_)],
                "_why": f"fin, {name} (sketch: the short stub at the edge)"})
    # tie the fin into the wall: from FIN_OUT to the wall itself
    x0, y0 = sx * mid * 1.02, sy * mid * 1.02
    ops.append({"op": "polygon", "material": MAT, "points": [P(x0 + px_, y0 + py_), P(x1 + px_, y1 + py_),
                                                              P(x1 - px_, y1 - py_), P(x0 - px_, y0 - py_)]})
hx, hy = PRISM
ops.append({"op": "polygon", "material": MAT, "points": [P(0, -hy), P(hx, 0), P(0, hy), P(-hx, 0)],
            "_why": "the prism (sketch: the small diamond in the middle)"})
spawns = []
for name, (x, top, hw) in LEDGES.items():
    ops.append({"op": "rect", "material": MAT, "x": round(C + x - hw + 0.5), "y": round(C + top + 0.5),
                "w": 2 * hw, "h": LEDGE_H, "_why": f"spawn ledge, {name}"})
    spawns.append([round(C + x + 0.5) - (1 if x > 0 else 0), round(C + top + 0.5) - 1])
ops.append({"op": "saw", "x": round(C + SAW[0] + 0.5), "y": round(C + SAW[1] + 0.5), "every": 30, "first": 1,
            "_why": "the sketch's grey saw: Giga discs start here"})

spec = {
    "id": "bouncing_saw_prism",
    "name": "Bouncing Saw Prism",
    "author": "user sketch, built by Claude",
    "description": "A diamond hall of Holy Mountain brick around a stone prism. Giga discs bounce off every wall for the "
                   "whole fight - one at FIGHT!, one more every 30 seconds. Only black holes, the Luminous drill and the "
                   "biggest blasts break the brick.",
    "size": [W, H],
    "seed": 1501,
    "symmetry": "none",
    "border": {"material": "nk_arena_wall", "thickness": 8},
    "fill": MAT,
    "backdrop": "data/weather_gfx/background_crypt.png",
    "edge_textures": True,
    "ops": ops,
    "spawns": spawns,
    "tags": ["L", "temple", "gimmick", "saws"],
    "players": [2, 4],
    "notes": "Layout from the user's sketch arenas_src/drawn_arena_mockups/Bouncing Saw Prism.png (2026-12-05), made "
             "exactly symmetric: a diamond hall of templebrick_static (durability 14: black holes, white holes, the "
             "Luminous drill, Giga nuke and holy giga bomb break it), an inner box with open corners, four fins from "
             "the hall's walls towards the box corners, the prism in the middle, a spawn ledge in each tip. Op 'saw' "
             "(scripts/arena/saws.lua): the host launches the game's Giga disc from the sketch's saw spot at FIGHT! "
             "and one more every 30 s; every disc bounces for the whole fight at 250 px/s. Geometry: "
             "tools/arena/sketches/bouncing_saw_prism.py (R 322, box 112, fins 0.67-0.86 of the edge midpoint).",
}
out = ROOT / "arenas_src" / "specs" / "bouncing_saw_prism.json"
out.write_text(json.dumps(spec, indent=2) + "\n", encoding="utf-8")
print("wrote", out)

# ---- checks on the built canvas
pal = al.load_palette()
arena = al.build_from_spec(spec, pal, None)
img = arena.image
pxl = img.load()
print("spawns", arena.spawns, "saws", arena.extra.get("saws"))


def blocked(a, b):
    """True if a straight line between two points crosses anything but air"""
    (x1, y1), (x2, y2) = a, b
    n = int(max(abs(x2 - x1), abs(y2 - y1)))
    for i in range(n + 1):
        x = round(x1 + (x2 - x1) * i / n)
        y = round(y1 + (y2 - y1) * i / n)
        if pxl[x, y] != al.AIR_RGB:
            return True
    return False


names = list(LEDGES)
eyes = [(x, y - 6) for x, y in arena.spawns]           # roughly the head of a player standing there
for i in range(len(eyes)):
    for j in range(i + 1, len(eyes)):
        see = not blocked(eyes[i], eyes[j])
        print(f"sightline {names[i]:6s} <-> {names[j]:6s}: {'OPEN - they see each other' if see else 'blocked'}")
res = reach.check(img, pal, list(arena.spawns), False, reach.ROOMY_BOX)
print("reach (7x12 box):", reach.problems("prism", list(arena.spawns), res, "7x12") or "all spawns connected")


# narrowest gaps: shoot rays from each fin tip / wall end to find the clear width of the passages
def clearance(x, y):
    """largest r such that a circle of radius r around (x, y) is air"""
    for r in range(1, 80):
        for k in range(32):
            a = k * math.pi / 16
            xx, yy = round(x + r * math.cos(a)), round(y + r * math.sin(a))
            if pxl[xx, yy] != al.AIR_RGB:
                return r - 1
    return 80


tip = (C - mid * FIN_IN, C - mid * FIN_IN)
end_top = (C - L, C - A)
end_left = (C - A, C - L)
for nm, (a, b) in {"fin tip - top wall end": (tip, end_top), "fin tip - left wall end": (tip, end_left)}.items():
    mx, my = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
    print(f"{nm}: centre distance {math.hypot(a[0] - b[0], a[1] - b[1]):.0f} px, clear radius at the middle "
          f"{clearance(mx, my)} px")
sx, sy = arena.extra["saws"][0]["x"], arena.extra["saws"][0]["y"]
print(f"saw spawner clear radius {clearance(sx, sy)} px")
rep = al.validate(arena, pal)
rep.print(arena.id)
