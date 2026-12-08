"""Flooding Grounds (CR-046, reworked in CR-047). Writes arenas_src/specs/flooding_grounds.json from the user's sketch
(arenas_src/drawn_arena_mockups/Flooding Grounds.png, 931x667) at 1.5x, made exactly symmetric (mirror_x: only the
left half is drawn here), then checks it: sightlines between spawns at FIGHT!, the way from every spawn to every other
and into every part of the mine, the oil tank's seal, the flood basin. Parameters at the top; run, look at the report
and the preview, adjust, run again; then
  .venv\\Scripts\\python tools\\arena\\generate.py arenas_src\\specs\\flooding_grounds.json
builds it into the mod.

The sketch, bottom to top:
  * green floor and hills = a lush (Underground Jungle) ground; the purple rectangles = 4 spawns (two on the hilltops
    at the edges, two on the floor by the central mound);
  * brown cups = 5 floating temple-brick platforms (2 upper, 3 lower), ornate like the Holy Mountain;
  * brown pipes = 2 hollow temple-brick pipes from the side walls towards the middle; purple arrows = chaotic
    polymorphine pours in at the outer end inside each pipe from ~10 s after FIGHT!, out of the mouths and onto the
    platforms, and floods the lush bottom (op "stream"). CR-047: much narrower - room for a player and a bigger
    creature, no more - and their tops come down, so the gap under the mine is bigger;
  * green line above the pipes = a jungle bank growing over them (lowered with the pipes' tops);
  * grey = a mine hanging from the ceiling. CR-047 ("more of a mineshaft feel of generation"): its inside is
    generated like the game's Mines - a coarse map of 10 px cells (the scale of the game's own wang tiles) made organic
    by the "cells" op: galleries that wander and change height, chambers, chimneys and drops between the levels, lumps
    on ceilings and floors, timber frames in the back wall, and the Mines' own back wall painted in by the mod at
    start-up. Kept from the sketch: the stepped outline with doorways on its steps, the two tips with the entrance slot
    between them;
  * yellow = a big oil tank in the mine's middle (temple brick above and below, wooden columns at the sides - burn them
    and the oil pours down the shafts beside it and out through the slot);
  * red circles on dotted lines = the Mines' hanging sea mines on chains, under the mine's two tips (op "seamine"):
    stepping stones up to the slot."""
import json
import math
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools"))
sys.path.insert(0, str(ROOT / "tools" / "arena"))
import arenalib as al  # noqa: E402
import reach  # noqa: E402

W, H = 1400, 1000
MID = W // 2                    # 700: the left half is x 0..699 (mirror_x copies it onto 700..1399)
B = 8                           # border ring

# materials
BRICK = "templebrick_static"            # durability 14: black holes, the Luminous drill, the biggest blasts
TRIM = "templebrick_thick_static"       # the Temple of the Art's brick: bands, rims, flanges
SMOOTH = "templebrick_noedge_static"    # pipe floors (no rough edge pixels for the stream to snag on)
MOSSY = "templebrick_moss_static"       # pipe tops under the jungle bank
STUD = "templerock_static"
JUNGLE = "sand_static_rainforest"       # the Underground Jungle's ground
ROCK = "rock_static"                    # ordinary mine rock (diggable)
WOOD = "wood_static"                    # burns; blasts and strong digging spells break it
WOOD_V = "wood_static_vertical"
OIL = "oil"
FLOOD = "magic_liquid_random_polymorph"  # chaotic polymorphine

# --- the mine hanging from the ceiling (left half). Its outline from the sketch: a stepped mass joined to the
# ceiling, a doorway in each step's face, two tips at the bottom with the entrance slot between them.
CELL = 10                       # the cell map's grain (the game's wang tiles are 10 px a pixel too)
GW, GH = MID // CELL, 42        # 70 x 42 cells: x 0..699, y 0..419
SIL = [(176, 0), (198, 26), (210, 62), (216, 100), (258, 100), (258, 192), (428, 192), (428, 272), (508, 272),
       (508, 312), (560, 332), (610, 362), (642, 388), (662, 408), (674, 392), (674, 300), (MID, 300), (MID, 0)]
