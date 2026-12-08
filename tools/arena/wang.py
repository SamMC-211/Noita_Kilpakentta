"""Noita's own terrain generation for arena specs (CR-048, D96).

The game builds its wang-tile biomes (the Mines, the Coal Pits, Snowy Depths, the jungle...) from a template of small
tiles, data/wang_tiles/<biome>.png, laid out with Sean Barrett's herringbone Wang tiles (stb_herringbone_wang_tile.h,
public domain; Noita's templates are the "corner" kind) and scaled up: one template pixel is 10 world pixels (TILE_SIZE
in Lymm's Noita Telescope, MIT). This module ports that algorithm (load_tileset, generate - stb's corner-type code,
line for line), resolves the biome's random colours (one pick per connected area, as Telescope does) and sorts every
template colour into air, the biome's fill, a material or a spawn marker (cell_map). arenalib's "wang" op renders the
result like the "cells" op; tools/arena/wang_samples.py puts many seeds side by side to choose from.

Input: the templates in the local extracted game data (vendor/noita-data - never copied). Output: terrain baked into
the arenas' PNGs. The user decided on 2026-12-05 that terrain generated from the game's templates may ship in the mod
(D96: "could've easily been replicated from using the same algorithm and looking at the game").

Not reproduced (approximated by the renderer and the arena's own dressing ops): the game's world-seed RNG (any seed here
is our own; the layouts are the game's kind, not a particular world's), its edge noise between biomes, its material
noise (the fill's ore and wet-rock patches - use "naturalize"), its pixel scenes and the things spawn markers load.
"""
from __future__ import annotations

import csv
import heapq
import random
import re
import xml.etree.ElementTree as ET
from collections import deque
from dataclasses import dataclass, field
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
VENDOR = HERE.parent.parent / "vendor" / "noita-data"
WORLD_PX = 10                   # world pixels per template pixel (the game's scale)

AIR, FILL, OUT = ".", "#", " "  # cell codes; materials get their own letters (cell_map's legend)
PATH_RGB = (0xC0, 0xFF, 0xEE)   # "path" pixels: open (the game keeps a way through them)
# built things stay crisp blocks (not rounded like rock)
CRISP_PREFIXES = ("wood", "steel", "metal", "templebrick", "brick", "glass", "plank", "rust", "iron", "gold_box")


@dataclass
class Tile:
    corners: tuple              # a, b, c, d, e, f (stb's corner constraints)
    img: Image.Image            # RGB, 2n x n (horizontal) or n x 2n (vertical)


@dataclass
class Tileset:
    path: str
    n: int                      # short side (template px)
    num_color: tuple            # colours per corner type 0..3
    h: list = field(default_factory=list)
    v: list = field(default_factory=list)


# ----------------------------------------------------------------------------------------------- stb, corner type
def load_tileset(rel_path: str) -> Tileset:
    """stbhw_build_tileset_from_image + stbhw__process_template (corner type): the header sits in the last 9 bytes of
    the first row (reversed, xor i*55); tiles sit in rows, each with a 1 px frame and 3 px apart."""
    im = Image.open(VENDOR / rel_path).convert("RGB")
    w, h = im.size
    first = im.crop((0, 0, w, 1)).tobytes()
    header = [first[w * 3 - 1 - i] ^ ((i * 55) & 0xFF) for i in range(9)]
    if header[7] != 0xC0:
        raise ValueError(f"{rel_path}: not a corner-type template (header {header}); Noita's are all corner type")
    nc = tuple(header[0:4])
    vary_x, vary_y, n = header[4], header[5], header[6]
    ts = Tileset(rel_path, n, nc)

    def row(tiles, ypos, ranges, variants, tw, th, step):
        xpos = 0
        (a0, a1), (b0, b1), (c0, c1), (d0, d1), (e0, e1), (f0, f1) = ranges
        for _v in range(variants):
            for f in range(f0, f1 + 1):
                for e in range(e0, e1 + 1):
                    for d in range(d0, d1 + 1):
                        for c in range(c0, c1 + 1):
                            for b in range(b0, b1 + 1):
                                for a in range(a0, a1 + 1):
                                    tiles.append(Tile((a, b, c, d, e, f),
                                                      im.crop((xpos + 1, ypos + 1, xpos + 1 + tw, ypos + 1 + th))))
                                    xpos += step

    ypos = 2
    for k in range(nc[2]):
        for j in range(nc[1]):
            for i in range(nc[0]):
                for _q in range(vary_y):
                    row(ts.h, ypos, [(0, nc[1] - 1), (0, nc[2] - 1), (0, nc[3] - 1), (i, i), (j, j), (k, k)],
                        vary_x, 2 * n, n, 2 * n + 3)
                    ypos += n + 3
    ypos += 2
    for k in range(nc[3]):
        for j in range(nc[0]):
            for i in range(nc[1]):
                for _q in range(vary_x):
                    row(ts.v, ypos, [(0, nc[0] - 1), (0, nc[3] - 1), (0, nc[2] - 1), (i, i), (j, j), (k, k)],
                        vary_y, n, 2 * n, n + 3)
                    ypos += 2 * n + 3
    if ypos != h:
        raise ValueError(f"{rel_path}: template layout ends at row {ypos}, the image is {h} high")
    return ts


