"""Can a player get from every spawn point to every other one without digging? (CR-044)

A player is a small box (the game's player: collision x -2..+2, y -4.5..+2.1 around the entity origin) that walks,
swims and - with levitation - flies through anything that isn't terrain. This module rebuilds where that box fits
(open air, gases, liquids) and flood-fills from each spawn:
  * terrain, the unbreakable walls, powders (sand, soil, snow...) and physics materials block;
  * hazard liquids (lava, acid, toxic sludge) count as a way through only in the second, "hazard" pass - a spawn whose
    only way out is a swim through lava is reported as well;
  * in wild arenas "keep" (#000000, the game's own terrain at runtime) counts as solid rock - the carved pods, tunnels
    and cavern alone must connect the spawns.
Used by check_spawns.py. Pure Pillow (no numpy): the box fit is two passes of shifted-image minimums, the fill a
scanline flood fill over a bytearray.
"""
from __future__ import annotations

from PIL import Image, ImageChops

# the box the player's origin needs, relative to the origin (cells covered by the collision AABB)
PLAYER_BOX = (-2, 2, -5, 2)          # x0, x1, y0, y1 (inclusive)
# a roomier box: passages narrower than this are tight squeezes that a little fallen powder can close
ROOMY_BOX = (-3, 3, -9, 2)

HAZARD_TAGS = ("[lava]", "[acid]", "[radioactive]")
BLOCKING_ROLES = {"solid", "wall", "powder", "box2d", "unknown"}


def classify(img: Image.Image, pal, keep_is_open: bool) -> tuple[Image.Image, Image.Image]:
    """(safe mask, hazard-inclusive mask) - "L" images, 255 = a cell the player can be in"""
    from arenalib import AIR_RGB, KEEP_RGB  # noqa: E402 (same folder; arenalib imports are heavy)
    safe_lut, any_lut = {}, {}
    for _, rgb in img.getcolors(maxcolors=img.size[0] * img.size[1] + 1) or []:
        rgb = tuple(rgb[:3])
        if rgb == AIR_RGB:
            ok_safe = ok_any = True
        elif rgb == KEEP_RGB:
            ok_safe = ok_any = keep_is_open
        else:
            role = pal.role_of(rgb)
            if role in BLOCKING_ROLES:
                ok_safe = ok_any = False
            else:
                m = pal.by_rgb.get(rgb) or {}
                tags = m.get("tags") or ""
                hazard = any(t in tags for t in HAZARD_TAGS)
                ok_any = True
                ok_safe = not hazard
        safe_lut[rgb], any_lut[rgb] = ok_safe, ok_any
    w, h = img.size
    src = img.convert("RGB").tobytes()
    safe, anyp = bytearray(w * h), bytearray(w * h)
    for i in range(w * h):
        rgb = (src[3 * i], src[3 * i + 1], src[3 * i + 2])
        if safe_lut[rgb]:
            safe[i] = 255
        if any_lut[rgb]:
            anyp[i] = 255
    return Image.frombytes("L", (w, h), bytes(safe)), Image.frombytes("L", (w, h), bytes(anyp))


def _shift(mask: Image.Image, dx: int, dy: int) -> Image.Image:
    out = Image.new("L", mask.size, 0)          # outside the image = blocked
    out.paste(mask, (dx, dy))
    return out


def fit(mask: Image.Image, box=PLAYER_BOX) -> Image.Image:
    """255 where the box (relative to the origin) lies entirely in passable cells"""
    x0, x1, y0, y1 = box
    hmin = None
    for dx in range(x0, x1 + 1):
        s = _shift(mask, -dx, 0)
        hmin = s if hmin is None else ImageChops.darker(hmin, s)
    out = None
    for dy in range(y0, y1 + 1):
        s = _shift(hmin, 0, -dy)
        out = s if out is None else ImageChops.darker(out, s)
    return out


