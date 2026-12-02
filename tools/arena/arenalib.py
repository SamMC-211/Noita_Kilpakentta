"""Core arena library: palette loading, spec rasterisation, validation, preview rendering and file output.

Arena = one pixel scene. Files written per arena (mods/noita_kilpakentta/files/arenas/<id>/):
  materials.png  opaque 8-bit RGB material map (every pixel is a material's wang colour; empty space = air #000042)
  arena.json     tool metadata (source of truth for arena.lua)
  arena.lua      runtime metadata loaded by the mod (GENERATED from arena.json)
Preview (not shipped): arenas_src/previews/<id>.png

Coordinates: pixels, origin = top-left of the arena image. A spawn point is the *feet* position of a player:
the pixel directly above the floor. The mod converts it to world space (arena origin + spawn - feet offset).
"""
from __future__ import annotations

import json
import math
import random
import subprocess
import sys
import time
from dataclasses import dataclass, field
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from noita_paths import ARENAS_DIR, ARENAS_SRC, MOD_ID, PALETTE_DIR, PROJECT_ROOT  # noqa: E402

# ~1 screen = 427x242 world px at Noita's default virtual resolution.
SCREEN_W, SCREEN_H = 427, 242
SIZE_CLASSES = {"S": (420, 240), "M": (640, 360), "L": (848, 480)}
MAX_W, MAX_H = 900, 520          # hard cap (~2.1 x 2.1 screens)
MIN_BORDER = 4                    # outermost ring that must be unbreakable wall
SPAWN_CLEAR_W, SPAWN_CLEAR_H = 9, 20   # air box above a spawn's feet (player is ~6x17 px)
SPAWN_GROUND_SEARCH = 32          # px below a spawn to look for ground before warning
FLUID_WARN_FRACTION = 0.08        # warn when liquids+powders+gases exceed this share of the interior

AIR_RGB = (0x00, 0x00, 0x42)


def hex_to_rgb(h: str) -> tuple[int, int, int]:
    h = h.strip().lstrip("#")
    if len(h) == 8:
        h = h[2:]
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)


def rgb_to_hex(c) -> str:
    return "%02X%02X%02X" % tuple(c[:3])


# ----------------------------------------------------------------------------------------------- palette
@dataclass
class Palette:
    by_name: dict[str, dict]
    by_rgb: dict[tuple, dict]
    ambiguous: dict[tuple, list[str]]
    markers: dict[str, tuple]
    roles: dict[str, str]             # material name -> curated role (wall/solid/liquid/powder/gas/box2d/air)

    def rgb(self, material: str) -> tuple[int, int, int]:
        if material in (None, "air"):
            return AIR_RGB
        if material in self.markers:
            return self.markers[material]
        m = self.by_name.get(material)
        if m is None or not m.get("rgb"):
            raise ValueError(f"unknown material '{material}' (see docs/generated/arena_palette.md or vendor/palette/materials.json)")
        key = hex_to_rgb(m["rgb"])
        if key in self.ambiguous:
            raise ValueError(f"material '{material}' shares its RGB with {self.ambiguous[key]} - pixel scenes cannot tell them apart")
        return key

    def role_of(self, rgb: tuple) -> str:
        if rgb == AIR_RGB:
            return "air"
        m = self.by_rgb.get(rgb)
        if m is None:
            return "unknown"
        if m["name"] in self.roles:
            return self.roles[m["name"]]
        if m.get("box2d"):
            return "box2d"
        ct = (m.get("cell_type") or "").lower()
        if ct == "gas" or ct == "fire":
            return "gas"
        if ct == "liquid" and m.get("liquid_static") != "1":
            return "powder" if m.get("liquid_sand") == "1" else "liquid"
        return "solid"

    def look(self, rgb: tuple) -> tuple[int, int, int]:
        """Approximate in-game colour for previews."""
        if rgb == AIR_RGB:
            return (24, 22, 32)
        m = self.by_rgb.get(rgb)
        if m and m.get("look"):
            return hex_to_rgb(m["look"])
        return rgb