def _choose(tiles: list, cons: list, rng: random.Random) -> Tile:
    """stbhw__choose_tile without weights: a random tile among those matching every set corner"""
    matches = [t for t in tiles if all(c < 0 or c == tc for c, tc in zip(cons, t.corners))]
    if not matches:
        raise ValueError("no tile matches the corner colours (broken template?)")
    return matches[rng.randrange(len(matches))]


def generate(ts: Tileset, w: int, h: int, seed: int) -> Image.Image:
    """stbhw_generate_image, corner type: random corner colours on the herringbone lattice (with stb's repetition
    reduction), then a matching tile for every horizontal and vertical slot. Returns a w x h RGB template-pixel map."""
    rng = random.Random(seed)
    n, cc = ts.n, ts.num_color
    xmax, ymax = w // n + 8, h // n + 8
    col = [[rng.randrange(cc[(i - j + 1) & 3]) for i in range(xmax)] for j in range(ymax)]

    def match(x, y):
        return col[y][x] == col[y + 1][x + 1]

    def change(old, num):
        return (old + 1 + rng.randrange(num - 1)) % num

    for j in range(ymax - 3):
        for i in range(xmax - 3):
            if (match(i, j) and match(i, j + 1) and match(i, j + 2) and match(i + 1, j) and match(i + 1, j + 1)
                    and match(i + 1, j + 2)):
                p = ((i + 1) - (j + 1) + 1) & 3
                if cc[p] > 1:
                    col[j + 1][i + 1] = change(col[j + 1][i + 1], cc[p])
            if (match(i, j) and match(i + 1, j) and match(i + 2, j) and match(i, j + 1) and match(i + 1, j + 1)
                    and match(i + 2, j + 1)):
                p = ((i + 2) - (j + 1) + 1) & 3
                if cc[p] > 1:
                    col[j + 1][i + 2] = change(col[j + 1][i + 2], cc[p])

    out = Image.new("RGB", (w, h), (0, 0, 0))
    ypos, j = -n, -1
    while ypos < h:
        phase = j & 3
        i = 0 if phase == 0 else phase - 4
        while True:
            xpos = i * n
            if xpos >= w:
                break
            if xpos + 2 * n >= 0 and ypos >= 0:          # the horizontal tile
                t = _choose(ts.h, [col[j + 2][i + 2], col[j + 2][i + 3], col[j + 2][i + 4],
                                   col[j + 3][i + 2], col[j + 3][i + 3], col[j + 3][i + 4]], rng)
                out.paste(t.img, (xpos, ypos))
            xpos += 3 * n                                  # past it and the bottom of the previous vertical one
            if xpos < w:                                   # a new vertical tile
                t = _choose(ts.v, [col[j + 2][i + 5], col[j + 3][i + 5], col[j + 4][i + 5],
                                   col[j + 2][i + 6], col[j + 3][i + 6], col[j + 4][i + 6]], rng)
                out.paste(t.img, (xpos, ypos))
            i += 4
        ypos += n
        j += 1
    return out


# ----------------------------------------------------------------------------------------------- the biome's rules
@dataclass
class Biome:
    name: str
    template: str                       # data/wang_tiles/....png
    random_colors: dict                 # rgb -> [rgb, ...]
    markers: dict                       # rgb -> spawn function name
    fill: str                           # the ground the biome's white / grey pixels become


def _argb(s: str) -> tuple:
    s = s.strip().lower().replace("0x", "")
    s = s[-6:]
    return int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)