SLOT_X = 674                    # the slot between the tips: x SLOT_X..W-1-SLOT_X, open below y 300
SHAFT = (600, 627)              # the shaft beside the tank (x from..to, exclusive): A gallery down to C gallery
SHAFT_Y = (125, 297)
TANK_BOX = (627, 136, 272)      # the tank block: x from here to the middle, rows top..bottom
TANK_WOOD = 16                  # wooden column width
TANK_OIL = (154, 241)           # oil rows (the wood spans the same rows)
SEAMINE = (662, 474)            # the sea mine's centre (left one)
MINE_SEED = 4641                # the mine's layout (one layout, every fight - the user's choice)

# --- pipes (left one). CR-047: the inside is 34 px high at the outer end (a player is ~17 px tall; room for a
# bigger creature), 42 px at the mouth (the floor slopes so the stream drains out); was 111-119 px.
PIPE_TOP, PIPE_BOT = 475, 544   # outer top / bottom rows (was 392 / 546)
WALL_T = 12                     # top wall
PIPE_MOUTH = 556                # x of the open end
FLOOR_OUT, FLOOR_IN = 521, 529  # the pipe floor slopes down towards the mouth (the stream drains out)
FLANGES = (70, 162, 254, 346, 438)
STREAM = (14, 506)              # where the polymorphine comes in (inside the pipe, at the side wall)

# --- bank over the pipe: its top surface from the side wall down to the pipe's mouth. CR-047: 54 px lower at the
# wall, 83 px at the mouth (it sits on the pipe's lowered top) - the gap under the mine is that much taller.
BANK = [(B, 290), (40, 294), (90, 306), (140, 324), (190, 346), (240, 369), (290, 392), (340, 415), (390, 436),
        (440, 452), (490, 464), (530, 471), (548, 474)]

# --- platforms (centre x, top y, half width, depth)
UPPER = (582, 660, 84, 60)
LOWER = (455, 800, 78, 62)
LOWER_MID = (699.5, 796, 84, 64)

# --- the lush ground (left half): its top profile, left wall to the middle
GROUND = [(B, 812), (34, 812), (60, 813), (84, 812), (102, 812), (114, 798), (124, 788), (134, 806), (146, 822),
          (160, 801), (172, 794), (184, 826), (198, 846), (212, 832), (224, 822), (238, 856), (252, 886), (266, 872),
          (280, 866), (292, 906), (304, 930), (316, 902), (326, 880), (336, 874), (346, 912), (356, 958), (380, 963),
          (420, 961), (470, 964), (520, 962), (560, 964), (596, 963), (612, 958), (626, 944), (640, 950), (652, 930),
          (664, 934), (676, 914), (688, 918), (699, 905)]
SPAWNS = [(64, 811), (552, 961)]       # feet; mirrored -> 4 (the sketch's purple rectangles)
FLOOD_LEVEL = 868                       # the polymorphine rises to this row (covers the mound and the floor spawns)
FLOOD_FILL = (450, 950)                 # a point in the basin it floods

SEED = 4601
rng = random.Random(SEED)


def rough(points, amp=3.0, step=10):
    """Insert jittered points along a polyline so a straight edge looks hewn (deterministic)."""
    out = []
    for (x1, y1), (x2, y2) in zip(points, points[1:]):
        n = max(1, int(math.hypot(x2 - x1, y2 - y1) // step))
        dx, dy = x2 - x1, y2 - y1
        ln = math.hypot(dx, dy) or 1
        nx, ny = -dy / ln, dx / ln
        for k in range(n):
            t = k / n
            j = 0 if k == 0 else rng.uniform(-amp, amp)
            out.append([round(x1 + dx * t + nx * j, 1), round(y1 + dy * t + ny * j, 1)])
    out.append(list(points[-1]))
    return out


def inside(poly_pts, x, y):
    """point in polygon (ray casting)"""
    hit = False
    for (x1, y1), (x2, y2) in zip(poly_pts, poly_pts[1:] + poly_pts[:1]):
        if (y1 > y) != (y2 > y) and x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
            hit = not hit
    return hit


ops = []


def add(op, why=None):
    if why:
        op["_why"] = why
    ops.append(op)


def rect(x, y, w, h, mat, why=None):
    add({"op": "rect", "x": int(x), "y": int(y), "w": int(w), "h": int(h), "material": mat}, why)


def poly(points, mat, why=None):
    add({"op": "polygon", "material": mat, "points": [[round(px, 1), round(py, 1)] for px, py in points]}, why)


# ------------------------------------------------------------------ the mine's cell map (generated, like the Mines)
mrng = random.Random(MINE_SEED)
grid = [[("#" if inside(SIL, c * CELL + 5, r * CELL + 5) else " ") for c in range(GW)] for r in range(GH)]
keep_open = set()                  # cells the lump pass leaves alone: doorways, links, the shaft, the bottom chamber
# the rock skin: cells next to the outside stay rock (the mine keeps its outline) unless carved on purpose (doorways)
skin = {(c, r) for r in range(GH) for c in range(GW) if grid[r][c] == "#" and c < GW - 1
        and any(not (0 <= c + dc < GW and 0 <= r + dr < GH) or grid[r + dr][c + dc] == " "
                for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)))}


