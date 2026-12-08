"""Natural-looking arena terrain for arena specs (pure Pillow, no numpy).

Used by arenalib's spec ops (see docs/ARENA_TOOLING.md, "Natural arenas"):
  terrain      organic caves/rock masses from warped fractal noise (pixel resolution, soft biases, exact density)
  tunnel       wobbly organic tunnel along a polyline (carves air)
  cavern       blob-shaped open chamber with a noisy outline (carves air)
  ledge        natural rock ledge: bumpy top, tapered ends, ragged underside
  spikes       stalactites hanging from ceilings / stalagmites on floors
  naturalize   surface dressing: grass + soil on top surfaces, moss on walls and ceilings, hanging roots,
               ceiling plants, tone patches and ore veins inside the rock
  background   procedural back-wall image (cave rock, ruins, mine planks, ice) drawn behind the arena

Everything here is our own procedural art; the only vanilla data used are material NAMES (painted as their wang
colours, so the game renders its own textures) - nothing from data.wak is copied into the output.
"""
from __future__ import annotations

import math
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps

AIR = (0x00, 0x00, 0x42)


# ----------------------------------------------------------------------------------------------- noise
def noise_image(w: int, h: int, scale: float, seed: int, octaves: int = 4, persistence: float = 0.5) -> Image.Image:
    """Fractal value noise as an 'L' image (0..255), contrast-stretched. scale = size of the biggest features (px)."""
    acc = None
    weight_sum = 0.0
    amp = 1.0
    cell = max(1.0, float(scale))
    for o in range(max(1, octaves)):
        c = max(1.0, cell)
        gw, gh = int(math.ceil(w / c)) + 4, int(math.ceil(h / c)) + 4
        rnd = random.Random((seed * 7919 + o * 104729 + 13) & 0x7FFFFFFF)
        small = Image.frombytes("L", (gw, gh), bytes(rnd.randrange(256) for _ in range(gw * gh)))
        big = small.resize((max(1, int(gw * c)), max(1, int(gh * c))), Image.BICUBIC)
        off = int(c)
        layer = big.crop((off, off, off + w, off + h))
        weight_sum += amp
        acc = layer if acc is None else Image.blend(acc, layer, amp / weight_sum)
        amp *= persistence
        cell /= 2.0
    lo, hi = acc.getextrema()
    if hi > lo:
        acc = acc.point(lambda v: int((v - lo) * 255 / (hi - lo)))
    return acc


def noise_1d(n: int, scale: float, seed: int) -> list[float]:
    """Smooth 1-D noise in -1..1 (n samples)."""
    img = noise_image(max(2, n), 1, scale, seed, octaves=3)
    data = img.tobytes()
    return [(b / 127.5) - 1.0 for b in data]


# ----------------------------------------------------------------------------------------------- masks
def color_mask(img: Image.Image, colors) -> Image.Image:
    """'L' mask (255 = pixel colour is one of `colors`)."""
    out = Image.new("L", img.size, 0)
    chans = img.convert("RGB").split()
    for c in {tuple(c[:3]) for c in colors}:
        m = None
        for ch, t in zip(chans, c):
            mm = ch.point(lambda v, t=t: 255 if v == t else 0)
            m = mm if m is None else ImageChops.multiply(m, mm)
        out = ImageChops.lighter(out, m)
    return out


def paint_mask(img: Image.Image, mask: Image.Image, color, only_where: Image.Image | None = None) -> None:
    """Paint `color` where mask > 127 (and, optionally, where only_where > 127)."""
    m = mask.point(lambda v: 255 if v > 127 else 0)
    if only_where is not None:
        ow = only_where.point(lambda v: 255 if v > 127 else 0)
        m = Image.composite(m, Image.new("L", img.size, 0), ow)
    img.paste(tuple(color), (0, 0), m)


def _percentile_threshold(values: bytes | list, inside: list[int], density: float) -> int:
    """Threshold t so that about `density` of the `inside` samples are > t."""
    hist = [0] * 256
    for i in inside:
        hist[values[i]] += 1
    total = max(1, len(inside))
    want_above = density * total
    above = 0
    for t in range(255, -1, -1):
        above += hist[t]
        if above >= want_above:
            return t - 1 if t > 0 else 0
    return 0