def load_biome(name: str) -> Biome:
    """data/biome/<name>.xml: its template, random colours, ground (the first everywhere-material of <Materials>) and,
    from its Lua script and data/scripts/wang_scripts.csv, the spawn-marker colours."""
    xml_path = VENDOR / "data" / "biome" / f"{name}.xml"
    root = ET.parse(xml_path).getroot()
    topo = root.find("Topology")
    template = topo.get("wang_template_file")
    if not template:
        raise ValueError(f"biome {name} has no wang_template_file")
    rand = {}
    for rc in root.iter("RandomColor"):
        rand[_argb(rc.get("input_color"))] = [_argb(c) for c in rc.get("output_colors", "").split(",") if c.strip()]
    fill = None
    for mc in root.iter("MaterialComponent"):
        if mc.get("is_rare", "0") == "0" and mc.get("limit_y", "0") == "0" and mc.get("_enabled", "1") == "1":
            fill = mc.get("material_name")
            break
    markers = {}
    with open(VENDOR / "data" / "scripts" / "wang_scripts.csv", encoding="utf-8") as f:
        for r in csv.reader(f):
            if r and not r[0].startswith("#") and len(r) > 1:
                markers[_argb(r[0])] = r[1]
    lua = topo.get("lua_script")
    if lua and (VENDOR / lua).is_file():
        src = (VENDOR / lua).read_text(encoding="utf-8", errors="replace")
        for m in re.finditer(r'RegisterSpawnFunction\(\s*(0x[0-9a-fA-F]+)\s*,\s*"([^"]+)"', src):
            markers[_argb(m.group(1))] = m.group(2)
    return Biome(name, template, rand, markers, fill or "rock_static")


def resolve_random_colors(img: Image.Image, biome: Biome, seed: int) -> Image.Image:
    """the biome's RandomColor rules: every connected area (4-neighbour) of an input colour becomes one of its output
    colours, picked per area in scan order"""
    if not biome.random_colors:
        return img
    img = img.copy()
    w, h = img.size
    px = img.load()
    rng = random.Random(seed * 7 + 31)
    seen = set()
    for y in range(h):
        for x in range(w):
            c = px[x, y]
            if c in biome.random_colors and (x, y) not in seen:
                pick = rng.choice(biome.random_colors[c])
                q = deque([(x, y)])
                seen.add((x, y))
                while q:
                    cx, cy = q.popleft()
                    px[cx, cy] = pick
                    for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                        if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in seen and px[nx, ny] == c:
                            seen.add((nx, ny))
                            q.append((nx, ny))
    return img


# ----------------------------------------------------------------------------------------------- cell maps
@dataclass
class CellMap:
    rows: list                          # list of lists of single-character codes (OUT, AIR, FILL or a legend letter)
    legend: dict                        # letter -> material name (FILL -> the fill material too)
    markers: list                       # (cell x, cell y, function name) inside the window
    unknown: dict                       # rgb -> count of colours that were neither materials nor markers (air)
    stats: dict = field(default_factory=dict)


def classify(rgb: tuple, biome: Biome, pal, replace: dict) -> tuple[str, str | None]:
    """('air' | 'fill' | 'marker' | 'unknown' | 'material', material name or marker function)"""
    r, g, b = rgb
    if rgb == (255, 255, 255):
        return "fill", None
    if rgb == PATH_RGB:
        return "air", None
    if r == g == b:
        return ("air", None) if r <= 8 else ("fill", None)
    if max(r, g, b) <= 24:                 # the templates' near-black specks are open space too
        return "air", None
    if rgb in biome.markers:
        return "marker", biome.markers[rgb]
    m = pal.by_rgb.get(rgb)
    if m and m.get("name"):
        name = replace.get(m["name"], m["name"])
        if name in ("air", None, ""):
            return "air", None
        return "material", name
    return "unknown", None


def cell_map(img: Image.Image, biome: Biome, pal, window: tuple, replace: dict | None = None) -> CellMap:
    """The window (x, y, w, h, in template px) of a generated map as cells. Materials get letters A, B, C...;
    spawn markers become air (their positions are listed)."""
    replace = dict(replace or {})
    x0, y0, w, h = window
    px = img.load()
    legend, letters = {FILL: biome.fill}, {}
    rows, markers, unknown = [], [], {}
    for cy in range(h):
        row = []
        for cx in range(w):
            kind, val = classify(px[x0 + cx, y0 + cy], biome, pal, replace)
            if kind == "fill":
                row.append(FILL)
            elif kind == "material":
                if val not in letters:
                    letters[val] = chr(ord("A") + len(letters))
                    legend[letters[val]] = val
                row.append(letters[val])
            else:
                if kind == "marker":
                    markers.append((cx, cy, val))
                elif kind == "unknown":
                    unknown[px[x0 + cx, y0 + cy]] = unknown.get(px[x0 + cx, y0 + cy], 0) + 1
                row.append(AIR)
        rows.append(row)
    return CellMap(rows, legend, markers, unknown)