def air(c, r, protect=False):
    if 0 <= c < GW and 0 <= r < GH and grid[r][c] != " " and (protect or (c, r) not in skin):
        grid[r][c] = "."
        if protect:
            keep_open.add((c, r))


def box(c0, r0, c1, r1, protect=False):
    for r in range(r0, r1 + 1):
        for c in range(c0, c1 + 1):
            air(c, r, protect)


def floor_line(points):
    """floor row as a function of the column, through (column, row) points"""
    def f(c):
        for (ca, ra), (cb, rb) in zip(points, points[1:]):
            if ca <= c <= cb:
                return round(ra + (rb - ra) * (c - ca) / max(1, cb - ca))
        return points[0][1] if c < points[0][0] else points[-1][1]
    return f


def gallery(c0, c1, floor_at, hmin, hmax, step=0.24):
    """a passage from column c0 to c1: its floor follows floor_at(c) within a row, its height wanders hmin..hmax"""
    f, hgt = floor_at(c0), mrng.randint(hmin, hmax)
    for c in range(c0, c1 + 1):
        want = floor_at(c)
        if mrng.random() < step:
            f += mrng.choice((-1, 1))
        f = max(want - 1, min(want + 1, f))
        if mrng.random() < 0.4:
            hgt = max(hmin, min(hmax, hgt + mrng.choice((-1, 1))))
        box(c, f - hgt + 1, c, f)


def chamber(cc, cr, rc, rr):
    """an oval chamber (centre and radii in cells) with an uneven edge"""
    for r in range(int(cr - rr) - 1, int(cr + rr) + 2):
        for c in range(int(cc - rc) - 1, int(cc + rc) + 2):
            if ((c - cc) / rc) ** 2 + ((r - cr) / rr) ** 2 <= 1.0 + mrng.uniform(-0.3, 0.12):
                air(c, r)


# A: the main gallery, from the doorway in the first step's face (x 258) to the middle, over the tank
gallery(27, 69, floor_line([(27, 14), (38, 14), (50, 13), (60, 12), (69, 12)]), 3, 4)
box(25, 11, 27, 13, protect=True)              # its doorway (3 cells high in the face)
chamber(34.5, 11, 4.2, 3.6)                    # A1: a tall chamber on it
box(63, 7, 69, 12)                             # A2: the hall over the tank (with its mirror: 140 px wide)
# lofts: dead-end chambers up under the roof, reached by chimneys (from A1 and from the hall)
chamber(33, 3.6, 4.0, 1.7)
box(33, 4, 34, 7, protect=True)
chamber(58, 3.6, 4.6, 1.8)
box(62, 3, 63, 7, protect=True)
# B: the middle gallery, from the doorway in the second step's face (x 428) to the shaft
gallery(44, 60, floor_line([(44, 24), (50, 23), (60, 24)]), 3, 3, step=0.18)
box(42, 21, 44, 23, protect=True)
# C: the lowest gallery, from the doorway in the third step's face (x 508) to a rock pillar that ties the tips to
# the mass above (without it the tips would hang free under a gallery running right across)
gallery(52, 56, floor_line([(52, 29), (56, 29)]), 3, 3, step=0.12)
box(50, 27, 52, 29, protect=True)
# the bottom chamber over the slot, under the tank, reached by the shaft: the tank's oil runs down here and out
box(60, 27, 69, 29, protect=True)
box(60, 12, 62, 29, protect=True)              # the shaft (cleared straight below as well)
# links between the levels: a chimney A-B, a drop B-C
box(47, 14, 48, 21, protect=True)
box(54, 24, 55, 27, protect=True)
# side pockets: short dead ends off the galleries, like the Mines' little alcoves
for cc, cr, rc, rr in ((53, 9.6, 2.2, 1.3), (57, 21, 1.6, 1.2)):    # (none near the underside: it must hold)
    chamber(cc, cr, rc, rr)