def load_palette() -> Palette:
    pj = PALETTE_DIR / "materials.json"
    if not pj.is_file():
        # build it on demand
        subprocess.run([sys.executable, str(HERE / "palette.py")], check=True)
    data = json.loads(pj.read_text(encoding="utf-8"))
    mats = data["materials"]
    by_rgb: dict[tuple, dict] = {}
    ambiguous: dict[tuple, list[str]] = {}
    for m in mats.values():
        if not m.get("rgb"):
            continue
        key = hex_to_rgb(m["rgb"])
        if key in by_rgb:
            ambiguous.setdefault(key, [by_rgb[key]["name"]]).append(m["name"])
        else:
            by_rgb[key] = m
    roles = {x["name"]: x["role"] for grp in data["curated"] for x in grp["materials"]}
    markers = {k: hex_to_rgb(v["rgb"]) for k, v in data["markers"].items()}
    return Palette(mats, by_rgb, ambiguous, markers, roles)


def wall_materials(pal: Palette) -> set[tuple]:
    return {pal.rgb(n) for n, r in pal.roles.items() if r == "wall"}


# ----------------------------------------------------------------------------------------------- arena
@dataclass
class Arena:
    id: str
    name: str
    image: Image.Image                       # RGB
    spawns: list[tuple[int, int]] = field(default_factory=list)
    author: str = "unknown"
    description: str = ""
    tags: list[str] = field(default_factory=list)
    players: tuple[int, int] = (2, 4)
    source: str = "spec"                      # spec | hand
    source_file: str = ""
    extra: dict = field(default_factory=dict)

    @property
    def size(self) -> tuple[int, int]:
        return self.image.size


@dataclass
class Report:
    errors: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)
    stats: dict = field(default_factory=dict)

    @property
    def ok(self) -> bool:
        return not self.errors

    def print(self, label: str) -> None:
        status = "OK" if self.ok else "FAILED"
        print(f"[{status}] {label}  {self.stats}")
        for e in self.errors:
            print("   ERROR:", e)
        for w in self.warnings:
            print("   warn :", w)


def resolve_size(size) -> tuple[int, int]:
    if isinstance(size, str):
        if size.upper() not in SIZE_CLASSES:
            raise ValueError(f"size must be one of {list(SIZE_CLASSES)} or [w, h]")
        return SIZE_CLASSES[size.upper()]
    w, h = int(size[0]), int(size[1])
    return w, h