# ----------------------------------------------------------------------------------------------- terrain
def terrain_mask(w: int, h: int, region, *, density: float, scale: float, seed: int, octaves: int = 4,
                 warp: float | None = None, edge_solid: float = 0.0, edge_width: float = 40.0, floor: float = 0.0,
                 ceiling: float = 0.0, open_areas=(), solid_areas=(), smooth: int = 5) -> Image.Image:
    """Organic solid/air mask ('L', 255 = solid) for a region of a w x h canvas.

    density      fraction of the region that ends up solid (exact, by percentile)
    scale        size of the biggest noise features (px); 40-90 reads well at arena scale
    warp         domain-warp strength (px); default 0.4 * scale - makes shapes flow instead of blob
    edge_solid   0..1 push toward solid within edge_width px of the region edge (walls hug the border)
    floor/ceiling 0..1 push toward solid at the bottom / top of the region
    open_areas   [[cx, cy, rx, ry, strength?], ...] soft push toward air (guaranteed open space)
    solid_areas  same, toward solid
    smooth       median filter size (odd); removes single-pixel noise, rounds corners
    """
    x0, y0, rw, rh = [int(v) for v in region]
    base = noise_image(rw, rh, scale, seed, octaves).tobytes()
    warp = 0.4 * scale if warp is None else float(warp)
    if warp > 0:
        wx = noise_image(rw, rh, scale * 1.7, seed + 101, 2).tobytes()
        wy = noise_image(rw, rh, scale * 1.7, seed + 202, 2).tobytes()
    vals = bytearray(rw * rh)
    # biases are precomputed per row / column where possible
    edge_w = max(1.0, float(edge_width))
    opens = [(float(a[0]) - x0, float(a[1]) - y0, max(1.0, float(a[2])), max(1.0, float(a[3])),
              float(a[4]) if len(a) > 4 else 1.0) for a in open_areas]
    solids = [(float(a[0]) - x0, float(a[1]) - y0, max(1.0, float(a[2])), max(1.0, float(a[3])),
               float(a[4]) if len(a) > 4 else 1.0) for a in solid_areas]
    for y in range(rh):
        fy = y / max(1, rh - 1)
        row_bias = floor * max(0.0, fy - 0.55) / 0.45 * 110 + ceiling * max(0.0, 0.45 - fy) / 0.45 * 110
        dy_edge = min(y, rh - 1 - y)
        for x in range(rw):
            i = y * rw + x
            if warp > 0:
                sx = int(x + (wx[i] - 128) / 128.0 * warp)
                sy = int(y + (wy[i] - 128) / 128.0 * warp)
                sx = 0 if sx < 0 else (rw - 1 if sx >= rw else sx)
                sy = 0 if sy < 0 else (rh - 1 if sy >= rh else sy)
                v = base[sy * rw + sx]
            else:
                v = base[i]
            v = v + row_bias
            if edge_solid > 0:
                d = min(x, rw - 1 - x, dy_edge)
                if d < edge_w:
                    v += edge_solid * (1.0 - d / edge_w) * 140
            for cx, cy, rx, ry, s in opens:
                ex, ey = (x - cx) / rx, (y - cy) / ry
                q = ex * ex + ey * ey
                if q < 1.6:
                    v -= s * 160 * max(0.0, 1.0 - q / 1.6) ** 0.7
            for cx, cy, rx, ry, s in solids:
                ex, ey = (x - cx) / rx, (y - cy) / ry
                q = ex * ex + ey * ey
                if q < 1.6:
                    v += s * 160 * max(0.0, 1.0 - q / 1.6) ** 0.7
            vals[i] = 0 if v < 0 else (255 if v > 255 else int(v))
    t = _percentile_threshold(vals, range(rw * rh), density)
    region_mask = Image.frombytes("L", (rw, rh), bytes(vals)).point(lambda v: 255 if v > t else 0)
    if smooth and smooth >= 3:
        region_mask = region_mask.filter(ImageFilter.MedianFilter(smooth | 1))
    full = Image.new("L", (w, h), 0)
    full.paste(region_mask, (x0, y0))
    return full