def run_len(c, r, dr):
    n, rr = 0, r + dr
    while 0 <= rr < GH and grid[rr][c] == ".":
        n += 1
        rr += dr
    return n


# lumps: rock hanging from ceilings and humps on floors (the Mines' lumpy look) where the passage stays tall enough,
# a few loose blocks in the big chambers
for r in range(1, GH - 1):
    for c in range(1, GW - 1):
        if grid[r][c] != "." or (c, r) in keep_open:
            continue
        if grid[r - 1][c] == "#" and run_len(c, r, 1) >= 3 and mrng.random() < 0.15:
            grid[r][c] = "#"
        elif grid[r + 1][c] == "#" and run_len(c, r, -1) >= 3 and mrng.random() < 0.06:
            grid[r][c] = "#"
for r in range(2, GH - 2):
    for c in range(2, GW - 3):
        if all(grid[rr][cc] == "." and (cc, rr) not in keep_open for rr in range(r - 2, r + 3)
               for cc in range(c - 2, c + 4)) and mrng.random() < 0.05:
            grid[r][c] = grid[r][c + 1] = "#"
inner = [(c, r) for r in range(GH) for c in range(GW) if grid[r][c] != " "]
print(f"mine cells: {sum(1 for c, r in inner if grid[r][c] == '.') * 100 // len(inner)}% air")

cell_rows = ["".join(row) + "".join(reversed(row)) for row in grid]     # the full width (mirror image on the right)

add({"op": "cells", "x": 0, "y": 0, "cell": CELL, "rows": cell_rows, "material": ROCK, "blur": 4.2, "lump": 92,
     "lump_scale": 15, "grain": 30, "seed": MINE_SEED + 1},
    "the mine, generated like the game's Mines: a coarse map of 10 px cells made organic (blurred, lumpy edges)")
add({"op": "clear", "shape": "rect", "x": SHAFT[0], "y": SHAFT_Y[0], "w": SHAFT[1] - SHAFT[0],
     "h": SHAFT_Y[1] - SHAFT_Y[0]}, "the shaft beside the tank: straight, timbered (the tank's oil runs down it)")

# the oil tank (sketch: yellow): temple brick above and below, wooden columns facing the shafts, oil inside
tx0, ty0, ty1 = TANK_BOX
oy0, oy1 = TANK_OIL
rect(tx0, ty0, MID - tx0, oy0 - ty0, BRICK, "tank roof: temple brick")
rect(tx0, oy1 + 1, MID - tx0, ty1 - oy1, BRICK, "tank floor: temple brick")
rect(tx0, ty0 + 3, MID - tx0, 3, TRIM, "tank roof trim")
rect(tx0, ty1 - 6, MID - tx0, 3, TRIM, "tank floor trim")
rect(tx0, oy0, TANK_WOOD, oy1 - oy0 + 1, WOOD_V, "wooden column: burn it (or blast it) and the oil pours into the shaft")
rect(tx0 + TANK_WOOD, oy0, MID - tx0 - TANK_WOOD, oy1 - oy0 + 1, OIL, "the oil")

# mine dressing: Mines-style rock (coal seams, wet and hard patches, soil and grass on the floors, a few roots)
MINE_REGION = [170, 0, MID - 170, 420]
add({"op": "naturalize", "preset": "mine", "region": MINE_REGION, "seed": SEED + 5, "roots": 0.04,
     "ceiling_plants": 0.02,
     "patches": [["coal_static", 12, 0.09, 2], ["rock_static_wet", 45, 0.18, 0], ["rock_hard", 35, 0.1, 3]]},
    "Mines dressing: soil on the floors, coal seams, wet and hard rock, roots")
add({"op": "spikes", "material": ROCK, "down": 0.045, "up": 0.0, "down_len": [4, 10], "min_gap": 8,
     "region": MINE_REGION, "seed": SEED + 6}, "short stalactites in the mine")
# timber: plank ledges up the shaft's outer wall (footholds; the shaft stays open), a plank perch in the hall
for y in (172, 222, 262):
    rect(SHAFT[0], y, 11, 4, WOOD, "plank ledge in the shaft")
rect(646, 96, 34, 4, WOOD, "plank perch in the hall over the tank")
rect(648, 100, 3, 6, WOOD_V)

# ------------------------------------------------------------------ the lush ground (Underground Jungle)
ground = rough(GROUND, amp=2.0, step=9) + [[MID, 999], [0, 999]]
poly(ground, JUNGLE, "lush ground: hilltop spawn ledge at the side wall, jagged spires, the floor, the central mound")