def components(free: Image.Image, seeds: list[tuple[int, int]]) -> tuple[list[int | None], dict[int, int]]:
    """label of each seed's region (None = the box doesn't fit there) and the size of every labelled region"""
    w, h = free.size
    grid = bytearray(free.tobytes())             # 255 free, 0 blocked, 1..254 = region labels
    labels: list[int | None] = []
    sizes: dict[int, int] = {}
    next_label = 1
    for sx, sy in seeds:
        if not (0 <= sx < w and 0 <= sy < h):
            labels.append(None)
            continue
        v = grid[sy * w + sx]
        if v == 0:
            labels.append(None)
            continue
        if v != 255:
            labels.append(v)
            continue
        lab = next_label
        next_label += 1
        sizes[lab] = _fill(grid, w, h, sx, sy, lab)
        labels.append(lab)
    return labels, sizes


def _fill(grid: bytearray, w: int, h: int, x: int, y: int, lab: int) -> int:
    """scanline flood fill of the 255-region containing (x, y) with `lab`; returns the number of cells filled"""
    count = 0
    stack = [(x, y)]
    while stack:
        x, y = stack.pop()
        row = y * w
        if grid[row + x] != 255:
            continue
        l = x
        while l > 0 and grid[row + l - 1] == 255:
            l -= 1
        r = x
        while r < w - 1 and grid[row + r + 1] == 255:
            r += 1
        grid[row + l:row + r + 1] = bytes([lab]) * (r - l + 1)
        count += r - l + 1
        for ny in (y - 1, y + 1):
            if 0 <= ny < h:
                nrow = ny * w
                i = l
                while i <= r:
                    if grid[nrow + i] == 255:
                        stack.append((i, ny))
                        while i <= r and grid[nrow + i] == 255:
                            i += 1
                    i += 1
    return count


def origin_for(free: Image.Image, fx: int, fy: int) -> tuple[int, int] | None:
    """the player's origin standing at feet pixel (fx, fy): the first fitting spot from 2 px above the feet upwards"""
    w, h = free.size
    px = free.load()
    for dy in range(2, 10):
        for dx in (0, -1, 1, -2, 2):
            x, y = fx + dx, fy - dy
            if 0 <= x < w and 0 <= y < h and px[x, y] == 255:
                return x, y
    return None


def check(img: Image.Image, pal, spawns: list[tuple[int, int]], wild: bool, box=PLAYER_BOX) -> dict:
    """{ 'safe': [label per spawn], 'any': [...], 'sizes_safe': {...}, 'sizes_any': {...}, 'origins': [...] }"""
    safe_mask, any_mask = classify(img, pal, keep_is_open=not wild)
    out = {}
    for key, mask in (("safe", safe_mask), ("any", any_mask)):
        free = fit(mask, box)
        origins = [origin_for(free, x, y) for x, y in spawns]
        seeds = [o if o else (-1, -1) for o in origins]
        labels, sizes = components(free, seeds)
        out[key], out["sizes_" + key] = labels, sizes
        if key == "safe":
            out["origins"] = origins
    return out


def problems(name: str, spawns: list[tuple[int, int]], res: dict, box_label: str) -> list[str]:
    """human-readable problems: spawns that can't reach the others without digging (or only through a hazard)"""
    found = []
    safe, anyp = res["safe"], res["any"]
    sizes = res["sizes_safe"]
    if any(l is None for l in safe):
        for i, l in enumerate(safe):
            if l is None:
                found.append(f"{name} spawn #{i + 1} {spawns[i]}: no room for a player ({box_label}) at the spawn")
    labs = [l for l in safe if l is not None]
    if len(set(labs)) > 1:
        main = max(set(labs), key=lambda l: (labs.count(l), sizes.get(l, 0)))
        for i, l in enumerate(safe):
            if l is not None and l != main:
                via_hazard = anyp[i] is not None and anyp[i] == anyp[safe.index(main)]
                where = "only through lava / acid / toxic sludge" if via_hazard else "without digging"
                found.append(f"{name} spawn #{i + 1} {spawns[i]}: can't reach the other spawns {where} "
                             f"({box_label}; its open area is {sizes.get(l, 0)} cells, the main one "
                             f"{sizes.get(main, 0)})")
    return found