def tunnel_mask(w: int, h: int, points, radius: float, seed: int, wobble: float = 0.3, drift: float = 6.0) -> Image.Image:
    """Wobbly tunnel along a polyline ('L', 255 = carve)."""
    m = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(m)
    pts = [(float(p[0]), float(p[1])) for p in points]
    total = sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(pts, pts[1:]))
    n = max(2, int(total / 2) + 1)
    rad_n = noise_1d(n, 40, seed)
    off_n = noise_1d(n, 70, seed + 7)
    k = 0
    for a, b in zip(pts, pts[1:]):
        seg = math.hypot(b[0] - a[0], b[1] - a[1])
        steps = max(1, int(seg / 2))
        nx, ny = (-(b[1] - a[1]) / seg, (b[0] - a[0]) / seg) if seg > 0 else (0.0, 0.0)
        for s in range(steps + 1):
            t = s / steps
            kk = min(n - 1, k)
            r = radius * (1.0 + wobble * rad_n[kk])
            off = drift * off_n[kk]
            cx = a[0] + (b[0] - a[0]) * t + nx * off
            cy = a[1] + (b[1] - a[1]) * t + ny * off
            d.ellipse([cx - r, cy - r * 0.92, cx + r, cy + r * 0.92], fill=255)
            k += 1
    return m.filter(ImageFilter.MedianFilter(3))


def cavern_mask(w: int, h: int, cx: float, cy: float, rx: float, ry: float, seed: int, roughness: float = 0.22,
                flat_floor: bool = True) -> Image.Image:
    """Blob-shaped chamber with a noisy outline; flat_floor keeps the lower part calmer (easier to stand on)."""
    m = Image.new("L", (w, h), 0)
    n = 160
    rn = noise_1d(n + 1, 18, seed)
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        r = 1.0 + roughness * rn[i]
        if flat_floor and math.sin(a) > 0.35:            # lower arc: less noise, slightly flattened
            r = 1.0 + roughness * 0.35 * rn[i]
            r *= 0.92 + 0.08 * (1 - math.sin(a))
        pts.append((cx + math.cos(a) * rx * r, cy + math.sin(a) * ry * r))
    ImageDraw.Draw(m).polygon(pts, fill=255)
    return m.filter(ImageFilter.MedianFilter(3))


def ledge_mask(w: int, h: int, x: float, y: float, length: float, thickness: float, seed: int,
               bump: float = 1.2, taper: float = 0.6, drips: int = 3) -> Image.Image:
    """Natural ledge: bumpy top near y, tapered ends, ragged underside with a few short drips."""
    m = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(m)
    n = max(2, int(length))
    top_n = noise_1d(n + 1, 14, seed)
    bot_n = noise_1d(n + 1, 9, seed + 3)
    tops, bots = [], []
    for i in range(n + 1):
        t = i / n
        env = math.sin(math.pi * t) ** taper if taper > 0 else 1.0
        th = max(2.0, thickness * (0.35 + 0.65 * env) + 1.5 * bot_n[i])
        ty = y + bump * top_n[i]
        tops.append((x + i, ty))
        bots.append((x + i, ty + th))
    d.polygon(tops + bots[::-1], fill=255)
    rng = random.Random(seed)
    for _ in range(drips):
        px = x + rng.uniform(0.2, 0.8) * length
        i = max(0, min(n, int(px - x)))
        by = bots[i][1]
        ln = rng.uniform(4, 10)
        wd = rng.uniform(2, 3.5)
        d.polygon([(px - wd, by - 1), (px + wd, by - 1), (px + rng.uniform(-1, 1), by + ln)], fill=255)
    return m