# ------------------------------------------------------------------ the bank over the pipe
bank = rough(BANK, amp=2.5, step=12) + [[PIPE_MOUTH - 8, PIPE_TOP], [0, PIPE_TOP], [0, 284]]
poly(bank, JUNGLE, "the jungle bank growing over the pipe (sketch: green line above the pipes)")

# ------------------------------------------------------------------ the pipe (ornate temple brick, CR-047: narrow)
px0 = B
CEIL = PIPE_TOP + WALL_T                    # the inside's top row
rect(px0, PIPE_TOP, PIPE_MOUTH - px0, WALL_T, BRICK, "pipe: top wall")
rect(px0, PIPE_TOP, PIPE_MOUTH - px0, 3, MOSSY, "pipe: mossy top under the bank")
floor_pts = [(px0, FLOOR_OUT), (PIPE_MOUTH, FLOOR_IN), (PIPE_MOUTH, PIPE_BOT), (px0, PIPE_BOT)]
poly(floor_pts, BRICK, "pipe: bottom wall, its floor sloping down to the mouth")
poly([(px0, FLOOR_OUT), (PIPE_MOUTH, FLOOR_IN), (PIPE_MOUTH, FLOOR_IN + 3), (px0, FLOOR_OUT + 3)], SMOOTH,
     "pipe: smooth floor")
rect(px0, CEIL - 2, PIPE_MOUTH - px0 - 24, 2, SMOOTH, "pipe: smooth lining under the roof")
rect(px0, PIPE_TOP + 5, PIPE_MOUTH - px0 - 24, 2, TRIM, "pipe: inlay band, top wall")
rect(px0, PIPE_BOT - 6, PIPE_MOUTH - px0 - 24, 2, TRIM, "pipe: inlay band, bottom wall")
for x in range(px0 + 16, PIPE_MOUTH - 30, 23):
    rect(x, PIPE_TOP + 5, 2, 2, STUD)
    rect(x, PIPE_BOT - 6, 2, 2, STUD)


def floor_at(x):
    return FLOOR_OUT + (FLOOR_IN - FLOOR_OUT) * (x - px0) / (PIPE_MOUTH - px0)


for x in FLANGES:                                         # joint rings, standing proud of the pipe on both sides
    rect(x, PIPE_TOP - 6, 14, WALL_T + 6, TRIM, "pipe: flange (joint ring)")
    rect(x, floor_at(x) + 3, 14, PIPE_BOT + 6 - (floor_at(x) + 3), TRIM)
    rect(x + 2, PIPE_BOT + 6, 10, 2, BRICK)
    rect(x + 5, PIPE_BOT + 8, 4, 2, TRIM)
    for yy in (PIPE_TOP - 4, PIPE_BOT + 3):
        rect(x + 3, yy, 2, 2, STUD)
        rect(x + 9, yy, 2, 2, STUD)
# a corbel table under the pipe between the rings: a trim band and a row of small brackets
rect(px0, PIPE_BOT, PIPE_MOUTH - px0 - 24, 2, TRIM, "pipe: corbel table under it")
for x in range(px0 + 5, PIPE_MOUTH - 34, 11):
    if not any(f - 7 <= x <= f + 15 for f in FLANGES):
        rect(x, PIPE_BOT + 2, 6, 3, BRICK)
        rect(x + 1, PIPE_BOT + 5, 4, 2, BRICK)
# the mouth: a flared bell with a keystone above and below
poly([(PIPE_MOUTH - 26, PIPE_TOP), (PIPE_MOUTH - 8, PIPE_TOP - 8), (PIPE_MOUTH + 5, PIPE_TOP - 14),
      (PIPE_MOUTH + 5, CEIL - 3), (PIPE_MOUTH - 26, CEIL)], TRIM, "pipe mouth: flared bell, upper half")
poly([(PIPE_MOUTH - 26, PIPE_BOT), (PIPE_MOUTH - 8, PIPE_BOT + 8), (PIPE_MOUTH + 5, PIPE_BOT + 14),
      (PIPE_MOUTH + 5, FLOOR_IN + 1), (PIPE_MOUTH - 26, FLOOR_IN - 1)], TRIM,
     "pipe mouth: flared bell, lower half (the stream pours over its lip)")