def material_class(name: str, pal) -> str:
    """natural (rounded like rock), crisp (built: kept as blocks) or liquid"""
    try:
        role = pal.role_of(pal.rgb(name))
    except Exception:  # noqa: BLE001 - unknown name: treat as rock
        return "natural"
    if role in ("liquid", "gas"):
        return "liquid"
    if name.startswith(CRISP_PREFIXES):
        return "crisp"
    return "natural"


def passable(code: str, cm: CellMap, pal) -> bool:
    if code in (AIR, OUT):
        return True
    if code == FILL:
        return False
    return material_class(cm.legend[code], pal) == "liquid"


def shape(cm: CellMap, inside, skin: int = 1, skin_skip_right: bool = False, open_cells=(), solid_cells=()) -> set:
    """Cut the map to `inside(cx, cy)` (outside -> OUT), lay `skin` cells of fill along the cut edge (not along the
    right edge when skin_skip_right: a mirror seam), then force open / solid cells. Returns the cells that must stay
    solid (the skin minus forced openings, plus the forced solid ones) - connect() never carves them."""
    h, w = len(cm.rows), len(cm.rows[0])
    for cy in range(h):
        for cx in range(w):
            if not inside(cx, cy):
                cm.rows[cy][cx] = OUT
    if skin > 0:
        edge = set()
        for cy in range(h):
            for cx in range(w):
                if cm.rows[cy][cx] == OUT:
                    continue
                for dx in range(-skin, skin + 1):
                    for dy in range(-skin, skin + 1):
                        if abs(dx) + abs(dy) > skin:
                            continue
                        nx, ny = cx + dx, cy + dy
                        if nx >= w and skin_skip_right:
                            continue
                        if not (0 <= nx < w and 0 <= ny < h) or cm.rows[ny][nx] == OUT:
                            edge.add((cx, cy))
        for cx, cy in edge:
            cm.rows[cy][cx] = FILL
    else:
        edge = set()
    for cx, cy in solid_cells:
        if 0 <= cy < h and 0 <= cx < w and cm.rows[cy][cx] != OUT:
            cm.rows[cy][cx] = FILL
    opened = set()
    for cx, cy in open_cells:
        if 0 <= cy < h and 0 <= cx < w and cm.rows[cy][cx] != OUT:
            cm.rows[cy][cx] = AIR
            opened.add((cx, cy))
    return (edge | set(solid_cells)) - opened


def drain(cm: CellMap, pal) -> int:
    """Liquid pools that can't hold - a pool cell with open space (or the outside) beside or under it - become air:
    they would pour out of the arena's terrain the moment it loads. Pools sealed in their basins stay. Returns the
    number of cells drained."""
    h, w = len(cm.rows), len(cm.rows[0])
    liquid = {(x, y) for y in range(h) for x in range(w)
              if cm.rows[y][x] not in (AIR, OUT, FILL) and material_class(cm.legend[cm.rows[y][x]], pal) == "liquid"}
    seen, drained = set(), 0
    for start in sorted(liquid):
        if start in seen:
            continue
        pool, q = [], deque([start])
        seen.add(start)
        while q:
            x, y = q.popleft()
            pool.append((x, y))
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if (nx, ny) in liquid and (nx, ny) not in seen:
                    seen.add((nx, ny))
                    q.append((nx, ny))
        leaks = False
        for x, y in pool:
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1)):          # beside and under, not above
                if not (0 <= nx < w and 0 <= ny < h) or cm.rows[ny][nx] in (AIR, OUT):
                    leaks = True
        if leaks:
            for x, y in pool:
                cm.rows[y][x] = AIR
            drained += len(pool)
    return drained