def spike_masks(solid: Image.Image, seed: int, *, down_prob: float, up_prob: float, down_len=(6, 22), up_len=(4, 10),
                min_gap: int = 7, region=None, clearance: int = 6) -> Image.Image:
    """Stalactites (down) from ceilings and stalagmites (up) from floors. Returns an 'L' mask of the spikes only.
    clearance: open px a stalactite must leave under its tip (raise it where passages are low: a player needs ~20)."""
    w, h = solid.size
    s = solid.load()
    out = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(out)
    rng = random.Random(seed)
    x0, y0, rw, rh = region or (0, 0, w, h)
    last_down: dict[int, int] = {}
    last_up: dict[int, int] = {}
    for y in range(max(1, y0), min(h - 1, y0 + rh)):
        for x in range(max(1, x0), min(w - 1, x0 + rw)):
            if s[x, y] > 127 and s[x, y + 1] <= 127 and s[x - 1, y] > 127 and s[x + 1, y] > 127:
                if rng.random() < down_prob and x - last_down.get(y // 8, -99) >= min_gap:
                    ln = rng.uniform(*down_len)
                    clear = 0
                    while clear < ln + clearance and y + 1 + clear < h and s[x, y + 1 + clear] <= 127:
                        clear += 1
                    if clear >= ln + clearance:
                        wd = max(1.5, ln / rng.uniform(3.2, 4.5))
                        tip = x + rng.uniform(-1.5, 1.5)
                        d.polygon([(x - wd, y), (x + wd, y), (tip, y + ln)], fill=255)
                        last_down[y // 8] = x
            if s[x, y] > 127 and s[x, y - 1] <= 127 and s[x - 1, y] > 127 and s[x + 1, y] > 127:
                if rng.random() < up_prob and x - last_up.get(y // 8, -99) >= min_gap * 3:
                    ln = rng.uniform(*up_len)
                    clear = 0
                    while clear < ln + 22 and y - 1 - clear >= 0 and s[x, y - 1 - clear] <= 127:
                        clear += 1
                    if clear >= ln + 22:
                        wd = max(2.0, ln / rng.uniform(2.0, 3.0))
                        d.polygon([(x - wd, y), (x + wd, y), (x + rng.uniform(-1, 1), y - ln)], fill=255)
                        last_up[y // 8] = x
    return out


def cells_mask(rows, cell: int, w: int, h: int, x0: int, y0: int, seed: int, *, blur: float = 4.0,
               lump: float = 80.0, lump_scale: float = 14.0, grain: float = 26.0) -> tuple[Image.Image, Image.Image]:
    """A coarse cell map turned into organic rock, the way the game's wang-tile biomes (the Mines) read: each character
    of `rows` is a `cell` px square - '#' rock, '.' air, ' ' outside (left alone; counts as air for the shapes). The
    blocky map is blurred (corners round off, a lone cell becomes a lump) and fractal noise moves the edges by a few
    pixels (lump: 0..255 steps at `lump_scale` px; grain: finer bumps). Keep lump + grain < 128 or noise makes lumps
    in open air. Returns (rock: 'L' 255 = rock, area: 'L' 255 = the '#' and '.' cells), both w x h."""
    gw = max((len(r) for r in rows), default=0)
    gh = len(rows)
    coarse = Image.new("L", (gw, gh), 0)
    defined = Image.new("L", (gw, gh), 0)
    cp, dp = coarse.load(), defined.load()
    for r, row in enumerate(rows):
        for c, ch in enumerate(row):
            if ch == "#":
                cp[c, r] = 255
            if ch in "#.":
                dp[c, r] = 255
    rock = Image.new("L", (w, h), 0)
    rock.paste(organic_mask(coarse, cell, seed, blur=blur, lump=lump, lump_scale=lump_scale, grain=grain), (x0, y0))
    area = Image.new("L", (w, h), 0)
    area.paste(defined.resize((gw * cell, gh * cell), Image.NEAREST), (x0, y0))
    return rock, area


def organic_mask(coarse: Image.Image, cell: int, seed: int, *, blur: float = 4.0, lump: float = 80.0,
                 lump_scale: float = 14.0, grain: float = 26.0) -> Image.Image:
    """A coarse 'L' map (one pixel per cell: 255 solid, 0 open, 128 half - e.g. a built block that must not grow rock
    around it) -> an 'L' mask (255 = solid) `cell` times bigger: blocks upscaled, blurred, moved by fractal noise,
    thresholded in the middle (cells_mask, the wang op)."""
    gw, gh = coarse.size
    bw, bh = gw * cell, gh * cell
    field = coarse.resize((bw, bh), Image.NEAREST).filter(ImageFilter.GaussianBlur(blur))
    n1 = noise_image(bw, bh, lump_scale, seed, octaves=3).tobytes()
    n2 = noise_image(bw, bh, 4.5, seed + 1, octaves=2).tobytes()
    fb = field.tobytes()
    out = bytearray(bw * bh)
    for i in range(bw * bh):
        v = fb[i] + (n1[i] - 128) * lump / 128.0 + (n2[i] - 128) * grain / 128.0
        if v > 127.5:
            out[i] = 255
    return Image.frombytes("L", (bw, bh), bytes(out))


# ----------------------------------------------------------------------------------------------- naturalize
def naturalize(img: Image.Image, *, base: set, solid: set, air=AIR, seed: int = 1, top=(), top_supported: set = frozenset(),
               ceiling_moss: float = 0.0, ceiling_moss_mat=None, wall_moss: float = 0.0, wall_moss_mat=None,
               roots: float = 0.0, root_mat=None, root_len=(4, 18), ceiling_plants: float = 0.0, plant_mat=None,
               patches=(), region=None) -> dict:
    """Dress the surfaces of `base` materials in place. Colours are RGB tuples; returns simple stats.

    top              [(rgb, min_px, max_px), ...] layers from the top surface downward (e.g. grass, then soil)
    top_supported    rgbs among `top` that are powders: only placed where the pixel below AND both diagonals below
                     are solid (so nothing slides off ledge edges when the arena loads)
    ceiling_moss     0..1 coverage of ceilings (noise-modulated), wall_moss likewise for side walls
    roots            0..1 chance per ceiling column-run pixel of a hanging root strand (static material, root_mat)
    ceiling_plants   0..1 chance of a ceiling-plant pixel under a ceiling (the engine grows hanging sprites on it)
    patches          [(rgb, scale, density, min_depth), ...] replace deep base pixels in noise blobs (tone, ore veins)
    """
    w, h = img.size
    px = img.load()
    rng = random.Random(seed)
    x0, y0, rw, rh = region or (0, 0, w, h)
    x1, y1 = min(w, x0 + rw), min(h, y0 + rh)
    stats = {"top": 0, "moss": 0, "roots": 0, "plants": 0, "patch": 0}
    orig = img.copy()
    op = orig.load()

    def is_solid(x, y):
        return 0 <= x < w and 0 <= y < h and tuple(op[x, y][:3]) in solid

    def is_air(x, y):
        return 0 <= x < w and 0 <= y < h and tuple(op[x, y][:3]) == air

    def is_base(x, y):
        return 0 <= x < w and 0 <= y < h and tuple(op[x, y][:3]) in base

    # depth map for patches: distance (up to 8) from air, cheap 4-neighbour erosion on a downscaled copy is not exact
    # enough near thin features, so do a direct bounded search per base pixel instead (only for patch pixels)
    def depth_at(x, y, cap):
        for r in range(1, cap + 1):
            for dx, dy in ((r, 0), (-r, 0), (0, r), (0, -r)):
                if is_air(x + dx, y + dy):
                    return r
        return cap + 1

    # 1. patches inside the rock (tone variation, ore veins)
    for k, (rgb, scale, density, min_depth) in enumerate(patches):
        nz = noise_image(w, h, scale, seed + 31 * (k + 1), octaves=3).tobytes()
        inside = [y * w + x for y in range(y0, y1) for x in range(x0, x1) if is_base(x, y)]
        if not inside:
            continue
        t = _percentile_threshold(nz, inside, density)
        for i in inside:
            if nz[i] > t:
                x, y = i % w, i // w
                if min_depth <= 0 or depth_at(x, y, min_depth) > min_depth:
                    px[x, y] = tuple(rgb)
                    stats["patch"] += 1

    # 2. top layers (grass over soil...) by scanning each column downward
    if top:
        thick_n = [noise_1d(w, 26, seed + 50 + j) for j in range(len(top))]
        for x in range(x0, x1):
            y = y0 + 1
            while y < y1:
                if is_base(x, y) and is_air(x, y - 1):
                    depth = 0
                    for j, (rgb, tmin, tmax) in enumerate(top):
                        th = int(round(tmin + (tmax - tmin) * (thick_n[j][x] * 0.5 + 0.5)))
                        for _ in range(th):
                            yy = y + depth
                            if yy >= y1 or not is_base(x, yy):
                                break
                            rgb_t = tuple(rgb)
                            if rgb_t in top_supported and not (is_solid(x, yy + 1) and is_solid(x - 1, yy + 1)
                                                               and is_solid(x + 1, yy + 1)):
                                depth += 1
                                continue
                            px[x, yy] = rgb_t
                            stats["top"] += 1
                            depth += 1
                    y += max(1, depth)
                else:
                    y += 1

    # 3. moss on ceilings and walls (noise-modulated coverage)
    if (ceiling_moss > 0 and ceiling_moss_mat) or (wall_moss > 0 and wall_moss_mat):
        cov = noise_image(w, h, 24, seed + 77, octaves=2).tobytes()
        for y in range(y0, y1):
            for x in range(x0, x1):
                if not is_base(x, y):
                    continue
                c = cov[y * w + x] / 255.0
                if ceiling_moss > 0 and ceiling_moss_mat and is_air(x, y + 1) and c > 1.0 - ceiling_moss:
                    px[x, y] = tuple(ceiling_moss_mat)
                    if is_base(x, y - 1) and c > 1.0 - ceiling_moss * 0.5:
                        px[x, y - 1] = tuple(ceiling_moss_mat)
                    stats["moss"] += 1
                elif wall_moss > 0 and wall_moss_mat and (is_air(x - 1, y) or is_air(x + 1, y)) and not is_air(x, y - 1) \
                        and c > 1.0 - wall_moss:
                    px[x, y] = tuple(wall_moss_mat)
                    stats["moss"] += 1

    # 4. hanging roots and ceiling plants (painted into air below ceilings)
    if (roots > 0 and root_mat) or (ceiling_plants > 0 and plant_mat):
        for y in range(y0, y1 - 1):
            for x in range(x0, x1):
                if not (is_base(x, y) and is_air(x, y + 1)):    # only under dressed rock, never the arena border
                    continue
                if roots > 0 and root_mat and rng.random() < roots:
                    ln = rng.randint(*root_len)
                    cx, cy = x, y + 1
                    for step in range(ln):
                        if not is_air(cx, cy):
                            break
                        px[cx, cy] = tuple(root_mat)
                        stats["roots"] += 1
                        if step < 3 and is_air(cx + 1, cy) and rng.random() < 0.5:
                            px[cx + 1, cy] = tuple(root_mat)          # thicker near the ceiling
                        if rng.random() < 0.18:
                            nx = cx + rng.choice((-1, 1))
                            if is_air(nx, cy):
                                cx = nx
                                px[cx, cy] = tuple(root_mat)
                        cy += 1
                elif ceiling_plants > 0 and plant_mat and rng.random() < ceiling_plants:
                    px[x, y + 1] = tuple(plant_mat)
                    stats["plants"] += 1
    return stats


# ----------------------------------------------------------------------------------------------- background
BG_STYLES = {
    # base colour, highlight colour (RGB). Darker than the terrain so the playfield reads clearly, but not so dark
    # that the back wall vanishes in the game's lighting (0.2.1 playtest: too dark).
    "cave": ((52, 48, 56), (96, 88, 92)),
    "earth": ((60, 48, 38), (106, 86, 64)),
    "ice": ((58, 74, 92), (122, 148, 170)),
    "fungal": ((52, 42, 66), (100, 80, 124)),
    "ruins": ((70, 62, 50), (124, 110, 86)),
    "mine": ((66, 48, 33), (120, 88, 60)),
    # 0.3.15 (CR-047): dark blue-grey cave rock, as dark as the Mines' own back wall (no planks) - the fallback under a
    # back wall the mod paints from the game's own picture at start-up (background.game_texture)
    "slate": ((17, 19, 25), (44, 48, 60)),
}


def tileable_noise(size: int, cell: float, seed: int, octaves: int = 3, persistence: float = 0.5) -> bytes:
    """Seamlessly tiling fractal noise (size x size, 'L' bytes): each octave's random grid wraps around."""
    acc = None
    weight_sum, amp = 0.0, 1.0
    c = float(cell)
    for o in range(octaves):
        g = max(2, int(round(size / max(1.0, c))))
        rnd = random.Random(seed * 131 + o * 7)
        small = Image.frombytes("L", (g, g), bytes(rnd.randrange(256) for _ in range(g * g)))
        mosaic = Image.new("L", (g * 3, g * 3))
        for ty in range(3):
            for tx in range(3):
                mosaic.paste(small, (tx * g, ty * g))
        big = mosaic.resize((size * 3, size * 3), Image.BICUBIC).crop((size, size, size * 2, size * 2))
        weight_sum += amp
        acc = big if acc is None else Image.blend(acc, big, amp / weight_sum)
        amp *= persistence
        c /= 2.0
    lo, hi = acc.getextrema()
    if hi > lo:
        acc = acc.point(lambda v: int((v - lo) * 255 / (hi - lo)))
    return acc.tobytes()


def _mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def background_image(w: int, h: int, style: str, seed: int, solid_mask: Image.Image | None = None) -> Image.Image:
    """Procedural back wall (RGBA, opaque). solid_mask (optional, 'L' 255 = terrain) adds soft contact shadows next to
    the terrain so the open space reads as depth."""
    if style not in BG_STYLES:
        raise ValueError(f"background style must be one of {sorted(BG_STYLES)}")
    c0, c1 = BG_STYLES[style]
    big = noise_image(w, h, 70, seed, octaves=4).tobytes()
    fine = noise_image(w, h, 9, seed + 1, octaves=2).tobytes()
    crack = noise_image(w, h, 34, seed + 3, octaves=3).tobytes()
    gate = noise_image(w, h, 50, seed + 4, octaves=2).tobytes()
    strata = noise_1d(h, 30, seed + 2)
    out = Image.new("RGB", (w, h))
    o = out.load()
    rng = random.Random(seed)
    for y in range(h):
        sb = strata[y] * 0.08
        for x in range(w):
            i = y * w + x
            v = (big[i] / 255.0) * 0.7 + (fine[i] / 255.0) * 0.3 + sb
            col = _mix(c0, c1, max(0.0, min(1.0, v)))
            if abs(crack[i] - 128) < 3 and gate[i] > 150:     # short, faint cracks (only in some areas)
                col = _mix(col, (12, 11, 14), 0.3)
            o[x, y] = col
    d = ImageDraw.Draw(out)
    if style == "ruins":
        bw, bh = 14, 7
        for row, y in enumerate(range(0, h, bh)):
            offx = (row % 2) * (bw // 2)
            for x in range(-bw, w, bw):
                shade = rng.uniform(-0.12, 0.12)
                box = [x + offx, y, x + offx + bw - 2, y + bh - 2]
                if rng.random() < 0.06:
                    continue                                 # missing brick: raw wall shows
                base = o[max(0, min(w - 1, x + offx + 2)), max(0, min(h - 1, y + 2))]
                col = tuple(max(0, min(255, int(c * (1.05 + shade)))) for c in base)
                d.rectangle(box, fill=col)
    elif style == "mine":
        for x in range(0, w, 7):                             # vertical planks
            shade = rng.uniform(-0.1, 0.1)
            for y in range(h):
                c = o[x, y]
                o[x, y] = tuple(max(0, int(v * 0.7)) for v in c)          # plank seams
            for xx in range(x + 1, min(w, x + 7)):
                for y in range(0, h, 1):
                    c = o[xx, y]
                    o[xx, y] = tuple(max(0, min(255, int(v * (1.0 + shade)))) for v in c)
        for y in range(40, h, 96):                           # horizontal support beams
            d.rectangle([0, y, w, y + 6], fill=(58, 42, 28))
            d.line([0, y + 6, w, y + 6], fill=(30, 22, 15))
    if solid_mask is not None:
        shadow = solid_mask.filter(ImageFilter.GaussianBlur(7)).point(lambda v: int(v * 0.6))
        out = Image.composite(Image.new("RGB", (w, h), (10, 9, 12)), out, shadow)
    rgba = out.convert("RGBA")
    return rgba


# wood of the mine-support frames in a back wall: body, shadow edge, lit edge (dark - it stands in the back wall)
FRAME_WOOD = ((47, 36, 23), (29, 22, 14), (66, 51, 32))


def back_frames(bg: Image.Image, solid: Image.Image, region, seed: int, *, spacing=(56, 110), width=(30, 44),
                min_h: int = 34, max_h: int = 64, mirror: bool = False) -> tuple[Image.Image, int]:
    """Wooden mine-support frames painted INTO the back wall `bg` (RGBA, in place) - scenery, nothing to bump into
    (CR-047): where a passage is min_h..max_h px tall with a level floor and ceiling over a frame's width, two posts
    stand on the floor and a beam with corner braces runs under the ceiling. solid: 'L' 255 = terrain. region:
    [x, y, w, h] to look in. mirror: look in the left half only and draw every frame's mirror image too (mirror_x
    arenas). Returns (mask 'L' 255 = frame pixels, number of frames on the left / only side)."""
    w, h = bg.size
    s = solid.load()
    rng = random.Random(seed)
    x0, y0, rw, rh = [int(v) for v in region]
    x1, y1 = min(w - 1, x0 + rw), min(h - 1, y0 + rh)
    if mirror:
        x1 = min(x1, w // 2 - 2)
    shape = Image.new("L", (w, h), 0)                      # 1 wood, 2 lit edge, 3 shadow edge
    d = ImageDraw.Draw(shape)

    def runs(x):
        out, top = [], None
        for y in range(max(1, y0), y1):
            air = s[x, y] < 128
            if air and top is None and s[x, y - 1] >= 128:
                top = y
            elif not air and top is not None:
                out.append((top, y - 1))
                top = None
        return out

    def is_open(xa, xb, ya, yb):
        """mostly open air between the posts (a lump or two may hide part of the frame)"""
        cells = [(xx, yy) for xx in range(xa, xb + 1) for yy in range(ya, yb + 1)]
        return bool(cells) and sum(1 for xx, yy in cells if s[xx, yy] < 128) >= 0.85 * len(cells)

    count = 0
    x = x0 + 4
    while x < x1:
        fw = rng.randint(*width)
        x2 = x + fw - 1
        placed = False
        if x2 < x1:
            for t, b in runs(x):
                if not (min_h <= b - t + 1 <= max_h):
                    continue
                for t2, b2 in runs(x2):
                    if abs(t2 - t) > 9 or abs(b2 - b) > 7 or not (min_h <= b2 - t2 + 1 <= max_h):
                        continue
                    ceil, floor = max(t, t2), min(b, b2)
                    if floor - ceil < min_h - 8 or not is_open(x + 4, x2 - 4, ceil + 4, floor - 2):
                        continue
                    for p0, bot in ((x, b), (x2 - 3, b2)):          # posts, standing on the floor
                        d.rectangle([p0, ceil, p0 + 3, bot], fill=1)
                        d.line([p0, ceil, p0, bot], fill=2)
                        d.line([p0 + 3, ceil, p0 + 3, bot], fill=3)
                    d.rectangle([x - 1, ceil, x2 + 1, ceil + 3], fill=1)  # the beam under the ceiling
                    d.line([x - 1, ceil, x2 + 1, ceil], fill=2)
                    d.line([x - 1, ceil + 3, x2 + 1, ceil + 3], fill=3)
                    br = max(4, min(9, (floor - ceil) // 4))             # corner braces
                    d.polygon([(x + 4, ceil + 4), (x + 4 + br, ceil + 4), (x + 4, ceil + 4 + br)], fill=1)
                    d.polygon([(x2 - 4, ceil + 4), (x2 - 4 - br, ceil + 4), (x2 - 4, ceil + 4 + br)], fill=1)
                    count += 1
                    placed = True
                    break
                if placed:
                    break
        x = x2 + rng.randint(*spacing) if placed else x + 6
    if mirror:
        half = w // 2
        shape.paste(ImageOps.mirror(shape.crop((0, 0, half, h))), (w - half, 0))
    box = shape.getbbox()
    if box:
        sp, o = shape.load(), bg.load()
        for y in range(box[1], box[3]):
            for x in range(box[0], box[2]):
                v = sp[x, y]
                if v:
                    c = FRAME_WOOD[{1: 0, 2: 2, 3: 1}[v]]
                    if v == 1 and rng.random() < 0.16:                 # grain
                        c = tuple(int(ch * 0.8) for ch in c)
                    o[x, y] = (c[0], c[1], c[2], 255)
    return shape.point(lambda v: 255 if v else 0), count