poly([(PIPE_MOUTH - 21, PIPE_TOP + 2), (PIPE_MOUTH - 6, PIPE_TOP - 5), (PIPE_MOUTH + 2, PIPE_TOP - 9),
      (PIPE_MOUTH + 2, CEIL - 5), (PIPE_MOUTH - 21, CEIL - 2)], BRICK)
poly([(PIPE_MOUTH - 21, PIPE_BOT - 2), (PIPE_MOUTH - 6, PIPE_BOT + 5), (PIPE_MOUTH + 2, PIPE_BOT + 9),
      (PIPE_MOUTH + 2, FLOOR_IN + 3), (PIPE_MOUTH - 21, FLOOR_IN + 1)], BRICK)
rect(PIPE_MOUTH - 3, PIPE_TOP - 21, 9, 7, TRIM, "keystone")
rect(PIPE_MOUTH, PIPE_TOP - 19, 3, 3, STUD)
rect(PIPE_MOUTH - 3, PIPE_BOT + 14, 9, 7, TRIM)
rect(PIPE_MOUTH, PIPE_BOT + 16, 3, 3, STUD)


# ------------------------------------------------------------------ the platforms (ornate temple-brick cups)
def cup(cx, top, hw, depth, why):
    pts = [(cx - hw - 5, top), (cx + hw + 5, top), (cx + hw + 5, top + 6)]
    n = 24
    for k in range(n + 1):
        a = math.pi * k / n
        pts.append((cx + hw * math.cos(a), top + 6 + (depth - 6) * math.sin(a)))
    pts.append((cx - hw - 5, top + 6))
    poly(pts, BRICK, why)
    rect(cx - hw - 5, top, 2 * hw + 10, 4, TRIM)                       # cornice: the walking surface
    rect(cx - hw + 2, top + 9, 2 * hw - 4, 2, STUD)                    # a carved line under it
    for x in range(int(cx - hw + 12), int(cx + hw - 8), 14):          # fluting down the bowl
        y_end = top + 6 + (depth - 10) * math.sqrt(max(0.0, 1 - ((x + 1 - cx) / hw) ** 2))
        if y_end - (top + 14) > 6:
            rect(x, top + 14, 2, y_end - (top + 14), STUD)
    bottom = top + depth
    rect(cx - 9, bottom - 2, 18, 4, TRIM)                             # the pendant under it
    rect(cx - 5, bottom + 2, 10, 4, BRICK)
    rect(cx - 2, bottom + 6, 4, 4, TRIM)


cup(*UPPER, "upper platform (sketch: the two upper brown cups)")
cup(*LOWER, "lower platform, side (sketch: the lower brown cups)")
cup(*LOWER_MID, "lower platform, middle")

# ------------------------------------------------------------------ jungle dressing
add({"op": "naturalize", "preset": "jungle", "region": [0, 280, MID, 720], "seed": SEED + 7,
     "base": [JUNGLE], "patches": [["rock_static_wet", 40, 0.12, 4]]},
    "Underground Jungle dressing: grass and lush soil on top, moss, roots, hanging plants")
add({"op": "bushes", "chance": 0.12, "radius": [4, 9], "gap": 11, "region": [0, 280, PIPE_MOUTH - 8, 200],
     "seed": SEED + 8}, "undergrowth on the bank")
add({"op": "bushes", "chance": 0.12, "radius": [4, 9], "gap": 11, "region": [0, 640, MID, 360], "seed": SEED + 18},
    "undergrowth on the platforms and the lush ground")
add({"op": "vines", "count": 9, "min_distance": 46, "region": [0, PIPE_BOT - 2, MID, 400], "seed": SEED + 9},
    "vines hanging under the pipes and the platforms")
for sx, sy in SPAWNS:                       # nothing grows where a player is put down
    add({"op": "clear", "shape": "rect", "x": sx - 7, "y": sy - 23, "w": 15, "h": 24}, "spawn: room to stand")

# ------------------------------------------------------------------ the gimmicks
add({"op": "stream", "x": STREAM[0], "y": STREAM[1], "vx": 150, "vy": 0, "material": FLOOD, "start": 10,
     "seconds": 60, "fill": {"x": FLOOD_FILL[0], "y": FLOOD_FILL[1], "level": FLOOD_LEVEL}, "margin": 0.12},
    "chaotic polymorphine pours in at the pipe's outer end from 10 s after FIGHT! and fills the lush bottom by ~70 s")
add({"op": "seamine", "x": SEAMINE[0], "y": SEAMINE[1]},
    "hanging sea mine under the left tip (sketch: red circle on a dotted line)")