def connect(cm: CellMap, pal, min_pocket: int = 6, locked=frozenset(), brush: int = 2) -> dict:
    """Every place a player fits must join the outside (OUT cells, through doorways and openings). A player needs a
    `brush` x `brush` block of open cells (2 x 2 = 20 px: the game's player is ~7 x 17 px with its margins), so a
    1-cell slit is no way through. Areas a player fits in that hold fewer than `min_pocket` such blocks are filled;
    bigger ones get the cheapest passage of `brush` x `brush` blocks to the joined area, never through `locked` cells
    (the skin, forced solids). Returns counts."""
    h, w = len(cm.rows), len(cm.rows[0])
    stats = {"pockets_filled": 0, "passages": 0, "carved": 0}
    span = [(i, j) for j in range(brush) for i in range(brush)]

    def fits(x, y):
        return all(0 <= x + i < w and 0 <= y + j < h and passable(cm.rows[y + j][x + i], cm, pal) for i, j in span)

    def groups_now():
        lab, out = {}, []
        for sy in range(h - brush + 1):
            for sx in range(w - brush + 1):
                if (sx, sy) in lab or not fits(sx, sy):
                    continue
                k, q, g = len(out), deque([(sx, sy)]), []
                lab[(sx, sy)] = k
                while q:
                    x, y = q.popleft()
                    g.append((x, y))
                    for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                        if 0 <= nx <= w - brush and 0 <= ny <= h - brush and (nx, ny) not in lab and fits(nx, ny):
                            lab[(nx, ny)] = k
                            q.append((nx, ny))
                out.append(g)
        return out

    def cost(bx, by):
        c = 0
        for i, j in span:
            xx, yy = bx + i, by + j
            if not (0 <= xx < w and 0 <= yy < h) or (xx, yy) in locked:
                return None
            if not passable(cm.rows[yy][xx], cm, pal):
                c += 3 if material_class(cm.legend.get(cm.rows[yy][xx], ""), pal) == "crisp" else 1
        return c

    for _round in range(96):
        groups = groups_now()
        main = {k for k, g in enumerate(groups)
                if any(cm.rows[y + j][x + i] == OUT for x, y in g for i, j in span)}
        loose = [k for k in range(len(groups)) if k not in main]
        if not loose:
            break
        k = min(loose, key=lambda i: len(groups[i]))
        g = groups[k]
        if len(g) < min_pocket:
            others = {(x + i, y + j) for kk, gg in enumerate(groups) if kk != k for x, y in gg for i, j in span}
            for x, y in g:
                for i, j in span:
                    if (x + i, y + j) not in others and cm.rows[y + j][x + i] != OUT:
                        cm.rows[y + j][x + i] = FILL
            stats["pockets_filled"] += 1
            continue
        target = {pos for kk in main for pos in groups[kk]}
        dist, prev, heap = {}, {}, []
        for s in g:
            dist[s] = 0
            heapq.heappush(heap, (0, s))
        goal = None
        while heap:
            d, node = heapq.heappop(heap)
            if d > dist.get(node, 1 << 30):
                continue
            if node in target:
                goal = node
                break
            bx, by = node
            for nb in ((bx + 1, by), (bx - 1, by), (bx, by + 1), (bx, by - 1)):
                c = cost(*nb)
                if c is None:
                    continue
                if d + c < dist.get(nb, 1 << 30):
                    dist[nb] = d + c
                    prev[nb] = node
                    heapq.heappush(heap, (d + c, nb))
        if goal is None:                       # walled in by locked cells: close it instead
            for x, y in g:
                for i, j in span:
                    if cm.rows[y + j][x + i] != OUT:
                        cm.rows[y + j][x + i] = FILL
            stats["pockets_filled"] += 1
            continue
        node = goal
        while node in prev:
            bx, by = node
            for i, j in span:
                if not passable(cm.rows[by + j][bx + i], cm, pal):
                    cm.rows[by + j][bx + i] = AIR
                    stats["carved"] += 1
            node = prev[node]
        stats["passages"] += 1
    # bubbles: open cells with no way to anything a player can reach (too small to stand in, walled in) are filled
    reach_cells = set()
    for g in groups_now():
        cells = {(x + i, y + j) for x, y in g for i, j in span}
        if any(cm.rows[cy][cx] == OUT for cx, cy in cells):
            reach_cells |= cells
    seen = set(reach_cells)
    q = deque(reach_cells)
    while q:                                   # everything open that touches what players reach is fine (slits, nooks)
        x, y = q.popleft()
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in seen and passable(cm.rows[ny][nx], cm, pal):
                seen.add((nx, ny))
                q.append((nx, ny))
    bubbles = 0
    for y in range(h):
        for x in range(w):
            if (x, y) not in seen and cm.rows[y][x] == AIR:
                cm.rows[y][x] = FILL
                bubbles += 1
    stats["bubbles_filled"] = bubbles
    return stats


def stats_of(cm: CellMap, pal) -> dict:
    inside = [(x, y) for y, r in enumerate(cm.rows) for x, c in enumerate(r) if c != OUT]
    n = max(1, len(inside))
    air = sum(1 for x, y in inside if passable(cm.rows[y][x], cm, pal) and cm.rows[y][x] == AIR)
    liquid = sum(1 for x, y in inside if cm.rows[y][x] not in (AIR, FILL, OUT)
                 and material_class(cm.legend[cm.rows[y][x]], pal) == "liquid")
    mats = {}
    for x, y in inside:
        c = cm.rows[y][x]
        if c not in (AIR, OUT):
            mats[cm.legend[c]] = mats.get(cm.legend[c], 0) + 1
    return {"air_pct": round(100 * air / n), "liquid_cells": liquid, "cells": n, "materials": mats}