# ----------------------------------------------------------------------------------------------- rasteriser
class Canvas:
    def __init__(self, pal: Palette, w: int, h: int, fill: str | None, seed: int):
        self.pal, self.w, self.h = pal, w, h
        self.img = Image.new("RGB", (w, h), pal.rgb(fill or "air"))
        self.draw = ImageDraw.Draw(self.img)        # ImageDraw primitives are not anti-aliased
        self.rng = random.Random(seed)
        self.spawns: list[tuple[int, int]] = []

    # helpers -------------------------------------------------------------------------------
    def _air_mask(self) -> Image.Image:
        """1-bit mask of pixels that are currently air (fast: per-channel lookup tables)."""
        chans = self.img.split()
        masks = [ch.point(lambda v, t=t: 255 if v == t else 0) for ch, t in zip(chans, AIR_RGB)]
        return ImageChops.multiply(ImageChops.multiply(masks[0], masks[1]), masks[2]).convert("1")

    def _only_air_mask_paste(self, shape_img: Image.Image, color, only_air: bool) -> None:
        """Composite a 1-bit mask onto the canvas, optionally only over air pixels."""
        mask = ImageChops.logical_and(shape_img, self._air_mask()) if only_air else shape_img
        self.img.paste(color, (0, 0), mask)

    def _shape_mask(self) -> tuple[Image.Image, ImageDraw.ImageDraw]:
        m = Image.new("1", (self.w, self.h), 0)
        return m, ImageDraw.Draw(m)

    def _paint(self, op: dict, draw_fn) -> None:
        color = self.pal.rgb(op.get("material", "air"))
        if op.get("only_air"):
            m, d = self._shape_mask()
            draw_fn(d, 1)
            self._only_air_mask_paste(m, color, True)
        else:
            draw_fn(self.draw, color)

    # ops -----------------------------------------------------------------------------------
    def op_rect(self, op):
        x, y, w, h = int(op["x"]), int(op["y"]), int(op["w"]), int(op["h"])
        self._paint(op, lambda d, c: d.rectangle([x, y, x + w - 1, y + h - 1], fill=c))

    op_platform = op_rect

    def op_clear(self, op):
        op = {**op, "material": "air", "only_air": False}
        shape = op.get("shape", "rect")
        getattr(self, f"op_{shape}")(op)

    def op_ellipse(self, op):
        cx, cy, rx, ry = float(op["cx"]), float(op["cy"]), float(op["rx"]), float(op.get("ry", op["rx"]))
        self._paint(op, lambda d, c: d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=c))

    def op_polygon(self, op):
        pts = [tuple(map(float, p)) for p in op["points"]]
        self._paint(op, lambda d, c: d.polygon(pts, fill=c))

    def op_line(self, op):
        pts = [(float(op["x1"]), float(op["y1"])), (float(op["x2"]), float(op["y2"]))]
        width = int(op.get("width", 3))
        self._paint(op, lambda d, c: d.line(pts, fill=c, width=width))

    def op_pool(self, op):
        """Liquid basin: rim of rim_material on left/right/bottom, filled with the liquid."""
        x, y, w, h = int(op["x"]), int(op["y"]), int(op["w"]), int(op["h"])
        rim = int(op.get("rim", 4))
        rim_mat = op.get("rim_material", "rock_static")
        self.op_rect({"x": x - rim, "y": y, "w": w + 2 * rim, "h": h + rim, "material": rim_mat})
        self.op_rect({"x": x, "y": y, "w": w, "h": h, "material": op["material"]})

    def op_ascii(self, op):
        cell = op.get("cell", 8)
        cw, ch = (int(cell), int(cell)) if isinstance(cell, (int, float)) else (int(cell[0]), int(cell[1]))
        ox, oy = int(op.get("x", 0)), int(op.get("y", 0))
        legend = op["legend"]
        for r, row in enumerate(op["rows"]):
            for c, char in enumerate(row):
                if char not in legend:
                    raise ValueError(f"ascii op: character {char!r} (row {r}, col {c}) is not in the legend")
                mat = legend[char]
                if mat is None:
                    continue
                x0, y0 = ox + c * cw, oy + r * ch
                if mat == "spawn":
                    self.draw.rectangle([x0, y0, x0 + cw - 1, y0 + ch - 1], fill=AIR_RGB)
                    self.spawns.append((x0 + cw // 2, y0 + ch - 1))
                    continue
                self.draw.rectangle([x0, y0, x0 + cw - 1, y0 + ch - 1], fill=self.pal.rgb(mat))

    def op_noise(self, op):
        """Cellular-automata caves inside a region (organic terrain). Paints only over air by default."""
        x0, y0, rw, rh = op.get("region", [0, 0, self.w, self.h])
        cell = int(op.get("cell", 3))
        density = float(op.get("density", 0.45))
        steps = int(op.get("smooth", 4))
        rng = random.Random(op.get("seed", self.rng.randrange(1 << 30)))
        gw, gh = max(1, rw // cell), max(1, rh // cell)
        grid = [[rng.random() < density for _ in range(gw)] for _ in range(gh)]
        for _ in range(steps):
            new = [[False] * gw for _ in range(gh)]
            for gy in range(gh):
                for gx in range(gw):
                    n = 0
                    for dy in (-1, 0, 1):
                        for dx in (-1, 0, 1):
                            if dx == 0 and dy == 0:
                                continue
                            yy, xx = gy + dy, gx + dx
                            if yy < 0 or yy >= gh or xx < 0 or xx >= gw or grid[yy][xx]:
                                n += 1
                    new[gy][gx] = n >= 4 if grid[gy][gx] else n >= 5   # classic B5678/S45678 cave rule
            grid = new
        m, d = self._shape_mask()
        for gy in range(gh):
            for gx in range(gw):
                if grid[gy][gx]:
                    d.rectangle([x0 + gx * cell, y0 + gy * cell, x0 + gx * cell + cell - 1, y0 + gy * cell + cell - 1], fill=1)
        self._only_air_mask_paste(m, self.pal.rgb(op["material"]), op.get("only_air", True))

    def op_scatter(self, op):
        """Random blobs (cover / rubble)."""
        x0, y0, rw, rh = op.get("region", [0, 0, self.w, self.h])
        rmin, rmax = op.get("radius", [4, 10])
        rng = random.Random(op.get("seed", self.rng.randrange(1 << 30)))
        m, d = self._shape_mask()
        for _ in range(int(op.get("count", 10))):
            r = rng.uniform(rmin, rmax)
            cx, cy = rng.uniform(x0, x0 + rw), rng.uniform(y0, y0 + rh)
            d.ellipse([cx - r, cy - r * rng.uniform(0.5, 1.0), cx + r, cy + r * rng.uniform(0.5, 1.0)], fill=1)
        self._only_air_mask_paste(m, self.pal.rgb(op["material"]), op.get("only_air", True))

    # finishing ----------------------------------------------------------------------------
    def apply_symmetry(self, mode: str | None) -> None:
        if not mode or mode == "none":
            return
        w, h = self.w, self.h
        if mode == "mirror_x":          # left half is authoritative
            left = self.img.crop((0, 0, w // 2, h)).transpose(Image.FLIP_LEFT_RIGHT)
            self.img.paste(left, (w - w // 2, 0))
            extra = [(w - 1 - x, y) for x, y in self.spawns if x < w // 2]
        elif mode == "mirror_y":        # top half is authoritative
            top = self.img.crop((0, 0, w, h // 2)).transpose(Image.FLIP_TOP_BOTTOM)
            self.img.paste(top, (0, h - h // 2))
            extra = []
        elif mode == "rotate_180":      # top half is authoritative
            top = self.img.crop((0, 0, w, h // 2)).transpose(Image.ROTATE_180)
            self.img.paste(top, (0, h - h // 2))
            extra = [(w - 1 - x, h - 1 - y) for x, y in self.spawns if y < h // 2]
        else:
            raise ValueError("symmetry must be none | mirror_x | mirror_y | rotate_180")
        for s in extra:
            if s not in self.spawns:
                self.spawns.append(s)

    def apply_border(self, material: str, thickness: int) -> None:
        c = self.pal.rgb(material)
        t = int(thickness)
        self.draw.rectangle([0, 0, self.w - 1, t - 1], fill=c)
        self.draw.rectangle([0, self.h - t, self.w - 1, self.h - 1], fill=c)
        self.draw.rectangle([0, 0, t - 1, self.h - 1], fill=c)
        self.draw.rectangle([self.w - t, 0, self.w - 1, self.h - 1], fill=c)


def spawn_ok(img: Image.Image, x: int, y: int) -> bool:
    w, h = img.size
    px = img.load()
    half = SPAWN_CLEAR_W // 2
    for yy in range(y - SPAWN_CLEAR_H + 1, y + 1):
        for xx in range(x - half, x + half + 1):
            if xx < 0 or yy < 0 or xx >= w or yy >= h or px[xx, yy] != AIR_RGB:
                return False
    return True


def ground_below(img: Image.Image, pal: Palette, x: int, y: int) -> int | None:
    """Distance from the feet pixel down to the first standable (solid/wall) pixel, or None."""
    w, h = img.size
    px = img.load()
    for d in range(1, SPAWN_GROUND_SEARCH + 1):
        yy = y + d
        if yy >= h:
            return None
        if pal.role_of(px[x, yy]) in ("solid", "wall", "box2d"):
            return d
        if pal.role_of(px[x, yy]) not in ("air",):
            return None
    return None


def auto_spawns(img: Image.Image, pal: Palette, count: int, symmetry: str | None, min_dist: int = 110) -> list[tuple[int, int]]:
    """Pick spawn feet positions on standable ground, spread out (greedy farthest-point)."""
    w, h = img.size
    px = img.load()
    cands = []
    margin = 32                                   # keep spawns away from the border / corners
    x_limit = w // 2 - 12 if symmetry == "mirror_x" else w - margin
    for y in range(SPAWN_CLEAR_H + margin, h - margin, 2):
        for x in range(margin, x_limit, 3):
            if px[x, y] == AIR_RGB and pal.role_of(px[x, y + 1]) in ("solid", "wall") and spawn_ok(img, x, y):
                cands.append((x, y))
    if not cands:
        return []
    want = count if symmetry != "mirror_x" else max(1, math.ceil(count / 2))
    rng = random.Random(1234)
    chosen = [rng.choice(cands)]
    while len(chosen) < want:
        best, best_d = None, -1
        for c in cands:
            d = min((c[0] - s[0]) ** 2 + (c[1] - s[1]) ** 2 for s in chosen)
            if d > best_d:
                best, best_d = c, d
        if best is None or best_d < min_dist ** 2:
            break
        chosen.append(best)
    if symmetry == "mirror_x":
        chosen += [(w - 1 - x, y) for x, y in chosen]
    return chosen[:max(count, 2)]


def build_from_spec(spec: dict, pal: Palette, spec_path: Path | None = None) -> Arena:
    w, h = resolve_size(spec.get("size", "M"))
    seed = int(spec.get("seed", 1))
    cv = Canvas(pal, w, h, spec.get("fill", "air"), seed)
    for i, op in enumerate(spec.get("ops", [])):
        fn = getattr(cv, "op_" + op.get("op", ""), None)
        if fn is None:
            raise ValueError(f"op #{i}: unknown op {op.get('op')!r}. Known: rect, platform, ellipse, polygon, line, "
                             "pool, ascii, noise, scatter, clear")
        fn(op)
    spawns_spec = spec.get("spawns", [])
    if isinstance(spawns_spec, list):
        cv.spawns += [(int(s[0]), int(s[1])) for s in spawns_spec]
    cv.apply_symmetry(spec.get("symmetry"))
    border = spec.get("border", {})
    cv.apply_border(border.get("material", "nk_arena_wall"), border.get("thickness", 8))
    spawns = list(cv.spawns)
    if spawns_spec == "auto" or (isinstance(spawns_spec, dict) and spawns_spec.get("auto")):
        n = spawns_spec.get("count", 4) if isinstance(spawns_spec, dict) else 4
        spawns += auto_spawns(cv.img, pal, n, spec.get("symmetry"))
    players = spec.get("players", [2, 4])
    return Arena(
        id=spec["id"], name=spec.get("name", spec["id"]), image=cv.img, spawns=spawns,
        author=spec.get("author", "unknown"), description=spec.get("description", ""),
        tags=list(spec.get("tags", [])), players=(int(players[0]), int(players[1])),
        source="spec", source_file=str(spec_path.relative_to(PROJECT_ROOT)) if spec_path else "",
        extra={"notes": spec.get("notes", "")},
    )


def arena_from_png(path: Path, pal: Palette, arena_id: str, name: str, transparent_as_air: bool = True) -> tuple[Arena, list[str]]:
    """Import a hand-drawn PNG: spawn markers -> metadata, transparent -> air (optional)."""
    notes = []
    src = Image.open(path)
    src.load()
    if src.mode == "P":
        src = src.convert("RGBA")
    if src.mode not in ("RGB", "RGBA"):
        src = src.convert("RGBA")
    w, h = src.size
    out = Image.new("RGB", (w, h), AIR_RGB)
    spx, opx = src.load(), out.load()
    spawn_rgb = pal.markers["spawn"]
    spawns, semi, transparent = [], 0, 0
    for y in range(h):
        for x in range(w):
            p = spx[x, y]
            a = p[3] if len(p) == 4 else 255
            rgb = p[:3]
            if a == 0:
                transparent += 1
                if transparent_as_air:
                    continue          # stays air
                rgb = (0, 0, 0)
            elif a < 255:
                semi += 1
            if rgb == spawn_rgb:
                spawns.append((x, y))
                continue              # marker -> air
            opx[x, y] = rgb
    if transparent:
        notes.append(f"{transparent} fully transparent pixels {'converted to air' if transparent_as_air else 'left as keep-existing (black)'}")
    if semi:
        notes.append(f"ERROR: {semi} semi-transparent pixels (disable anti-aliasing / soft brushes)")
    arena = Arena(id=arena_id, name=name, image=out, spawns=spawns, source="hand",
                  source_file=str(path.resolve().relative_to(PROJECT_ROOT)) if path.resolve().is_relative_to(PROJECT_ROOT) else str(path))
    return arena, notes


# ----------------------------------------------------------------------------------------------- validation
def validate(arena: Arena, pal: Palette) -> Report:
    rep = Report()
    img = arena.image
    w, h = img.size
    rep.stats["size"] = f"{w}x{h}"
    rep.stats["screens"] = f"{w / SCREEN_W:.1f}x{h / SCREEN_H:.1f}"
    if w > MAX_W or h > MAX_H:
        rep.errors.append(f"arena is {w}x{h}; max is {MAX_W}x{MAX_H} (~2 screens). Split larger maps.")
    if w < 200 or h < 120:
        rep.warnings.append("arena is very small")

    colors = img.getcolors(maxcolors=w * h + 1) or []
    unknown = {}
    role_count: dict[str, int] = {}
    walls = wall_materials(pal)
    for count, rgb in colors:
        rgb = tuple(rgb[:3])
        if rgb in pal.ambiguous:
            rep.errors.append(f"colour #{rgb_to_hex(rgb)} is ambiguous ({pal.ambiguous[rgb]}) - {count} px")
            continue
        if rgb == (0, 0, 0):
            rep.errors.append(f"{count} px of #000000 ('keep existing terrain') - paint air (#000042) instead")
            continue
        if rgb == (255, 255, 255):
            rep.errors.append(f"{count} px of #FFFFFF ('biome fill') - not allowed in arenas")
            continue
        role = pal.role_of(rgb)
        if role == "unknown":
            unknown[rgb] = count
            continue
        role_count[role] = role_count.get(role, 0) + count
    if unknown:
        sample = ", ".join(f"#{rgb_to_hex(c)} x{n}" for c, n in sorted(unknown.items(), key=lambda kv: -kv[1])[:8])
        rep.errors.append(f"{len(unknown)} colours are not materials (anti-aliasing? wrong palette?): {sample}")
    total = w * h
    rep.stats["air"] = f"{100 * role_count.get('air', 0) / total:.0f}%"

    # border ring
    px = img.load()
    bad_ring = 0
    for t in range(MIN_BORDER):
        for x in range(w):
            for y in (t, h - 1 - t):
                if px[x, y] not in walls:
                    bad_ring += 1
        for y in range(h):
            for x in (t, w - 1 - t):
                if px[x, y] not in walls:
                    bad_ring += 1
    if bad_ring:
        rep.errors.append(f"the outer {MIN_BORDER}px ring must be unbreakable wall (nk_arena_wall*); {bad_ring} ring pixels are not")

    # spawns
    rep.stats["spawns"] = len(arena.spawns)
    if len(arena.spawns) < 2:
        rep.errors.append(f"needs at least 2 spawn points (found {len(arena.spawns)})")
    elif len(arena.spawns) < arena.players[1]:
        rep.warnings.append(f"only {len(arena.spawns)} spawns for up to {arena.players[1]} players (spawns will be shared)")
    for i, (x, y) in enumerate(arena.spawns):
        if not (0 <= x < w and 0 <= y < h):
            rep.errors.append(f"spawn #{i + 1} {x, y} is outside the image")
            continue
        if not spawn_ok(img, x, y):
            rep.errors.append(f"spawn #{i + 1} {x, y} needs a {SPAWN_CLEAR_W}x{SPAWN_CLEAR_H}px air box above the feet pixel")
        g = ground_below(img, pal, x, y)
        if g is None:
            rep.warnings.append(f"spawn #{i + 1} {x, y}: no ground within {SPAWN_GROUND_SEARCH}px below (player will fall)")
    for i in range(len(arena.spawns)):
        for j in range(i + 1, len(arena.spawns)):
            (x1, y1), (x2, y2) = arena.spawns[i], arena.spawns[j]
            if math.hypot(x1 - x2, y1 - y2) < 64:
                rep.warnings.append(f"spawns #{i + 1} and #{j + 1} are closer than 64px")

    fluid = role_count.get("liquid", 0) + role_count.get("powder", 0) + role_count.get("gas", 0)
    interior = max(1, (w - 2 * MIN_BORDER) * (h - 2 * MIN_BORDER))
    if fluid / interior > FLUID_WARN_FRACTION:
        rep.warnings.append(f"liquids/powders/gases cover {100 * fluid / interior:.0f}% of the interior "
                            "(heavy to simulate and to sync over the network)")
    if role_count.get("box2d"):
        rep.warnings.append(f"{role_count['box2d']} px of physics (box2d) materials: Entangled Worlds does not sync these")
    if role_count.get("air", 0) / total < 0.2:
        rep.warnings.append("less than 20% air - is this arena playable?")
    return rep


# ----------------------------------------------------------------------------------------------- output
def _lua_str(s: str) -> str:
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def write_arena(arena: Arena, pal: Palette) -> Path:
    out = ARENAS_DIR / arena.id
    out.mkdir(parents=True, exist_ok=True)
    clean = Image.new("RGB", arena.image.size)
    clean.putdata(list(arena.image.getdata()))     # fresh image: no gamma/ICC/text chunks carried over
    png = out / "materials.png"
    clean.save(png, "PNG", optimize=True)
    head = png.read_bytes()
    for chunk in (b"gAMA", b"iCCP", b"sRGB", b"cHRM"):
        if chunk in head:
            raise RuntimeError(f"{png} unexpectedly contains a {chunk.decode()} chunk")
    w, h = arena.size
    meta = {
        "id": arena.id, "name": arena.name, "author": arena.author, "description": arena.description,
        "width": w, "height": h, "spawns": [list(s) for s in arena.spawns], "tags": arena.tags,
        "players_min": arena.players[0], "players_max": arena.players[1],
        "source": arena.source, "source_file": arena.source_file, "built_at": time.strftime("%Y-%m-%d %H:%M"),
        **arena.extra,
    }
    (out / "arena.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    base = f"mods/{MOD_ID}/files/arenas/{arena.id}"
    spawns_lua = ", ".join(f"{{ x = {x}, y = {y} }}" for x, y in arena.spawns)
    tags_lua = ", ".join(_lua_str(t) for t in arena.tags)
    lua = [
        f"-- GENERATED by tools/arena ({arena.source}: {arena.source_file or 'n/a'}). Regenerate instead of editing.",
        "return {",
        f"\tid = {_lua_str(arena.id)},",
        f"\tname = {_lua_str(arena.name)},",
        f"\tauthor = {_lua_str(arena.author)},",
        f"\tdescription = {_lua_str(arena.description)},",
        f"\twidth = {w}, height = {h},",
        f"\tmaterials_file = {_lua_str(base + '/materials.png')},",
        "\tcolors_file = \"\",",
        "\tbackground_file = \"\",",
        "\t-- spawn = feet position (pixel above the floor), relative to the arena's top-left corner",
        f"\tspawns = {{ {spawns_lua} }},",
        f"\ttags = {{ {tags_lua} }},",
        f"\tplayers_min = {arena.players[0]}, players_max = {arena.players[1]},",
        "}",
    ]
    (out / "arena.lua").write_text("\n".join(lua) + "\n", encoding="utf-8")
    return out


def render_preview(arena: Arena, pal: Palette, path: Path | None = None) -> Path:
    img = arena.image
    w, h = img.size
    scale = 3 if w <= 440 else 2
    look = Image.new("RGB", (w, h))
    look.putdata([pal.look(p) for p in img.getdata()])
    big = look.resize((w * scale, h * scale), Image.NEAREST)
    d = ImageDraw.Draw(big)
    # screen-size guide (one screen ~427x242) in the top-left corner
    d.rectangle([0, 0, SCREEN_W * scale - 1, SCREEN_H * scale - 1], outline=(90, 90, 120))
    try:
        font = ImageFont.load_default(size=14)
    except TypeError:
        font = ImageFont.load_default()
    for i, (x, y) in enumerate(arena.spawns):
        cx, cy = x * scale + scale // 2, (y - 8) * scale
        d.rectangle([cx - 3 * scale, cy - 9 * scale, cx + 3 * scale, cy + 8 * scale], outline=(255, 0, 255), width=2)
        d.text((cx - 4, cy - 9 * scale - 18), str(i + 1), fill=(255, 120, 255), font=font)
    legend_h = 22
    canvas = Image.new("RGB", (big.width, big.height + legend_h), (12, 12, 16))
    canvas.paste(big, (0, 0))
    ImageDraw.Draw(canvas).text(
        (6, big.height + 4),
        f"{arena.name} ({arena.id})  {w}x{h}px  spawns:{len(arena.spawns)}  grey box = 1 screen  magenta = spawn hitbox",
        fill=(220, 220, 230), font=font)
    path = path or (ARENAS_SRC / "previews" / f"{arena.id}.png")
    path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(path)
    return path


def rebuild_index() -> Path:
    ids = sorted(p.name for p in ARENAS_DIR.iterdir() if (p / "arena.lua").is_file())
    body = "\n".join(f"\t{_lua_str(i)}," for i in ids)
    path = ARENAS_DIR / "index.lua"
    path.write_text("-- GENERATED by tools/arena (Lua mods cannot list folders). Arena ids, one per folder.\nreturn {\n"
                    + body + ("\n" if body else "") + "}\n", encoding="utf-8")
    return path


def load_built_arena(arena_dir: Path) -> Arena:
    meta = json.loads((arena_dir / "arena.json").read_text(encoding="utf-8"))
    img = Image.open(arena_dir / "materials.png").convert("RGB")
    return Arena(id=meta["id"], name=meta["name"], image=img, spawns=[tuple(s) for s in meta["spawns"]],
                 author=meta.get("author", ""), description=meta.get("description", ""), tags=meta.get("tags", []),
                 players=(meta.get("players_min", 2), meta.get("players_max", 4)), source=meta.get("source", ""),
                 source_file=meta.get("source_file", ""))