add({"op": "props", "entities": ["data/entities/props/physics_crate.xml"], "count": 1,
     "region": [440, 200, 150, 60], "away_from_spawns": 200, "seed": SEED + 10})
add({"op": "props", "entities": ["data/entities/props/physics_minecart.xml"], "count": 1,
     "region": [270, 100, 300, 60], "away_from_spawns": 200, "seed": SEED + 11})

spec = {
    "id": "flooding_grounds",
    "name": "Flooding Grounds",
    "author": "user sketch, built by Claude",
    "description": "A jungle floor under ornate temple pipes and a mine hanging from the ceiling. Ten seconds in, "
                   "chaotic polymorphine gushes from the pipes and floods the bottom. Burn the tank's wooden columns "
                   "and the mine's oil pours down; the hanging sea mines are the way up - and a bomb.",
    "size": [W, H],
    "seed": SEED,
    "symmetry": "mirror_x",
    "border": {"material": "nk_arena_wall", "thickness": B},
    "fill": "air",
    "backdrop": "data/weather_gfx/background_rainforest.png",
    # the mine's back wall: the game's own Mines wall, painted in by the mod at start-up (our dark slate under it as a
    # fallback), with timber frames standing in the passages - only behind the mine; the jungle backdrop elsewhere
    "background": {"style": "slate", "seed": SEED + 20, "region": "cells", "region_erode": 4,
                   "game_texture": "data/weather_gfx/background_coalmine.png",
                   "frames": {"region": [170, 0, MID - 170, 420], "spacing": [44, 96], "width": [30, 42],
                              "min_h": 34, "max_h": 66, "seed": SEED + 21}},
    "edge_textures": True,
    "polymorph": True,
    "ops": ops,
    "spawns": [list(s) for s in SPAWNS],
    "tags": ["XL", "jungle", "mine", "gimmick", "flood", "polymorph"],
    "players": [2, 4],
    "notes": "Layout from the user's sketch arenas_src/drawn_arena_mockups/Flooding Grounds.png (2026-12-05) at 1.5x "
             "(1400x1000; raises the old 1300x740 cap), mirror_x. User choices (CR-046): chaotic polymorphine, the "
             "game's full creature list, immunity lifted on this map only; the flood fills the lush bottom by ~60 s "
             "after it starts (10 s after FIGHT!) and stops; oil in the tank every fight, normal wood (fire, blasts, "
             "digging), temple brick above and below; 2 sea mines, one use; hollow pipes; Underground Jungle bottom; "
             "ordinary mine rock; crates and a minecart in the mine; one layout. CR-047: pipes narrowed (34-42 px "
             "inside) and their tops lowered with the bank (bigger gap under the mine); the mine's inside generated "
             "like the Mines (cells op), the Mines' own back wall painted in at mod start, timber frames. Geometry: "
             "tools/arena/sketches/flooding_grounds.py.",
}
out = ROOT / "arenas_src" / "specs" / "flooding_grounds.json"
out.write_text(json.dumps(spec, indent=2) + "\n", encoding="utf-8")
print("wrote", out)
print("mine cell map (left half; # rock, . air):")
for row in grid:
    print("   " + "".join(row))

# ---- checks on the built canvas
pal = al.load_palette()
arena = al.build_from_spec(spec, pal, None)
img = arena.image
pxl = img.load()
print("spawns", arena.spawns)
print("streams", [{k: s[k] for k in ("x", "y", "vx", "rate", "volume")} for s in arena.extra.get("streams", [])])
print("seamines", arena.extra.get("seamines"), "props", arena.extra.get("props"))
print("back frames", arena.extra.get("back_frames"), "back fill px",
      sum(s[2] - s[1] + 1 for s in arena.extra.get("back_fill", {}).get("spans", [])))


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


def feet_below(x, y):
    """the first floor under an air point: the feet pixel just above it"""
    while y < H - 1 and pxl[x, y + 1] == al.AIR_RGB:
        y += 1
    return (x, y)


eyes = [(x, y - 6) for x, y in arena.spawns]
for i in range(len(eyes)):
    for j in range(i + 1, len(eyes)):
        see = not blocked(eyes[i], eyes[j])
        print(f"sightline spawn {i + 1} {arena.spawns[i]} <-> spawn {j + 1} {arena.spawns[j]}: "
              f"{'OPEN - they see each other' if see else 'blocked'}")
# a point in every part of the mine (an air pixel near the centre of a cell of each), checked like the spawns
probes = {"left loft": (33, 3), "right loft": (58, 3), "chamber A1": (34, 11), "gallery A": (45, 12),
          "hall over the tank": (66, 10), "gallery B": (52, 23), "shaft": (61, 20), "gallery C": (54, 28),
          "bottom chamber": (66, 28)}
targets, names = list(arena.spawns), [f"spawn {i + 1}" for i in range(len(arena.spawns))]
for name, (c, r) in probes.items():
    spot = next(((c * CELL + 5 + dx, r * CELL + 5 + dy) for d in range(0, 13) for dx in (-d, 0, d) for dy in (-d, 0, d)
                 if pxl[c * CELL + 5 + dx, r * CELL + 5 + dy] == al.AIR_RGB), None)
    if spot is None:
        print(f"probe {name} near cell ({c}, {r}): no air there - pick another cell")
        continue
    targets.append(feet_below(*spot))
    names.append(name)
res = reach.check(img, pal, targets, False, reach.ROOMY_BOX)
labels = res["safe"]
main = max(set(l for l in labels if l is not None), key=lambda l: labels.count(l))
cut = [f"{n} {t}" for n, t, l in zip(names, targets, labels) if l != main]
print("reach (7x12 box; spawns + every part of the mine):", ("NOT CONNECTED: " + ", ".join(cut)) if cut
      else "all connected")
# the oil tank must be sealed: no oil pixel next to air
oil_rgb, air_rgb = pal.rgb(OIL), al.AIR_RGB
leaks = [(x, y) for y in range(TANK_BOX[1], TANK_BOX[2] + 1) for x in range(TANK_BOX[0], W - TANK_BOX[0])
         if pxl[x, y] == oil_rgb and any(pxl[x + dx, y + dy] == air_rgb for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
print(f"oil tank: {sum(1 for y in range(H) for x in range(W) if pxl[x, y] == oil_rgb)} px of oil, "
      f"{'sealed' if not leaks else 'LEAKS at ' + str(leaks[:5])}")
# the wood must face the shaft's air (so burning it frees the oil into the shaft)
facing = sum(1 for y in range(TANK_OIL[0], TANK_OIL[1] + 1) if pxl[TANK_BOX[0] - 1, y] == air_rgb)
print(f"tank wood facing open shaft: {facing}/{TANK_OIL[1] - TANK_OIL[0] + 1} rows")
# the pipe's inside and the gap above it
print(f"pipe inside: {FLOOR_OUT - CEIL} px at the wall, {FLOOR_IN - CEIL} px at the mouth")


def first_solid_up(x, y):
    while y > 0 and pxl[x, y] == air_rgb:
        y -= 1
    return y


def first_solid_down(x, y):
    while y < H - 1 and pxl[x, y] == air_rgb:
        y += 1
    return y


# the gap between the bank and the mine's underside (start from a point known to be in it)
for x, y_gap in ((300, 250), (400, 250), (470, 320), (530, 380)):
    top, bank_y = first_solid_up(x, y_gap), first_solid_down(x, y_gap)
    print(f"gap above the bank at x={x}: mine's underside y {top}, bank y {bank_y} -> {bank_y - top - 1} px of air")
# heights that matter for getting around (levitation: ~95 px/s up for 3 s)
for name, (a, b) in {"floor -> lower platform": (961, LOWER[1]), "lower -> upper platform": (LOWER[1], UPPER[1]),
                     "sea mine top -> slot": (SEAMINE[1] - 7, 300),
                     "pipe mouth floor -> sea mine top": (FLOOR_IN, SEAMINE[1] - 7)}.items():
    print(f"climb {name}: {a - b:+d} px")
# the doorways in the steps' faces: their floor (lowest air row just inside) and the bank below them
for name, x_in, x_out, (ya, yb) in (("A", 263, 252, (100, 192)), ("B", 433, 422, (192, 272)),
                                     ("C", 513, 502, (272, 316))):
    floor_y = next((y for y in range(ya, yb) if pxl[x_in, y] == air_rgb and pxl[x_in, y + 1] != air_rgb), None)
    bank_y = first_solid_down(x_out, yb + 4)
    if floor_y is not None:
        print(f"climb bank -> doorway {name}: doorway floor y {floor_y}, bank y {bank_y} -> {bank_y - floor_y:+d} px")
    else:
        print(f"doorway {name}: closed at x={x_in}")
rep = al.validate(arena, pal)
rep.print(arena.id)
