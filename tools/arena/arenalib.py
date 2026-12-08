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

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE))
from noita_paths import ARENAS_DIR, ARENAS_SRC, MOD_ID, PALETTE_DIR, PROJECT_ROOT  # noqa: E402
import natural  # noqa: E402

# ~1 screen = 427x242 world px at Noita's default virtual resolution.
SCREEN_W, SCREEN_H = 427, 242
SIZE_CLASSES = {"S": (420, 240), "M": (640, 360), "L": (848, 480), "XL": (1272, 720)}
# hard cap (0.3.14, CR-046: Flooding Grounds is 1400x1000): what fits one fresh fight spot with its solid border -
# spots are 2560 x 1536 px apart (scripts/arena/arena_loader.lua M.SPOTS), the border adds 2 x 288 / 2 x 176 px.
# Noita keeps ~12 chunks of 512 px loaded around each player's camera, so the far end of a big arena can pause
# (liquids, fire) while nobody is near it - it resumes when someone comes close; arenas with flowing hazards keep the
# whole play area streamed in (scripts/arena/anchors.lua).
MAX_W, MAX_H = 1984, 1184
MIN_BORDER = 4                    # outermost ring that must be unbreakable wall
SPAWN_CLEAR_W, SPAWN_CLEAR_H = 9, 20   # air box above a spawn's feet (player is ~6x17 px)
SPAWN_GROUND_SEARCH = 32          # px below a spawn to look for ground before warning
FLUID_WARN_FRACTION = 0.08        # warn when liquids+powders+gases exceed this share of the interior

AIR_RGB = (0x00, 0x00, 0x42)
KEEP_RGB = (0x00, 0x00, 0x00)     # "keep whatever terrain is there" - only allowed in wild arenas

# Arenas are stamped in pieces of at most TILE_MAX px (vanilla splices its big scenes into 512 px pieces; one
# 848x480 LoadPixelScene logged "IMPL_AddUpdateAABB() - trying to add a huge area. Might cause crashes").
TILE_MAX = 512
LIGHT_SPACING = 170               # px between generated lamps
LIGHT_CLEARANCE = 10              # lamps float at least this far from terrain
SHARED_DIR_NAME = "_shared"       # files/arenas/_shared: assets shared by arenas

# Solid unbreakable border around every arena (0.2.3): thick enough that the camera never shows past it and that
# Long-Distance Cast / teleports can't reach the outside. Spec "pad": [x, y] or false.
PAD_DEFAULT = (288, 176)
PAD_MATERIAL = "nk_arena_wall_dark"

# Physics props Entangled Worlds keeps in sync between players (its constants.phys_sync_allowed). Props outside
# this list would exist separately on every screen.
SYNCED_PROPS = {
    "data/entities/props/physics_box_explosive.xml", "data/entities/props/physics_box_harmless.xml",
    "data/entities/props/physics_propane_tank.xml", "data/entities/props/physics_pressure_tank.xml",
    "data/entities/props/physics_barrel_oil.xml", "data/entities/props/physics_barrel_water.xml",
    "data/entities/props/physics_barrel_radioactive.xml", "data/entities/props/physics_seamine.xml",
    "data/entities/props/physics_crate.xml", "data/entities/props/physics/minecart.xml",
    "data/entities/props/physics_minecart.xml", "data/entities/props/physics_cart.xml",
    "data/entities/props/physics_torch_stand.xml", "data/entities/props/physics_fungus_acid.xml",
    "data/entities/props/physics_fungus_acid_small.xml", "data/entities/props/physics_fungus_acid_big.xml",
    "data/entities/props/physics_fungus.xml", "data/entities/props/physics_fungus_small.xml",
    "data/entities/props/physics_fungus_big.xml", "data/entities/props/vault_apparatus_01.xml",
    "data/entities/props/vault_apparatus_02.xml",
}

# Cosmetic vanilla entities the "vines" op may hang from ceilings (loaded by path at runtime; verlet physics only,
# no gameplay effect, not synced - every client spawns the same list itself).
VINE_ENTITIES = [
    ("data/entities/verlet_chains/vines/verlet_vine_short.xml", 24),
    ("data/entities/verlet_chains/vines/verlet_vine.xml", 40),
    ("data/entities/verlet_chains/vines/verlet_vine_long.xml", 64),
]

# naturalize presets (any key can be overridden in the op). Material names, thickness in px, chances 0..1.
NATURALIZE_PRESETS = {
    "grotto": {"base": ["rock_static", "rock_hard", "rock_static_wet"], "top": [["grass", 1, 2], ["soil", 2, 4]],
               "ceiling_moss": 0.22, "wall_moss": 0.10, "moss_material": "moss", "roots": 0.03, "root_len": [4, 16],
               "ceiling_plants": 0.05,
               "patches": [["rock_static_wet", 50, 0.22, 0], ["rock_hard", 30, 0.12, 4], ["coal_static", 12, 0.04, 3]]},
    "jungle": {"base": ["rock_static", "rock_static_wet"], "top": [["grass", 2, 3], ["soil_lush", 3, 6]],
               "ceiling_moss": 0.40, "wall_moss": 0.28, "moss_material": "moss", "roots": 0.07, "root_len": [6, 22],
               "ceiling_plants": 0.12, "patches": [["rock_static_wet", 40, 0.35, 0]]},
    "frost": {"base": ["snowrock_static", "rock_static", "ice_static"], "top": [["snow_static", 2, 4]],
              "ceiling_moss": 0.0, "wall_moss": 0.0, "roots": 0.0, "ceiling_plants": 0.0,
              "patches": [["ice_static", 30, 0.12, 3], ["rock_static", 55, 0.22, 2]]},
    "ruins": {"base": ["templebrick_static", "templerock_static", "templebrick_static_broken"], "top": [["grass", 1, 2]],
              "ceiling_moss": 0.18, "wall_moss": 0.14, "moss_material": "templebrick_moss_static", "roots": 0.04,
              "root_len": [5, 18], "ceiling_plants": 0.06,
              "patches": [["templebrick_static_broken", 25, 0.22, 0], ["templebrick_moss_static", 35, 0.16, 0]]},
    "mine": {"base": ["rock_static", "rock_hard", "rock_static_wet"], "top": [["soil", 2, 4]],
             "ceiling_moss": 0.05, "wall_moss": 0.0, "moss_material": "moss", "roots": 0.02, "root_len": [4, 12],
             "ceiling_plants": 0.0,
             "patches": [["coal_static", 12, 0.08, 2], ["rock_static_wet", 45, 0.2, 0], ["rock_hard", 35, 0.1, 3]]},
    "fungal": {"base": ["rock_static", "bluefungi_static", "rock_static_wet"], "top": [["fungi", 1, 2]],
               "ceiling_moss": 0.25, "wall_moss": 0.10, "moss_material": "fungi", "roots": 0.03, "root_len": [4, 14],
               "ceiling_plants": 0.08, "patches": [["bluefungi_static", 40, 0.30, 0], ["rock_static_wet", 50, 0.2, 0]]},
    "sky": {"base": ["rock_static", "rock_static_wet", "rock_hard"], "top": [["grass", 2, 3], ["soil", 3, 6]],
            "ceiling_moss": 0.10, "wall_moss": 0.06, "moss_material": "moss", "roots": 0.06, "root_len": [6, 24],
            "ceiling_plants": 0.04, "patches": [["rock_static_wet", 40, 0.2, 0]]},
}
POWDER_TOPS = {"grass", "soil", "soil_lush", "fungi", "moss", "plant_material", "sand", "snow"}

# Hazard orbs (op "orb"): a ring of this brittle glass full of a liquid. In game the mod shatters the whole shell at the
# first hole (scripts/arena/orbs.lua probes the ring with the same radii as orb_cells()).
ORB_GLASS = "nk_orb_glass"
ORB_MIN_EXPOSED = 0.25          # warn when less of the glass than this faces open air (hard to hit)


def orb_cells(cx: int, cy: int, r: int, t: int) -> tuple[list[tuple[int, int]], list[tuple[int, int]]]:
    """(liquid, glass) pixels of an orb centred on pixel (cx, cy): liquid out to r + 0.5 px from the centre, glass from
    there out to r + t + 0.5 px."""
    big = r + t
    rl2, rg2 = (r + 0.5) ** 2, (big + 0.5) ** 2
    liquid, glass = [], []
    for y in range(cy - big - 1, cy + big + 2):
        for x in range(cx - big - 1, cx + big + 2):
            d2 = (x - cx) ** 2 + (y - cy) ** 2
            if d2 <= rl2:
                liquid.append((x, y))
            elif d2 <= rg2:
                glass.append((x, y))
    return liquid, glass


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
    extra: dict = field(default_factory=dict)   # kind, edge_textures, background_style, decor, spectator, sites, notes
    background: Image.Image | None = None      # RGBA back wall (written as background.png)

    @property
    def kind(self) -> str:
        return self.extra.get("kind", "designed")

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
        self.img = Image.new("RGB", (w, h), KEEP_RGB if fill == "keep" else pal.rgb(fill or "air"))
        self.draw = ImageDraw.Draw(self.img)        # ImageDraw primitives are not anti-aliased
        self.rng = random.Random(seed)
        self.seed = seed
        self.spawns: list[tuple[int, int]] = []
        self.decor: list[dict] = []                 # runtime entities {file, x, y}
        self.spectator: tuple[int, int] | None = None
        self.prop_requests: list[dict] = []         # resolved after spawns are known (place_props)
        self.orbs: list[dict] = []                  # hazard orbs {x, y, r, t, liquid} (op "orb")
        self.turrets: list[dict] = []               # arena turrets {x, y, file} (op "turret")
        self.fountains: list[dict] = []             # heal fountains {x, y, rate?, spread?, speed?} (op "fountain")
        self.saws: list[dict] = []                  # saw spawners {x, y, every?, first?, speed?, max?} (op "saw")
        self.streams: list[dict] = []               # liquid inflows {x, y, vx, vy, material, start, seconds, fill?} (op "stream")
        self.seamines: list[dict] = []              # hanging sea mines {x, y, file} (op "seamine")
        self.cells_area: Image.Image | None = None  # 'L': what the "cells"/"wang" ops covered (background.region "cells")
        self.wang_markers: list[dict] = []          # spawn markers in "wang" terrain {x, y, function} (world px)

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

    # natural ops (tools/arena/natural.py) ---------------------------------------------------
    def _op_seed(self, op) -> int:
        return int(op.get("seed", self.rng.randrange(1 << 30)))

    def _air_L(self) -> Image.Image:
        return self._air_mask().convert("L")

    def _role_colours(self, roles: tuple) -> set:
        cols = set()
        for count_rgb in self.img.getcolors(maxcolors=self.w * self.h + 1) or []:
            rgb = tuple(count_rgb[1][:3])
            if self.pal.role_of(rgb) in roles:
                cols.add(rgb)
        return cols

    def _carve(self, mask: Image.Image, op) -> None:
        mat = op.get("material", "air")
        natural.paint_mask(self.img, mask, self.pal.rgb(mat))

    def op_terrain(self, op):
        """Organic rock (caves / islands) from warped fractal noise. Paints only over air by default."""
        region = op.get("region", [0, 0, self.w, self.h])
        m = natural.terrain_mask(
            self.w, self.h, region, density=float(op.get("density", 0.45)), scale=float(op.get("scale", 60)),
            seed=self._op_seed(op), octaves=int(op.get("octaves", 4)), warp=op.get("warp"),
            edge_solid=float(op.get("edge_solid", 0.0)), edge_width=float(op.get("edge_width", 40)),
            floor=float(op.get("floor", 0.0)), ceiling=float(op.get("ceiling", 0.0)),
            open_areas=op.get("open", []), solid_areas=op.get("solid", []), smooth=int(op.get("smooth", 5)))
        natural.paint_mask(self.img, m, self.pal.rgb(op.get("material", "rock_static")),
                           self._air_L() if op.get("only_air", True) else None)

    def op_tunnel(self, op):
        """Wobbly organic tunnel through a polyline of points (carves air, or fills with 'material')."""
        m = natural.tunnel_mask(self.w, self.h, op["points"], float(op.get("radius", 14)), self._op_seed(op),
                                float(op.get("wobble", 0.3)), float(op.get("drift", 6)))
        self._carve(m, op)

    def op_cells(self, op):
        """A coarse cell map made organic, the way the game's wang-tile biomes (the Mines) read (CR-047): `rows` of
        '#' (rock), '.' (air) and ' ' (outside the map: left alone), each character `cell` px (10) square, the first
        row's first cell at (x, y). The blocks are blurred and noise-roughened (natural.cells_mask; tune blur, lump,
        lump_scale, grain). Inside the map every pixel is set to rock or air; just outside it the rounded edges may
        only add rock over air. The area it covers is remembered for a back wall behind it only
        (background.region = "cells")."""
        cell = int(op.get("cell", 10))
        x0, y0 = int(op.get("x", 0)), int(op.get("y", 0))
        rock, area = natural.cells_mask(op["rows"], cell, self.w, self.h, x0, y0, self._op_seed(op),
                                        blur=float(op.get("blur", 4.0)), lump=float(op.get("lump", 80)),
                                        lump_scale=float(op.get("lump_scale", 14)), grain=float(op.get("grain", 26)))
        inside_rock = ImageChops.multiply(rock, area)
        inside_air = ImageChops.multiply(ImageChops.invert(rock), area)
        outside_rock = ImageChops.multiply(ImageChops.multiply(rock, ImageChops.invert(area)), self._air_L())
        self.img.paste(AIR_RGB, (0, 0), inside_air)
        mat = self.pal.rgb(op.get("material", "rock_static"))
        self.img.paste(mat, (0, 0), inside_rock)
        self.img.paste(mat, (0, 0), outside_rock)
        self.cells_area = area if self.cells_area is None else ImageChops.lighter(self.cells_area, area)
        self.draw = ImageDraw.Draw(self.img)
        return {"rock_px": inside_rock.histogram()[255] + outside_rock.histogram()[255],
                "air_px": inside_air.histogram()[255]}

    def op_wang(self, op):
        """Terrain generated the way the game generates its biomes (CR-048, D96; tools/arena/wang.py): the game's own
        wang-tile template for `biome` (default "coalmine" = the Mines) laid out with Noita's herringbone algorithm
        from `seed` into a `map` of template px, and the window at `offset` (template px) of `size` cells put at
        (x, y) - one template px = one cell = 10 world px, the game's scale. The biome's white / grey become `fill`
        (default: the biome's own ground, e.g. the Mines' earth), materials stay themselves (`replace`:
        {"name": "other"}; coal always becomes coal_static so it doesn't pour out), spawn markers and paths become air.
        `mask` (polygon, px) cuts it, `skin` cells of fill line the cut, `open` / `solid` (px rects) are forced;
        `connect` (default true): every place a player fits (2 x 2 open cells) must join the outside - areas under
        `min_pocket` such places (6) are filled, bigger ones get the cheapest 2 x 2-cell passage to the rest (never
        through the skin or a forced solid); liquid pools that can't hold (open beside or under them) become air,
        or they'd pour out when the arena loads. `mirror_x`: the window ends at the
        centre line and its mirror image fills the right half. Rendered like "cells" (blur, lump, lump_scale,
        grain); built pieces (wood, steel) stay blocks, liquids fill their pockets. Samples side by side:
        tools/arena/wang_samples.py."""
        import wang
        biome = wang.load_biome(op.get("biome", "coalmine"))
        template = op.get("template", biome.template)
        ts = _WANG_TILESETS.get(template) or _WANG_TILESETS.setdefault(template, wang.load_tileset(template))
        seed = int(op.get("seed", 1))
        cell = wang.WORLD_PX
        x0, y0 = int(op.get("x", 0)), int(op.get("y", 0))
        cw, ch = [int(v) for v in op["size"]]
        mw, mh = [int(v) for v in op.get("map", [cw + 40, ch + 40])]
        ox, oy = [int(v) for v in op.get("offset", [(mw - cw) // 2, (mh - ch) // 2])]
        if ox < 0 or oy < 0 or ox + cw > mw or oy + ch > mh:
            raise ValueError(f"wang: window {cw}x{ch} at {ox},{oy} is outside the {mw}x{mh} map")
        mirror = bool(op.get("mirror_x"))
        if mirror and x0 + cw * cell != self.w // 2:
            raise ValueError(f"wang: mirror_x needs the window to end at the centre line (x + size*10 = {self.w // 2})")
        tmap = wang.resolve_random_colors(wang.generate(ts, mw, mh, seed), biome, seed)
        replace = {"coal": "coal_static", **op.get("replace", {})}
        cm = wang.cell_map(tmap, biome, self.pal, (ox, oy, cw, ch), replace)
        if op.get("fill"):
            cm.legend[wang.FILL] = op["fill"]

        def centre(cx, cy):
            return x0 + cx * cell + cell / 2, y0 + cy * cell + cell / 2

        mask = op.get("mask")
        poly_pts = [tuple(map(float, p)) for p in mask] if mask else None

        def inside(cx, cy):
            if poly_pts is None:
                return True
            px_, py_ = centre(cx, cy)
            hit = False
            for (ax, ay), (bx, by) in zip(poly_pts, poly_pts[1:] + poly_pts[:1]):
                if (ay > py_) != (by > py_) and px_ < ax + (py_ - ay) * (bx - ax) / (by - ay):
                    hit = not hit
            return hit

        def cells_in(rects):
            out = []
            for rx, ry, rw, rh in rects:
                for cy in range(ch):
                    for cx in range(cw):
                        px_, py_ = centre(cx, cy)
                        if rx <= px_ < rx + rw and ry <= py_ < ry + rh:
                            out.append((cx, cy))
            return out

        locked = wang.shape(cm, inside, int(op.get("skin", 1)), mirror, cells_in(op.get("open", [])),
                            cells_in(op.get("solid", [])))
        drained = wang.drain(cm, self.pal)              # pools the cut or the doorways opened would pour out at load
        con = wang.connect(cm, self.pal, int(op.get("min_pocket", 6)), locked) if op.get("connect", True) else {}
        drained += wang.drain(cm, self.pal)             # ...or a passage it carved
        con["liquid_drained"] = drained
        rows = [list(r) for r in cm.rows]
        markers = list(cm.markers)
        if mirror:
            rows = [r + r[::-1] for r in rows]
            markers += [(2 * cw - 1 - mx, my, fn) for mx, my, fn in cm.markers]
        area = self._paint_cell_map(rows, cm.legend, cell, x0, y0, seed + 1, float(op.get("blur", 4.2)),
                                    float(op.get("lump", 90)), float(op.get("lump_scale", 15)),
                                    float(op.get("grain", 28)))
        self.cells_area = area if self.cells_area is None else ImageChops.lighter(self.cells_area, area)
        self.wang_markers += [{"x": int(x0 + (mx + 0.5) * cell), "y": int(y0 + (my + 0.5) * cell), "function": fn}
                              for mx, my, fn in markers if rows[my][mx] != wang.OUT]
        st = wang.stats_of(cm, self.pal)
        kinds = {}
        for _mx, _my, fn in cm.markers:
            kinds[fn] = kinds.get(fn, 0) + 1
        return {"biome": biome.name, "seed": seed, "offset": [ox, oy], "air_pct": st["air_pct"],
                "liquid_cells": st["liquid_cells"], **con, "markers": kinds,
                "materials": {k: v for k, v in sorted(st["materials"].items(), key=lambda kv: -kv[1])},
                "unknown_colours": len(cm.unknown)}

    def _paint_cell_map(self, rows, legend: dict, cell: int, x0: int, y0: int, seed: int, blur: float, lump: float,
                        lump_scale: float, grain: float) -> Image.Image:
        """Paint a multi-material cell map (wang op): rows of codes - ' ' outside (left alone; rounded rock may only
        grow over air there), '.' air, '#' / letters = legend materials. Natural materials make the organic shape
        (natural.organic_mask) and colour it cell by cell; built ones are painted as exact blocks on top; liquids fill
        the open part of their cells. Returns the covered area ('L', canvas size)."""
        import wang
        gw, gh = len(rows[0]), len(rows)
        cls = {code: wang.material_class(name, self.pal) for code, name in legend.items()}
        cls[wang.FILL] = "natural"
        naturals = [legend[wang.FILL]] + sorted({legend[c] for c in legend if cls[c] == "natural"} - {legend[wang.FILL]})
        crisps = sorted({legend[c] for c in legend if cls[c] == "crisp"})
        liquids = sorted({legend[c] for c in legend if cls[c] == "liquid"})
        coarse, area = Image.new("L", (gw, gh), 0), Image.new("L", (gw, gh), 0)
        nat_i, cr_i, li_i = Image.new("L", (gw, gh), 0), Image.new("L", (gw, gh), 0), Image.new("L", (gw, gh), 0)
        cp, ap, np_, crp, lp = coarse.load(), area.load(), nat_i.load(), cr_i.load(), li_i.load()
        for cy, row in enumerate(rows):
            for cx, code in enumerate(row):
                if code == wang.OUT:
                    continue
                ap[cx, cy] = 255
                if code == wang.AIR:
                    continue
                k = cls[code]
                if k == "natural":
                    cp[cx, cy] = 255
                    np_[cx, cy] = naturals.index(legend[code])
                elif k == "crisp":
                    cp[cx, cy] = 128
                    crp[cx, cy] = 1 + crisps.index(legend[code])
                else:
                    lp[cx, cy] = 1 + liquids.index(legend[code])
        # rock bulging into a neighbouring open / built cell takes the neighbour rock's material
        orig = nat_i.copy().load()
        for cy in range(gh):
            for cx in range(gw):
                if cp[cx, cy] == 255:
                    continue
                for dx, dy in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (-1, -1), (1, -1), (-1, 1)):
                    nx, ny = cx + dx, cy + dy
                    if 0 <= nx < gw and 0 <= ny < gh and cp[nx, ny] == 255:
                        np_[cx, cy] = orig[nx, ny]
                        break
        bw, bh = gw * cell, gh * cell
        rock = natural.organic_mask(coarse, cell, seed, blur=blur, lump=lump, lump_scale=lump_scale, grain=grain)

        def up(img):
            return img.resize((bw, bh), Image.NEAREST)

        def eq(img, k):
            return img.point(lambda v, k=k: 255 if v == k else 0)

        A, R = up(area), rock
        not_r = ImageChops.invert(R)
        nat_up, cr_up, li_up = up(nat_i), up(cr_i), up(li_i)
        canvas_air = self._air_L().crop((x0, y0, x0 + bw, y0 + bh))
        piece = self.img.crop((x0, y0, x0 + bw, y0 + bh))
        piece.paste(AIR_RGB, (0, 0), ImageChops.multiply(not_r, A))
        for k, name in enumerate(naturals):
            sel = eq(nat_up, k)
            piece.paste(self.pal.rgb(name), (0, 0), ImageChops.multiply(ImageChops.multiply(R, A), sel))
            if k == 0:                                     # just outside: rounded edges add rock over air only
                piece.paste(self.pal.rgb(name), (0, 0),
                            ImageChops.multiply(ImageChops.multiply(R, ImageChops.invert(A)), canvas_air))
        for k, name in enumerate(liquids, 1):
            piece.paste(self.pal.rgb(name), (0, 0), ImageChops.multiply(ImageChops.multiply(eq(li_up, k), not_r), A))
        for k, name in enumerate(crisps, 1):
            piece.paste(self.pal.rgb(name), (0, 0), ImageChops.multiply(eq(cr_up, k), A))
        self.img.paste(piece, (x0, y0))
        self.draw = ImageDraw.Draw(self.img)
        full = Image.new("L", (self.w, self.h), 0)
        full.paste(A, (x0, y0))
        return full

    def op_cavern(self, op):
        """Blob-shaped chamber with a noisy outline (carves air)."""
        m = natural.cavern_mask(self.w, self.h, float(op["cx"]), float(op["cy"]), float(op["rx"]),
                                float(op.get("ry", op["rx"])), self._op_seed(op), float(op.get("roughness", 0.22)),
                                bool(op.get("flat_floor", True)))
        self._carve(m, op)

    def op_ledge(self, op):
        """Natural ledge / floating slab: bumpy top at y, tapered ends, ragged underside, a few drips."""
        m = natural.ledge_mask(self.w, self.h, float(op["x"]), float(op["y"]), float(op["w"]),
                               float(op.get("thickness", 8)), self._op_seed(op), float(op.get("bump", 1.2)),
                               float(op.get("taper", 0.6)), int(op.get("drips", 3)))
        natural.paint_mask(self.img, m, self.pal.rgb(op.get("material", "rock_static")),
                           self._air_L() if op.get("only_air", True) else None)

    def op_spikes(self, op):
        """Stalactites from ceilings (down) and stalagmites from floors (up)."""
        solid = natural.color_mask(self.img, self._role_colours(("solid",)))   # not from the arena border
        m = natural.spike_masks(solid, self._op_seed(op), down_prob=float(op.get("down", 0.03)),
                                up_prob=float(op.get("up", 0.0)), down_len=tuple(op.get("down_len", [6, 22])),
                                up_len=tuple(op.get("up_len", [4, 10])), min_gap=int(op.get("min_gap", 7)),
                                region=op.get("region"), clearance=int(op.get("clearance", 6)))
        natural.paint_mask(self.img, m, self.pal.rgb(op.get("material", "rock_static")), self._air_L())

    def op_naturalize(self, op):
        """Surface dressing (grass/soil tops, moss, roots, ceiling plants, tone patches, ore veins). See presets."""
        cfg = dict(NATURALIZE_PRESETS.get(op.get("preset", "grotto"), {}))
        if op.get("preset") and op["preset"] not in NATURALIZE_PRESETS:
            raise ValueError(f"naturalize: unknown preset {op['preset']!r} (known: {sorted(NATURALIZE_PRESETS)})")
        cfg.update({k: v for k, v in op.items() if k not in ("op", "preset")})
        rgb = self.pal.rgb
        base = {rgb(n) for n in cfg.get("base", ["rock_static"])}
        solid = self._role_colours(("solid", "wall", "powder"))
        top = [(rgb(n), int(a), int(b)) for n, a, b in cfg.get("top", [])]
        supported = {rgb(n) for n, _, _ in cfg.get("top", []) if n in POWDER_TOPS}
        moss = rgb(cfg["moss_material"]) if cfg.get("moss_material") else None
        stats = natural.naturalize(
            self.img, base=base, solid=solid | {t[0] for t in top}, seed=self._op_seed(op), top=top,
            top_supported=supported, ceiling_moss=float(cfg.get("ceiling_moss", 0)), ceiling_moss_mat=moss,
            wall_moss=float(cfg.get("wall_moss", 0)), wall_moss_mat=moss, roots=float(cfg.get("roots", 0)),
            root_mat=rgb(cfg.get("root_material", "root")), root_len=tuple(cfg.get("root_len", [4, 18])),
            ceiling_plants=float(cfg.get("ceiling_plants", 0)), plant_mat=rgb(cfg.get("plant_material", "ceiling_plant_material")),
            patches=[(rgb(n), float(s), float(d), int(md)) for n, s, d, md in cfg.get("patches", [])],
            region=op.get("region"))
        self.draw = ImageDraw.Draw(self.img)
        return stats

    def op_crumble(self, op):
        """Break up structures: carve noise-shaped holes into the given materials (ruins, broken bridges).
        'top_bias' (0..1) makes the upper part of the region crumble more than the base."""
        x0, y0, rw, rh = [int(v) for v in op.get("region", [0, 0, self.w, self.h])]
        mats = {self.pal.rgb(n) for n in op.get("materials", ["templebrick_static"])}
        nz = natural.noise_image(rw, rh, float(op.get("scale", 16)), self._op_seed(op), octaves=3).tobytes()
        density = float(op.get("density", 0.25))
        top_bias = float(op.get("top_bias", 0.5))
        px = self.img.load()
        inside = [i for i in range(rw * rh) if 0 <= x0 + i % rw < self.w and 0 <= y0 + i // rw < self.h
                  and tuple(px[x0 + i % rw, y0 + i // rw]) in mats]
        if not inside:
            return
        biased = bytearray(rw * rh)
        for i in inside:
            fy = (i // rw) / max(1, rh - 1)
            biased[i] = max(0, min(255, int(nz[i] + top_bias * (0.5 - fy) * 120)))
        t = natural._percentile_threshold(biased, inside, density)
        carve = AIR_RGB if op.get("material", "air") == "air" else self.pal.rgb(op["material"])
        for i in inside:
            if biased[i] > t:
                px[x0 + i % rw, y0 + i // rw] = carve

    def op_vines(self, op):
        """Hang cosmetic vanilla vine entities (verlet physics) from ceilings with enough clear air below."""
        rng = random.Random(self._op_seed(op))
        px = self.img.load()
        x0, y0, rw, rh = op.get("region", [0, 0, self.w, self.h])
        solid = self._role_colours(("solid",))
        anchors = []
        for y in range(max(1, y0), min(self.h - 1, y0 + rh)):
            for x in range(max(1, x0), min(self.w - 1, x0 + rw), 2):
                if tuple(px[x, y]) in solid and px[x, y + 1] == AIR_RGB:
                    clear = 0
                    while y + 1 + clear < self.h and px[x, y + 1 + clear] == AIR_RGB and clear < 90:
                        clear += 1
                    if clear >= 30:
                        anchors.append((x, y + 1, clear))
        rng.shuffle(anchors)
        min_d = int(op.get("min_distance", 36))
        placed = []
        for x, y, clear in anchors:
            if len(placed) >= int(op.get("count", 8)):
                break
            if any((x - p[0]) ** 2 + (y - p[1]) ** 2 < min_d ** 2 for p in placed):
                continue
            fits = [f for f, need in VINE_ENTITIES if clear >= need + 8]
            if not fits:
                continue
            placed.append((x, y))
            self.decor.append({"file": rng.choice(fits), "x": x, "y": y})

    def op_pod(self, op):
        """Spawn pod for wild arenas: an air pocket with a small hard floor; registers the spawn (feet) point."""
        x, y = int(op["x"]), int(op["y"])
        rx, ry = float(op.get("rx", 16)), float(op.get("ry", 18))
        self.draw.ellipse([x - rx, y - 2 * ry + 4, x + rx, y + 4], fill=AIR_RGB)
        fw = int(op.get("floor_w", 14))
        self.draw.rectangle([x - fw, y + 1, x + fw, y + 4], fill=self.pal.rgb(op.get("floor", "rock_hard")))
        self.spawns.append((x, y))

    def op_gallery(self, op):
        """Spectator box: an air room walled with unbreakable wall (players can't reach it). Feet point = spectator."""
        x, y = int(op.get("x", self.w // 2)), int(op.get("y", 12))
        bw, bh, t = int(op.get("w", 34)), int(op.get("h", 24)), int(op.get("wall", 4))
        wall = self.pal.rgb(op.get("wall_material", "nk_arena_wall"))
        self.draw.rectangle([x - bw // 2 - t, y - bh - t + 1, x + bw // 2 + t, y + t], fill=wall)
        self.draw.rectangle([x - bw // 2, y - bh + 1, x + bw // 2, y], fill=AIR_RGB)
        self.spectator = (x, y)

    # biome ops (hazards, structures) -----------------------------------------------------------
    def op_flood(self, op):
        """Natural pool: fill the air connected to (x, y) at or below `level` with a liquid - it takes the shape of the
        cave bottom. `freeze` (px) turns the top of the pool into an ice crust (liquid stays underneath)."""
        x, y = int(op["x"]), int(op["y"])
        level = int(op.get("level", y))
        cap = int(op.get("max_pixels", 6000))
        color = self.pal.rgb(op["material"])
        px = self.img.load()
        if not (0 <= x < self.w and 0 <= y < self.h) or px[x, y] != AIR_RGB:
            raise ValueError(f"flood: seed point {x, y} is not air")
        seen = {(x, y)}
        stack = [(x, y)]
        filled = []
        while stack and len(filled) < cap:
            cx, cy = stack.pop()
            filled.append((cx, cy))
            for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                if 0 <= nx < self.w and level <= ny < self.h and (nx, ny) not in seen and px[nx, ny] == AIR_RGB:
                    seen.add((nx, ny))
                    stack.append((nx, ny))
        if len(filled) >= cap:
            raise ValueError(f"flood at {x, y}: more than {cap} px - the cave is not closed below level {level}")
        for fx, fy in filled:
            px[fx, fy] = color
        freeze = int(op.get("freeze", 0))
        if freeze:
            ice = self.pal.rgb(op.get("ice", "ice_static"))
            filled_set = set(filled)
            for fx, fy in filled:
                if (fx, fy - 1) not in filled_set:            # surface pixel of the pool
                    for k in range(freeze):
                        if (fx, fy + k) in filled_set:
                            px[fx, fy + k] = ice
        return {"pixels": len(filled)}

    def op_beams(self, op):
        """Mine supports: pairs of wooden posts with a lintel wherever a tunnel is min_h..max_h tall."""
        x0, y0, rw, rh = [int(v) for v in op.get("region", [0, 0, self.w, self.h])]
        spacing, span = int(op.get("spacing", 70)), int(op.get("span", 26))
        min_h, max_h = int(op.get("min_h", 22)), int(op.get("max_h", 60))
        post = self.pal.rgb(op.get("post", "wood_static_vertical"))
        lintel = self.pal.rgb(op.get("lintel", "wood_static"))
        px = self.img.load()

        def runs(x):
            out, y, ytop = [], max(1, y0), None
            while y < min(self.h - 1, y0 + rh):
                air = px[x, y] == AIR_RGB
                if air and ytop is None and px[x, y - 1] != AIR_RGB:
                    ytop = y
                if not air and ytop is not None:
                    out.append((ytop, y - 1))
                    ytop = None
                y += 1
            return out

        placed = 0
        x = x0 + 6
        while x + span + 3 < min(self.w - 1, x0 + rw):
            done = False
            for top, bot in runs(x):
                if not (min_h <= bot - top + 1 <= max_h):
                    continue
                for top2, bot2 in runs(x + span):
                    if abs(top2 - top) <= 6 and abs(bot2 - bot) <= 4 and min_h <= bot2 - top2 + 1 <= max_h:
                        ceil_y = max(top, top2)
                        for px_x, (t, b) in ((x, (top, bot)), (x + span, (top2, bot2))):
                            self.draw.rectangle([px_x, t, px_x + 2, b], fill=post)
                        self.draw.rectangle([x - 2, ceil_y, x + span + 4, ceil_y + 2], fill=lintel)
                        placed += 1
                        done = True
                        break
                if done:
                    break
            x += spacing if done else 12
        return {"beams": placed}

    def op_room(self, op):
        """Built room: walls of `material` (thickness `wall`), air inside, optional door openings
        doors: [{"side": "left|right|top|bottom", "at": offset_px, "size": 24}, ...]."""
        x, y, w, h = int(op["x"]), int(op["y"]), int(op["w"]), int(op["h"])
        t = int(op.get("wall", 4))
        self.draw.rectangle([x, y, x + w - 1, y + h - 1], fill=self.pal.rgb(op.get("material", "steel_static")))
        self.draw.rectangle([x + t, y + t, x + w - 1 - t, y + h - 1 - t], fill=AIR_RGB)
        for door in op.get("doors", []):
            side, at, size = door["side"], int(door.get("at", 0)), int(door.get("size", 24))
            if side == "left":
                self.draw.rectangle([x, y + at, x + t - 1, y + at + size - 1], fill=AIR_RGB)
            elif side == "right":
                self.draw.rectangle([x + w - t, y + at, x + w - 1, y + at + size - 1], fill=AIR_RGB)
            elif side == "top":
                self.draw.rectangle([x + at, y, x + at + size - 1, y + t - 1], fill=AIR_RGB)
            elif side == "bottom":
                self.draw.rectangle([x + at, y + h - t, x + at + size - 1, y + h - 1], fill=AIR_RGB)

    def op_bushes(self, op):
        """Clumps of plant material sitting on top surfaces (jungle undergrowth); burns."""
        rng = random.Random(self._op_seed(op))
        x0, y0, rw, rh = [int(v) for v in op.get("region", [0, 0, self.w, self.h])]
        mat = self.pal.rgb(op.get("material", "plant_material"))
        solid = self._role_colours(("solid",))
        px = self.img.load()
        prob, gap = float(op.get("chance", 0.05)), int(op.get("gap", 14))
        rmin, rmax = op.get("radius", [3, 8])
        m, d = self._shape_mask()
        last = -99
        for x in range(max(1, x0), min(self.w - 1, x0 + rw)):
            for y in range(max(2, y0), min(self.h - 1, y0 + rh)):
                if tuple(px[x, y]) in solid and px[x, y - 1] == AIR_RGB and px[x, y - 2] == AIR_RGB:
                    if x - last >= gap and rng.random() < prob:
                        r = rng.uniform(rmin, rmax)
                        d.ellipse([x - r, y - r * rng.uniform(0.6, 1.1), x + r, y + 1], fill=1)
                        last = x
                    break
        self._only_air_mask_paste(m, mat, True)

    def op_orb(self, op):
        """Hazard orb: a ring of brittle glass (nk_orb_glass, `shell` px thick, default 2) full of a liquid (acid, lava,
        ...), centre (x, y), liquid radius r. Paints over whatever is there, so run it AFTER the dressing ops; sink it
        into a wall or a ceiling for a nest, or set it on a spire. `hang`: {"material": "root", "width": 2, "max": 160}
        draws a stem from the top of the glass straight up to the first non-air pixel (fruit hanging from the canopy, a
        lantern on a chain). In game the first hole through the glass shatters the whole orb (scripts/arena/orbs.lua)."""
        cx, cy = int(op["x"]), int(op["y"])
        r, t = int(op.get("r", 8)), int(op.get("shell", 2))
        if r < 3 or t < 2:
            raise ValueError(f"orb at {cx, cy}: needs r >= 3 and shell >= 2 (a 1 px ring leaks through its corners)")
        big = r + t
        if cx - big - 1 < 0 or cy - big - 1 < 0 or cx + big + 1 >= self.w or cy + big + 1 >= self.h:
            raise ValueError(f"orb at {cx, cy}: does not fit inside the arena")
        liquid = op.get("liquid", "acid")
        liq, glass = self.pal.rgb(liquid), self.pal.rgb(op.get("material", ORB_GLASS))
        px = self.img.load()
        stem = 0
        if op.get("hang"):
            hang = op["hang"] if isinstance(op["hang"], dict) else {}
            limit, hw = int(hang.get("max", 160)), int(hang.get("width", 2))
            top = cy - big                                  # top row of the glass
            y = top - 1
            while y > 0 and top - y <= limit and px[cx, y] == AIR_RGB:
                y -= 1
            if y <= 0 or px[cx, y] == AIR_RGB:
                raise ValueError(f"orb at {cx, cy}: nothing to hang from within {limit} px above")
            x0 = cx - (hw - 1) // 2
            self.draw.rectangle([x0, y + 1, x0 + hw - 1, top], fill=self.pal.rgb(hang.get("material", "root")))
            stem = top - 1 - y
        liquid_px, glass_px = orb_cells(cx, cy, r, t)
        for x, y in liquid_px:
            px[x, y] = liq
        for x, y in glass_px:
            px[x, y] = glass
        self.orbs.append({"x": cx, "y": cy, "r": r, "t": t, "liquid": liquid})
        # no vine hanging inside an orb
        self.decor = [d for d in self.decor if (d["x"] - cx) ** 2 + (d["y"] - cy) ** 2 > (big + 4) ** 2]
        return {"liquid_px": len(liquid_px), "stem": stem}

    def op_turret(self, op):
        """Arena turret: an enemy the HOST places with its feet on (x, y) when the fight goes live - by default the
        game's IT-Tankki (Hiisi rocket tank), pinned, immune, firing long-range homing rockets every 2 s
        (mods/.../scripts/match/turrets.lua). Give it an unbreakable platform. With mirror_x a turret within 4 px of
        the centre line stays single; others get a mirrored twin."""
        self.turrets.append({"x": int(op["x"]), "y": int(op["y"]),
                             "file": op.get("entity", "data/entities/animals/tank_rocket.xml")})

    def op_fountain(self, op):
        """Heal fountain: the game's healing bolts rain down from the nozzle point (x, y) - an air pixel just under a
        spout - from FIGHT! until sudden death (mods/.../scripts/arena/fountains.lua; every client rains its own and
        heals only its own player). Optional: rate (bolts/s, 6), spread (largest sideways px/s at the nozzle, 40), speed
        (px/s down at the nozzle, 60). The strength is a Mod Setting (HP/s in the middle of the stream). With mirror_x a
        fountain within 4 px of the centre line stays single; others get a mirrored twin."""
        f = {"x": int(op["x"]), "y": int(op["y"])}
        for k in ("rate", "spread", "speed"):
            if k in op:
                f[k] = float(op[k])
        self.fountains.append(f)

    def op_saw(self, op):
        """Saw spawner (gimmick, CR-045): from FIGHT! the host launches the game's Giga disc from (x, y) - a point in
        open air - and one more every `every` seconds; each bounces around the arena for the whole fight at the disc's
        own speed (mods/.../scripts/arena/saws.lua: every game runs its own discs, the host launches them and keeps them
        in step). Optional: every (s, 30), first (s after FIGHT!, 1), speed (px/s, 250 = the Giga disc's own), max
        (discs at once, 12). With mirror_x a spawner within 4 px of the centre line stays single; others get a twin."""
        sw = {"x": int(op["x"]), "y": int(op["y"])}
        for k in ("every", "first", "speed", "max"):
            if k in op:
                sw[k] = float(op[k])
        self.saws.append(sw)

    def op_stream(self, op):
        """Liquid inflow (CR-046, Flooding Grounds): from `start` s after FIGHT! for `seconds` s, every game pours
        `material` into the arena at (x, y) - an air point, e.g. inside a pipe - with velocity (vx, vy) px/s
        (mods/.../scripts/arena/streams.lua; Entangled Worlds' world sync keeps the pixels in step). How much: give
        `rate` (px per frame), or `fill`: {x, y, level} = flood the air connected to (x, y) at or below row `level`;
        the tools count that basin and every stream sharing the same `fill` pours its share (+ `margin`, 0.12) within
        `seconds`. With mirror_x a stream within 4 px of the centre line stays single; others get a mirrored twin
        (vx negated)."""
        s = {"x": int(op["x"]), "y": int(op["y"]), "vx": float(op.get("vx", 0)), "vy": float(op.get("vy", 0)),
             "material": str(op.get("material", "water")), "start": float(op.get("start", 10)),
             "seconds": float(op.get("seconds", 60))}
        if "rate" in op:
            s["rate"] = float(op["rate"])
        if "fill" in op:
            f = op["fill"]
            s["fill"] = {"x": int(f["x"]), "y": int(f["y"]), "level": int(f["level"])}
            s["margin"] = float(op.get("margin", 0.12))
        if "rate" not in s and "fill" not in s:
            raise ValueError("stream: give 'rate' (px per frame) or 'fill' {x, y, level}")
        self.streams.append(s)

    def op_seamine(self, op):
        """Hanging sea mine (CR-046): the game's chained sea mine (Merimiina, as in the Mines), hung at (x, y) - its
        centre, in open air - from the first solid pixel straight above (the game's own chain, <= ~190 px). Every
        game hangs its own copy when the fight's arena is ready; a blast in any game sets off that mine in every
        game (mods/.../scripts/arena/seamines.lua). One use: a blown mine is gone for the fight. With mirror_x a
        mine within 4 px of the centre line stays single; others get a mirrored twin."""
        self.seamines.append({"x": int(op["x"]), "y": int(op["y"]),
                              "file": op.get("entity", "mods/noita_kilpakentta/files/entities/nk_hanging_seamine.xml")})

    def op_props(self, op):
        """Physics props (explosive boxes, propane tanks, barrels, sea mines...) the HOST spawns at fight start;
        Entangled Worlds syncs exactly these files (validate warns about others). Positions are chosen after the
        spawns are known: on floors ("on": "floor") or floating on liquids ("on": "liquid"), away from spawns."""
        self.prop_requests.append(op)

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
        # decor follows the authoritative half
        if mode == "mirror_x":
            left = [d for d in self.decor if d["x"] < w // 2]
            self.decor = left + [{**d, "x": w - 1 - d["x"]} for d in left]
        elif mode in ("mirror_y", "rotate_180"):
            top = [d for d in self.decor if d["y"] < h // 2]
            self.decor = top if mode == "mirror_y" else top + [{**d, "x": w - 1 - d["x"], "y": h - 1 - d["y"]} for d in top]
        # orbs too (an orb across the mirror line is cut in half: validate reports it)
        if mode == "mirror_x":
            keep = [o for o in self.orbs if o["x"] < w // 2]
            self.orbs = keep + [{**o, "x": w - 1 - o["x"]} for o in keep]
        elif mode == "mirror_y":
            keep = [o for o in self.orbs if o["y"] < h // 2]
            self.orbs = keep + [{**o, "y": h - 1 - o["y"]} for o in keep]
        else:
            keep = [o for o in self.orbs if o["y"] < h // 2]
            self.orbs = keep + [{**o, "x": w - 1 - o["x"], "y": h - 1 - o["y"]} for o in keep]
        # turrets: one on the centre line stays single, the others follow the authoritative half
        if mode == "mirror_x":
            centred = [t for t in self.turrets if abs(t["x"] - (w - 1) / 2) <= 4]
            left = [t for t in self.turrets if t["x"] < w // 2 and t not in centred]
            self.turrets = centred + left + [{**t, "x": w - 1 - t["x"]} for t in left]
            centred = [f for f in self.fountains if abs(f["x"] - (w - 1) / 2) <= 4]
            left = [f for f in self.fountains if f["x"] < w // 2 and f not in centred]
            self.fountains = centred + left + [{**f, "x": w - 1 - f["x"]} for f in left]
            centred = [q for q in self.saws if abs(q["x"] - (w - 1) / 2) <= 4]
            left = [q for q in self.saws if q["x"] < w // 2 and q not in centred]
            self.saws = centred + left + [{**q, "x": w - 1 - q["x"]} for q in left]
            centred = [s for s in self.streams if abs(s["x"] - (w - 1) / 2) <= 4]
            left = [s for s in self.streams if s["x"] < w // 2 and s not in centred]
            self.streams = centred + left + [{**s, "x": w - 1 - s["x"], "vx": -s["vx"]} for s in left]
            centred = [q for q in self.seamines if abs(q["x"] - (w - 1) / 2) <= 4]
            left = [q for q in self.seamines if q["x"] < w // 2 and q not in centred]
            self.seamines = centred + left + [{**q, "x": w - 1 - q["x"]} for q in left]

    def apply_border(self, material: str, thickness: int) -> None:
        c = self.pal.rgb(material)
        t = int(thickness)
        self.draw.rectangle([0, 0, self.w - 1, t - 1], fill=c)
        self.draw.rectangle([0, self.h - t, self.w - 1, self.h - 1], fill=c)
        self.draw.rectangle([0, 0, t - 1, self.h - 1], fill=c)
        self.draw.rectangle([self.w - t, 0, self.w - 1, self.h - 1], fill=c)


STANDABLE = ("solid", "wall", "powder", "box2d")   # players stand fine on soil/sand/snow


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
        if pal.role_of(px[x, yy]) in STANDABLE:
            return d
        if pal.role_of(px[x, yy]) not in ("air",):
            return None
    return None


def main_region(img: Image.Image, pal: Palette, wild: bool = False):
    """f(feet_x, feet_y) -> True when a player standing there is in the arena's largest open area - the one a box a
    little roomier than a player (reach.ROOMY_BOX) moves through without digging: no spawn behind a squeeze that a
    few grains of fallen soil could close (tools/arena/reach.py, CR-044)"""
    import reach
    safe, _ = reach.classify(img, pal, keep_is_open=not wild)
    free = reach.fit(safe, reach.ROOMY_BOX)
    w, h = free.size
    grid = bytearray(free.tobytes())
    best, best_n, lab = None, 0, 0
    # label the regions (seeded on a coarse grid: a gap too small to hold a 4 px grid point is never the main area;
    # labels 1..250, 255 = not labelled)
    for y in range(0, h, 4):
        for x in range(0, w, 4):
            if lab < 250 and grid[y * w + x] == 255:
                lab += 1
                n = reach._fill(grid, w, h, x, y, lab)
                if n > best_n:
                    best, best_n = lab, n

    def in_main(fx: int, fy: int) -> bool:
        o = reach.origin_for(free, fx, fy)
        return o is not None and best is not None and grid[o[1] * w + o[0]] == best

    return in_main


def auto_spawns(img: Image.Image, pal: Palette, count: int, symmetry: str | None, min_dist: int = 110) -> list[tuple[int, int]]:
    """Pick spawn feet positions on standable ground, spread out (greedy farthest-point)."""
    w, h = img.size
    px = img.load()
    cands = []
    margin = 32                                   # keep spawns away from the border / corners
    # mirrored spawns must not end up next to their own mirror image (keep >= 120 px apart)
    x_limit = w // 2 - 60 if symmetry == "mirror_x" else w - margin
    for y in range(SPAWN_CLEAR_H + margin, h - margin, 2):
        for x in range(margin, x_limit, 3):
            if px[x, y] == AIR_RGB and pal.role_of(px[x, y + 1]) in STANDABLE and spawn_ok(img, x, y):
                cands.append((x, y))
    if not cands:
        return []
    # CR-044: only floor in the arena's main open area - the cave noise leaves sealed bubbles with a floor in them,
    # and a spawn there had to dig out. (Picks that were fine before stay exactly the same.)
    main = main_region(img, pal)
    want = count if symmetry != "mirror_x" else max(1, math.ceil(count / 2))
    rng = random.Random(1234)
    first = rng.choice(cands)
    for _ in range(200):
        if main(*first):
            break
        first = rng.choice(cands)
    chosen = [first]
    while len(chosen) < want:
        best, best_d = None, -1
        for c in cands:
            if not main(*c):
                continue
            d = min((c[0] - s[0]) ** 2 + (c[1] - s[1]) ** 2 for s in chosen)
            if d > best_d:
                best, best_d = c, d
        if best is None or best_d < min_dist ** 2:
            break
        chosen.append(best)
    if symmetry == "mirror_x":
        chosen += [(w - 1 - x, y) for x, y in chosen]
    return chosen[:max(count, 2)]


def place_props(img: Image.Image, pal: Palette, requests: list[dict], spawns, symmetry: str | None,
                seed: int) -> list[dict]:
    """Resolve 'props' ops on the finished image: spots on floors / liquid surfaces with ~12x12 px of air above, away
    from spawns and from each other. With mirror_x every prop gets a mirrored twin (fair maps)."""
    w, h = img.size
    px = img.load()
    out: list[dict] = []
    for k, req in enumerate(requests):
        rng = random.Random(int(req.get("seed", seed + 17 * (k + 1))))
        files = list(req["entities"])
        on = req.get("on", "floor")
        away = int(req.get("away_from_spawns", 80))
        mirror = symmetry == "mirror_x" and req.get("mirror", True)
        x0, y0, rw, rh = [int(v) for v in req.get("region", [0, 0, w, h])]
        x_end = min(w - 8, x0 + rw, (w // 2 - 24) if mirror else w)
        cands = []
        for y in range(max(14, y0), min(h - 2, y0 + rh)):
            for x in range(max(8, x0), x_end, 3):
                if px[x, y] != AIR_RGB:
                    continue
                below = pal.role_of(px[x, y + 1])
                if on == "floor" and below not in STANDABLE:
                    continue
                if on == "liquid" and below != "liquid":
                    continue
                head = 7 if on == "liquid" else 11
                if any(px[xx, yy] != AIR_RGB for xx in range(x - 5, x + 6, 2) for yy in range(y - head, y + 1, 2)):
                    continue
                if any((x - sx) ** 2 + (y - sy) ** 2 < away * away for sx, sy in spawns):
                    continue
                cands.append((x, y))
        rng.shuffle(cands)
        placed = 0
        for x, y in cands:
            if placed >= int(req.get("count", 1)):
                break
            if any((x - q["x"]) ** 2 + (y - q["y"]) ** 2 < 40 * 40 for q in out):
                continue
            f = files[placed % len(files)]
            out.append({"file": f, "x": x, "y": y - 6})
            if mirror:
                out.append({"file": f, "x": w - 1 - x, "y": y - 6})
            placed += 1
        if placed < int(req.get("count", 1)):
            PROP_SHORTFALLS.append(f"props {files}: placed {placed} of {req.get('count', 1)} (no free {on} spot)")
    return out


PROP_SHORTFALLS: list[str] = []


KNOWN_OPS = ("rect, platform, ellipse, polygon, line, pool, ascii, noise, scatter, clear, terrain, tunnel, cavern, "
             "ledge, spikes, naturalize, crumble, vines, pod, gallery, flood, beams, room, bushes, props, orb, turret, fountain, "
             "saw, stream, seamine, cells, wang")
_WANG_TILESETS: dict = {}           # parsed wang templates (op "wang"), by path


def mask_spans(mask: Image.Image) -> list[list[int]]:
    """Rows of an 'L' mask (0 / 255) as runs [y, first x, last x]."""
    w, h = mask.size
    data = mask.point(lambda v: 255 if v > 127 else 0).tobytes()
    out = []
    for y in range(h):
        row = data[y * w:(y + 1) * w]
        x = row.find(255)
        while x != -1:
            e = row.find(0, x)
            e = w if e == -1 else e
            out.append([y, x, e - 1])
            x = row.find(255, e)
    return out


def basin_pixels(img: Image.Image, x: int, y: int, level: int, cap: int = 2_000_000) -> int:
    """Air pixels connected to (x, y) at or below row `level` (4-neighbours) - what a stream's `fill` floods."""
    w, h = img.size
    px = img.load()
    if not (0 <= x < w and level <= y < h) or px[x, y] != AIR_RGB:
        raise ValueError(f"stream fill point {x, y} must be air at or below level {level}")
    seen = bytearray(w * h)
    seen[y * w + x] = 1
    stack, n = [(x, y)], 0
    while stack:
        cx, cy = stack.pop()
        n += 1
        if n > cap:
            break
        for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
            if 0 <= nx < w and level <= ny < h and not seen[ny * w + nx] and px[nx, ny] == AIR_RGB:
                seen[ny * w + nx] = 1
                stack.append((nx, ny))
    return n


def stream_rates(img: Image.Image, streams: list[dict]) -> None:
    """Streams with a `fill` target: count the basin once per target and give each stream sharing it its rate
    (px per frame) so that together they fill it, plus the margin, within their `seconds`."""
    groups: dict[tuple, list[dict]] = {}
    for s in streams:
        if "fill" in s:
            f = s["fill"]
            groups.setdefault((f["x"], f["y"], f["level"]), []).append(s)
    for (fx, fy, level), members in groups.items():
        volume = basin_pixels(img, fx, fy, level)
        for s in members:
            frames = max(1.0, s["seconds"] * 60)
            s["volume"] = volume
            s["rate"] = round(volume * (1 + s.get("margin", 0.12)) / frames / len(members), 2)


def build_from_spec(spec: dict, pal: Palette, spec_path: Path | None = None) -> Arena:
    w, h = resolve_size(spec.get("size", "M"))
    seed = int(spec.get("seed", 1))
    kind = spec.get("kind", "designed")
    if kind not in ("designed", "wild"):
        raise ValueError("kind must be 'designed' or 'wild'")
    fill = spec.get("fill", "keep" if kind == "wild" else "air")
    cv = Canvas(pal, w, h, fill, seed)
    border = spec.get("border", {})
    border_mat, border_t = border.get("material", "nk_arena_wall"), border.get("thickness", 8)
    cv.apply_border(border_mat, border_t)            # early copy: dressing ops see the walls as solid
    stats = {}
    for i, op in enumerate(spec.get("ops", [])):
        fn = getattr(cv, "op_" + op.get("op", ""), None)
        if fn is None:
            raise ValueError(f"op #{i}: unknown op {op.get('op')!r}. Known: {KNOWN_OPS}")
        res = fn(op)
        if isinstance(res, dict):
            stats[f"{op['op']}#{i}"] = res
    spawns_spec = spec.get("spawns", [])
    if isinstance(spawns_spec, list):
        cv.spawns += [(int(s[0]), int(s[1])) for s in spawns_spec]
    cv.apply_symmetry(spec.get("symmetry"))
    cv.apply_border(border_mat, border_t)
    spawns = list(cv.spawns)
    if spawns_spec == "auto" or (isinstance(spawns_spec, dict) and spawns_spec.get("auto")):
        n = spawns_spec.get("count", 4) if isinstance(spawns_spec, dict) else 4
        spawns += auto_spawns(cv.img, pal, n, spec.get("symmetry"))
    players = spec.get("players", [2, 4])
    extra = {"notes": spec.get("notes", ""), "kind": kind,
             "edge_textures": bool(spec.get("edge_textures", kind == "wild" or "background" in spec)),
             "decor": cv.decor}
    if cv.orbs:
        extra["orbs"] = cv.orbs
    if cv.turrets:
        extra["turrets"] = cv.turrets
    if cv.fountains:
        extra["fountains"] = cv.fountains
    if cv.saws:
        extra["saws"] = cv.saws
    if cv.streams:
        stream_rates(cv.img, cv.streams)
        extra["streams"] = cv.streams
    if cv.seamines:
        extra["seamines"] = cv.seamines
    if spec.get("polymorph"):
        # CR-046: players lose their permanent polymorph protection during fights in this arena (its liquids polymorph)
        extra["polymorph"] = True
    if cv.spectator:
        extra["spectator"] = list(cv.spectator)
    background = None
    bg = spec.get("background")
    if bg and bg.get("style", "none") != "none":
        solid = ImageChops.invert(cv._air_L())
        background = natural.background_image(w, h, bg["style"], int(bg.get("seed", seed)), solid)
        keep = None
        if bg.get("region"):
            # only behind part of the arena (e.g. a mine's back wall in an otherwise open map; the backdrop shows
            # elsewhere): a polygon [[x, y], ...], a rect [x, y, w, h] or "cells" = what the cells ops covered, shrunk
            # by region_erode px (the generated rock's edge wanders a few px around its cells); transparent outside
            reg = bg["region"]
            keep = Image.new("L", (w, h), 0)
            if reg == "cells":
                if cv.cells_area is None:
                    raise ValueError("background.region 'cells' needs a cells op")
                keep = cv.cells_area
                er = int(bg.get("region_erode", 0))
                if er > 0:
                    keep = keep.filter(ImageFilter.MinFilter(2 * er + 1))
            elif isinstance(reg[0], (list, tuple)):
                ImageDraw.Draw(keep).polygon([tuple(p) for p in reg], fill=255)
            else:
                rx, ry, rw, rh = [int(v) for v in reg]
                ImageDraw.Draw(keep).rectangle([rx, ry, rx + rw - 1, ry + rh - 1], fill=255)
        frames = None
        if bg.get("frames"):
            # CR-047: wooden mine-support frames painted into the back wall where a passage fits one (scenery only)
            fr = bg["frames"]
            frames, n_frames = natural.back_frames(
                background, solid, fr.get("region", [0, 0, w, h]), int(fr.get("seed", seed + 77)),
                spacing=tuple(fr.get("spacing", [56, 110])), width=tuple(fr.get("width", [30, 44])),
                min_h=int(fr.get("min_h", 34)), max_h=int(fr.get("max_h", 64)),
                mirror=spec.get("symmetry") == "mirror_x")
            extra["back_frames"] = n_frames
        if keep is not None:
            # fully transparent (and black, so the PNGs stay small) outside the region
            background = Image.composite(background, Image.new("RGBA", (w, h), (0, 0, 0, 0)), keep)
        if bg.get("game_texture"):
            # CR-047: the game's own picture (e.g. the Mines' back wall) painted over ours inside the region when the
            # mod starts (files/scripts/arena/back_fill.lua, ModImage API) - read from the player's game files, never
            # copied. Our procedural back wall stays underneath as the fallback; the frames stay in front.
            tex = str(bg["game_texture"])
            local = PROJECT_ROOT / "vendor" / "noita-data" / tex
            if not local.is_file():
                raise ValueError(f"background.game_texture {tex!r} not found in the extracted game data")
            if keep is None:
                raise ValueError("background.game_texture needs a region (use backdrop to tile it everywhere)")
            fill = keep if frames is None else ImageChops.subtract(keep, frames)
            with Image.open(local) as tex_img:
                extra["back_fill"] = {"file": tex, "w": tex_img.size[0], "h": tex_img.size[1],
                                      "spans": mask_spans(fill)}
        extra["background_style"] = bg["style"]
    pad = spec.get("pad", list(PAD_DEFAULT))
    extra["pad"] = [0, 0] if pad is False else [int(pad[0]), int(pad[1])]
    if spec.get("backdrop"):
        bd_file = str(spec["backdrop"])
        local = PROJECT_ROOT / "vendor" / "noita-data" / bd_file
        if not local.is_file():
            raise ValueError(f"backdrop {bd_file!r} not found in the extracted game data")
        with Image.open(local) as bd_img:
            extra["backdrop"] = {"file": bd_file, "w": bd_img.size[0], "h": bd_img.size[1]}
    if cv.prop_requests:
        PROP_SHORTFALLS.clear()
        extra["props"] = place_props(cv.img, pal, cv.prop_requests, spawns, spec.get("symmetry"), seed)
        if PROP_SHORTFALLS:
            extra["prop_warnings"] = list(PROP_SHORTFALLS)
    if kind == "wild":
        import world_sites
        site_spec = spec.get("sites", {})
        sites = world_sites.find_sites(site_spec.get("biomes", ["@mines"]), w, h,
                                       max_sites=int(site_spec.get("max", 24)),
                                       min_distance=int(site_spec.get("min_distance", 1100)))
        if not sites:
            raise ValueError(f"no world sites fit a {w}x{h} arena in biomes {site_spec.get('biomes')}")
        extra["sites"] = sites
        extra["site_biomes"] = site_spec.get("biomes", ["@mines"])
        # the same arena in the ARENA world: sites inside the real-biome zones near the lobby (padded size)
        pad = extra.get("pad", list(PAD_DEFAULT))
        pw, ph = w + 2 * int(pad[0]), h + 2 * int(pad[1])
        extra["void_sites"] = world_sites.find_sites(site_spec.get("biomes", ["@mines"]), pw, ph, max_sites=8,
                                                     min_distance=600, margin=0, step=32, exclude_near_start=0,
                                                     grid=world_sites.arena_world_grid())
    if stats:
        extra["build_stats"] = stats
    arena = Arena(
        id=spec["id"], name=spec.get("name", spec["id"]), image=cv.img, spawns=spawns,
        author=spec.get("author", "unknown"), description=spec.get("description", ""),
        tags=list(spec.get("tags", [])), players=(int(players[0]), int(players[1])),
        source="spec", source_file=str(spec_path.relative_to(PROJECT_ROOT)) if spec_path else "",
        extra=extra, background=background,
    )
    if spec.get("lights", "auto") == "auto":
        arena.extra["lights"] = [list(l) for l in auto_lights(arena)]
    else:
        arena.extra["lights"] = [list(map(int, l)) for l in spec["lights"]]
    return arena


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
        rep.errors.append(f"arena is {w}x{h}; max is {MAX_W}x{MAX_H} (one fresh fight spot with its border). "
                          "Split larger maps.")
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
        if rgb == KEEP_RGB:
            if arena.kind != "wild":
                rep.errors.append(f"{count} px of #000000 ('keep existing terrain') - paint air (#000042) instead")
            else:
                role_count["keep"] = role_count.get("keep", 0) + count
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
    # CR-044: every spawn reaches every other one without digging (player-sized box through air and liquids; in wild
    # arenas through the carved pods/tunnels alone - the game's own terrain there could be solid rock)
    if len(arena.spawns) >= 2:
        import reach
        res = reach.check(img, pal, list(arena.spawns), arena.kind == "wild", reach.PLAYER_BOX)
        for msg in reach.problems("", list(arena.spawns), res, "player-sized box"):
            rep.errors.append(msg.strip())

    fluid = role_count.get("liquid", 0) + role_count.get("powder", 0) + role_count.get("gas", 0)
    interior = max(1, (w - 2 * MIN_BORDER) * (h - 2 * MIN_BORDER))
    if fluid / interior > FLUID_WARN_FRACTION:
        rep.warnings.append(f"liquids/powders/gases cover {100 * fluid / interior:.0f}% of the interior "
                            "(heavy to simulate and to sync over the network)")
    if role_count.get("box2d"):
        rep.warnings.append(f"{role_count['box2d']} px of physics (box2d) materials: Entangled Worlds does not sync these")
    if arena.kind == "wild":
        rep.stats["natural"] = f"{100 * role_count.get('keep', 0) / total:.0f}%"
        rep.stats["sites"] = len(arena.extra.get("sites", []))
        if not arena.extra.get("sites"):
            rep.errors.append("wild arena without world sites")
        if not arena.extra.get("spectator"):
            rep.warnings.append("wild arena without a spectator gallery (op 'gallery'): spectators wait on the roof")
    elif role_count.get("air", 0) / total < 0.2:
        rep.warnings.append("less than 20% air - is this arena playable?")
    rep.stats["lamps"] = len(arena.extra.get("lights", []))
    for msg in arena.extra.get("prop_warnings", []):
        rep.warnings.append(msg)
    props = arena.extra.get("props", [])
    if props:
        rep.stats["props"] = len(props)
        unsynced = sorted({q["file"] for q in props if q["file"] not in SYNCED_PROPS})
        if unsynced:
            rep.warnings.append(f"props Entangled Worlds does not sync (each player would get their own copy): {unsynced}")
    if arena.extra.get("spectator"):
        sx, sy = arena.extra["spectator"]
        if not spawn_ok(img, sx, sy):
            rep.errors.append(f"spectator gallery at {sx, sy} needs a {SPAWN_CLEAR_W}x{SPAWN_CLEAR_H}px air box")
    rep.stats["decor"] = len(arena.extra.get("decor", []))
    if arena.extra.get("orbs"):
        validate_orbs(arena, pal, rep)
    for i, t in enumerate(arena.extra.get("turrets", []), 1):
        tx, ty = int(t["x"]), int(t["y"])
        where = f"turret #{i} {tx, ty}"
        if not (MIN_BORDER + 12 <= tx < w - MIN_BORDER - 12 and 24 <= ty < h - MIN_BORDER - 1):
            rep.errors.append(f"{where}: not inside the arena")
            continue
        if any(px[x, y] != AIR_RGB for x in range(tx - 10, tx + 11) for y in range(ty - 15, ty + 1)):
            rep.errors.append(f"{where}: needs a 21x16 px air box above its feet (room for the tank)")
        if pal.role_of(px[tx, ty + 1]) not in ("wall", "solid"):
            rep.errors.append(f"{where}: no solid platform directly under its feet")
        elif pal.role_of(px[tx, ty + 1]) != "wall":
            rep.warnings.append(f"{where}: its platform is breakable - rockets and spells can dig it out from under it")
    if arena.extra.get("turrets"):
        rep.stats["turrets"] = len(arena.extra["turrets"])
    for i, f in enumerate(arena.extra.get("fountains", []), 1):
        fx, fy = int(f["x"]), int(f["y"])
        where = f"fountain #{i} {fx, fy}"
        if not (MIN_BORDER <= fx < w - MIN_BORDER and MIN_BORDER <= fy < h - MIN_BORDER):
            rep.errors.append(f"{where}: not inside the arena")
            continue
        if px[fx, fy] != AIR_RGB:
            rep.errors.append(f"{where}: the nozzle point must be air (put it just under the spout)")
            continue
        fall = 0                                         # open air straight down = the stream's path
        while fy + fall + 1 < h and px[fx, fy + fall + 1] == AIR_RGB:
            fall += 1
        if fall < 48:
            rep.warnings.append(f"{where}: only {fall} px of air below the nozzle - the stream hits something at once")
        elif pal.role_of(px[fx, fy + fall + 1]) not in ("wall", "solid"):
            rep.warnings.append(f"{where}: the stream lands on something you can't stand on")
        if fall > 260:
            rep.warnings.append(f"{where}: a {fall} px fall - the bolts spread wide and may die before they land")
        for j, (sx, sy) in enumerate(arena.spawns, 1):
            if abs(sx - fx) < 40 and fy < sy:
                rep.warnings.append(f"{where}: rains on spawn {j}")
    if arena.extra.get("fountains"):
        rep.stats["fountains"] = len(arena.extra["fountains"])
    for i, q in enumerate(arena.extra.get("saws", []), 1):
        qx, qy = int(q["x"]), int(q["y"])
        where = f"saw spawner #{i} {qx, qy}"
        if not (MIN_BORDER + 14 <= qx < w - MIN_BORDER - 14 and MIN_BORDER + 14 <= qy < h - MIN_BORDER - 14):
            rep.errors.append(f"{where}: not inside the arena")
            continue
        if any(px[x, y] != AIR_RGB for x in range(qx - 12, qx + 13) for y in range(qy - 12, qy + 13)):
            rep.errors.append(f"{where}: needs a 25x25 px air box around it (a disc is born there)")
        for j, (sx, sy) in enumerate(arena.spawns, 1):
            if math.hypot(sx - qx, sy - qy) < 110:
                rep.warnings.append(f"{where}: only {math.hypot(sx - qx, sy - qy):.0f} px from spawn {j}")
    if arena.extra.get("saws"):
        rep.stats["saws"] = len(arena.extra["saws"])
    inflow = 0
    for i, s in enumerate(arena.extra.get("streams", []), 1):
        sx, sy = int(s["x"]), int(s["y"])
        where = f"stream #{i} {sx, sy}"
        if not (MIN_BORDER + 2 <= sx < w - MIN_BORDER - 2 and MIN_BORDER + 2 <= sy < h - MIN_BORDER - 2):
            rep.errors.append(f"{where}: not inside the arena")
            continue
        if any(px[x, y] != AIR_RGB for x in range(sx - 2, sx + 3) for y in range(sy - 2, sy + 3)):
            rep.errors.append(f"{where}: needs a 5x5 px air box at its mouth")
        speed = math.hypot(s.get("vx", 0), s.get("vy", 0))
        if speed > 0:
            ux, uy = s["vx"] / speed, s["vy"] / speed
            if any(px[round(sx + ux * k), round(sy + uy * k)] != AIR_RGB for k in range(3, 17)):
                rep.warnings.append(f"{where}: something solid within 16 px in front of it - the stream splashes back")
        inflow += float(s.get("rate", 0)) * float(s.get("seconds", 0)) * 60
        if "fill" in s:
            level = int(s["fill"]["level"])
            under = [j for j, (spx, spy) in enumerate(arena.spawns, 1) if spy >= level]
            rep.stats[f"stream{i}"] = (f"{s['material']} {s.get('rate', 0):g} px/frame from {s['start']:g} s for "
                                       f"{s['seconds']:g} s, basin {s.get('volume', '?')} px up to row {level}"
                                       + (f", floods spawn(s) {under}" if under else ""))
    if inflow:
        rep.stats["inflow"] = f"{int(inflow)} px ({100 * inflow / max(1, (w - 8) * (h - 8)):.0f}% of the interior)"
        if inflow > 0.25 * (w - 8) * (h - 8):
            rep.warnings.append("the streams pour in more than 25% of the interior - heavy to simulate and to sync")
    mines = arena.extra.get("seamines", [])
    for i, q in enumerate(mines, 1):
        qx, qy = int(q["x"]), int(q["y"])
        where = f"sea mine #{i} {qx, qy}"
        if not (MIN_BORDER + 8 <= qx < w - MIN_BORDER - 8 and MIN_BORDER + 20 <= qy < h - MIN_BORDER - 8):
            rep.errors.append(f"{where}: not inside the arena")
            continue
        if any(px[x, y] != AIR_RGB for x in range(qx - 6, qx + 7) for y in range(qy - 6, qy + 7)):
            rep.errors.append(f"{where}: needs a 13x13 px air box around its centre")
        top = qy - 8                                   # the game's chain starts at the mine's top (offset -1, -7)
        while top > 0 and qy - 8 - top <= 190 and px[qx - 1, top] == AIR_RGB:
            top -= 1
        if px[qx - 1, top] == AIR_RGB or qy - 8 - top > 190:
            rep.errors.append(f"{where}: nothing to hang from within 190 px straight above (the game's chain reaches 200)")
        elif pal.role_of(px[qx - 1, top]) not in ("solid", "wall"):
            rep.warnings.append(f"{where}: its chain hangs from something that isn't solid ({pal.role_of(px[qx - 1, top])})")
        else:
            rep.stats[f"seamine{i}_chain"] = qy - 8 - top
        for j, (spx, spy) in enumerate(arena.spawns, 1):
            if abs(spx - qx) < 40 and spy > qy:
                rep.warnings.append(f"{where}: hangs over spawn {j}")
        for j, o in enumerate(mines[:i - 1], 1):
            if math.hypot(o["x"] - qx, o["y"] - qy) < 36:
                rep.warnings.append(f"{where}: only {math.hypot(o['x'] - qx, o['y'] - qy):.0f} px from sea mine {j} "
                                    "(one blast sets the other off)")
    if mines:
        rep.stats["seamines"] = len(mines)
    if arena.extra.get("polymorph"):
        rep.stats["polymorph"] = "allowed"
    bf = arena.extra.get("back_fill")
    if bf:
        n = sum(s[2] - s[1] + 1 for s in bf.get("spans", []))
        rep.stats["back_fill"] = f"{bf['file'].rsplit('/', 1)[-1]} over {n} px (painted in at mod start)"
        if n == 0:
            rep.warnings.append("background.game_texture covers no pixels (empty region?)")
    if arena.extra.get("back_frames") is not None:
        rep.stats["back_frames"] = arena.extra["back_frames"]
    return rep


def validate_orbs(arena: Arena, pal: Palette, rep: Report) -> list[dict]:
    """Hazard orbs: whole and sealed in the final image, inside the arena, clear of spawns and of each other (the mod
    shatters everything of nk_orb_glass in an orb's square), exposed enough to be shot. Returns per-orb facts
    (exposed share, air drop below) for tools that report them."""
    img = arena.image
    w, h = img.size
    px = img.load()
    glass = pal.rgb(ORB_GLASS)
    squares, facts, by_liquid = [], [], {}
    for i, o in enumerate(arena.extra.get("orbs", []), 1):
        cx, cy, r, t, liquid = int(o["x"]), int(o["y"]), int(o["r"]), int(o.get("t", 2)), o.get("liquid", "acid")
        big = r + t
        where = f"orb #{i} {cx, cy} ({liquid})"
        if cx - big - 1 < MIN_BORDER or cy - big - 1 < MIN_BORDER or cx + big + 1 >= w - MIN_BORDER \
                or cy + big + 1 >= h - MIN_BORDER:
            rep.errors.append(f"{where}: too close to the arena edge")
            continue
        liquid_px, glass_px = orb_cells(cx, cy, r, t)
        liq = pal.rgb(liquid)
        bad = sum(px[x, y] != liq for x, y in liquid_px) + sum(px[x, y] != glass for x, y in glass_px)
        if bad:
            rep.errors.append(f"{where}: {bad} of its pixels were painted over (put orb ops last; keep orbs off the "
                              "mirror line)")
        cells = set(liquid_px) | set(glass_px)
        leaks = sum((x + dx, y + dy) not in cells for x, y in liquid_px for dx in (-1, 0, 1) for dy in (-1, 0, 1))
        if leaks:
            rep.errors.append(f"{where}: the glass ring is not closed ({leaks} leaking edges)")
        out2a, out2b = (big + 0.5) ** 2, (big + 1.5) ** 2
        ring = [(x, y) for y in range(cy - big - 2, cy + big + 3) for x in range(cx - big - 2, cx + big + 3)
                if out2a < (x - cx) ** 2 + (y - cy) ** 2 <= out2b]
        exposed = sum(px[x, y] == AIR_RGB for x, y in ring) / max(1, len(ring))
        if exposed < ORB_MIN_EXPOSED:
            rep.warnings.append(f"{where}: only {exposed:.0%} of the glass faces open air - hard to shoot")
        drop, y = 0, cy + big + 1
        while y < h and px[cx, y] == AIR_RGB:
            drop, y = drop + 1, y + 1
        for j, (sx, sy) in enumerate(arena.spawns, 1):
            bx0, by0, bx1, by1 = sx - SPAWN_CLEAR_W // 2, sy - SPAWN_CLEAR_H + 1, sx + SPAWN_CLEAR_W // 2, sy
            if not (cx + big < bx0 or cx - big > bx1 or cy + big < by0 or cy - big > by1):
                rep.errors.append(f"{where}: overlaps the room above spawn #{j}")
            elif abs(sx - cx) <= big + 12 and cy < sy:
                rep.warnings.append(f"{where}: hangs right over spawn #{j} (breaking it at FIGHT! floods that spawn)")
        sq = (cx - big - 1, cy - big - 1, cx + big + 1, cy + big + 1)
        for k, other in enumerate(squares, 1):
            if not (sq[2] < other[0] or sq[0] > other[2] or sq[3] < other[1] or sq[1] > other[3]):
                rep.errors.append(f"{where}: too close to orb #{k} (one shattering would also break the other's glass)")
        squares.append(sq)
        by_liquid[liquid] = by_liquid.get(liquid, 0) + len(liquid_px)
        facts.append({"orb": i, "x": cx, "y": cy, "liquid": liquid, "exposed": exposed, "drop": drop})
    rep.stats["orbs"] = len(squares)
    rep.stats["orb_liquid_px"] = by_liquid
    return facts


# ----------------------------------------------------------------------------------------------- lights
def auto_lights(arena: Arena) -> list[tuple[int, int]]:
    """Lamp positions in open air (explicit air only, so wild arenas get lamps in their pods and carved caves):
    first one above each spawn, then spread out greedily. The mod places a warm light entity at each."""
    img = arena.image
    w, h = img.size
    px = img.load()

    def open_air(x, y):
        if not (LIGHT_CLEARANCE <= x < w - LIGHT_CLEARANCE and LIGHT_CLEARANCE <= y < h - LIGHT_CLEARANCE):
            return False
        for dx, dy in ((0, 0), (LIGHT_CLEARANCE, 0), (-LIGHT_CLEARANCE, 0), (0, LIGHT_CLEARANCE), (0, -LIGHT_CLEARANCE),
                       (7, 7), (-7, 7), (7, -7), (-7, -7)):
            if px[x + dx, y + dy] != AIR_RGB:
                return False
        return True

    cands = [(x, y) for y in range(LIGHT_CLEARANCE, h - LIGHT_CLEARANCE, 12)
             for x in range(LIGHT_CLEARANCE, w - LIGHT_CLEARANCE, 12) if open_air(x, y)]
    if not cands:
        return []
    chosen: list[tuple[int, int]] = []

    def far_enough(c, d=LIGHT_SPACING):
        return all((c[0] - s[0]) ** 2 + (c[1] - s[1]) ** 2 >= d * d for s in chosen)

    for sx, sy in arena.spawns:                      # one lamp ~50 px above each spawn
        best = min(cands, key=lambda c: (c[0] - sx) ** 2 + (c[1] - (sy - 50)) ** 2)
        if (best[0] - sx) ** 2 + (best[1] - sy) ** 2 < 140 ** 2 and far_enough(best, LIGHT_SPACING * 0.6):
            chosen.append(best)
    rng = random.Random(len(cands) * 7 + w)
    rng.shuffle(cands)
    cap = max(4, (w * h) // (LIGHT_SPACING * LIGHT_SPACING) + len(chosen))
    for c in cands:
        if len(chosen) >= cap:
            break
        if far_enough(c):
            chosen.append(c)
    return chosen


def tile_grid(w: int, h: int, max_tile: int = TILE_MAX) -> list[tuple[int, int, int, int, int, int]]:
    """(x, y, tw, th, col, row) pieces of at most max_tile px covering a w x h image."""
    cols, rows = max(1, math.ceil(w / max_tile)), max(1, math.ceil(h / max_tile))
    xs = [round(i * w / cols) for i in range(cols + 1)]
    ys = [round(j * h / rows) for j in range(rows + 1)]
    return [(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j], i, j) for j in range(rows) for i in range(cols)]


def write_shared_assets() -> Path:
    """files/arenas/_shared: nothing shared at the moment. Removes the 0.2.2 rock frame tile (replaced by the solid
    border built into every arena's pieces in 0.2.3)."""
    shared = ARENAS_DIR / SHARED_DIR_NAME
    old = shared / "frame_rock.png"
    if old.exists():
        old.unlink()
    if shared.is_dir() and not any(shared.iterdir()):
        shared.rmdir()
    return shared


# ----------------------------------------------------------------------------------------------- output
def _lua_str(s: str) -> str:
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def _save_clean_rgb(img: Image.Image, path: Path) -> None:
    clean = Image.new("RGB", img.size)
    clean.paste(img.convert("RGB"), (0, 0))         # fresh image: no gamma/ICC/text chunks carried over
    clean.save(path, "PNG", optimize=True)
    head = path.read_bytes()
    for chunk in (b"gAMA", b"iCCP", b"sRGB", b"cHRM"):
        if chunk in head:
            raise RuntimeError(f"{path} unexpectedly contains a {chunk.decode()} chunk")


def _pad_for(arena: Arena) -> tuple[int, int]:
    pad = arena.extra.get("pad", list(PAD_DEFAULT))
    if not pad:
        return 0, 0
    return int(pad[0]), int(pad[1])


def runtime_layout(arena: Arena, pal: Palette) -> dict:
    """What the GAME gets: the arena inside a thick solid border (PAD_MATERIAL), plus a sealed spectator room carved
    into the top border for designed arenas. Tools keep working on the plain arena (materials.png, arena.json)."""
    w, h = arena.size
    bx, by = _pad_for(arena)
    W, H = w + 2 * bx, h + 2 * by
    img = Image.new("RGB", (W, H), pal.rgb(PAD_MATERIAL))
    img.paste(arena.image, (bx, by))
    bg = None
    if arena.background is not None:
        bg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        bg.paste(arena.background, (bx, by))
    ex = arena.extra
    if ex.get("spectator"):
        spectator = [ex["spectator"][0] + bx, ex["spectator"][1] + by]
    elif by >= 40:
        cx, gy = bx + w // 2, by - 12                    # room floor 12 px above the arena roof
        ImageDraw.Draw(img).rectangle([cx - 17, gy - 23, cx + 17, gy], fill=AIR_RGB)
        spectator = [cx, gy]
    else:
        spectator = None

    def shift(points):
        return [[int(p[0]) + bx, int(p[1]) + by] for p in points]

    return {
        "image": img, "background": bg, "W": W, "H": H, "pad": (bx, by),
        "play": {"x": bx, "y": by, "w": w, "h": h},
        "spawns": shift(arena.spawns),
        "lights": shift(ex.get("lights", [])),
        "decor": [{**d, "x": d["x"] + bx, "y": d["y"] + by} for d in ex.get("decor", [])],
        "props": [{**d, "x": d["x"] + bx, "y": d["y"] + by} for d in ex.get("props", [])],
        "orbs": [{**o, "x": o["x"] + bx, "y": o["y"] + by} for o in ex.get("orbs", [])],
        "turrets": [{**t, "x": t["x"] + bx, "y": t["y"] + by} for t in ex.get("turrets", [])],
        "fountains": [{**f, "x": f["x"] + bx, "y": f["y"] + by} for f in ex.get("fountains", [])],
        "saws": [{**q, "x": q["x"] + bx, "y": q["y"] + by} for q in ex.get("saws", [])],
        "streams": [{**s, "x": s["x"] + bx, "y": s["y"] + by} for s in ex.get("streams", [])],
        "seamines": [{**q, "x": q["x"] + bx, "y": q["y"] + by} for q in ex.get("seamines", [])],
        "spectator": spectator,
    }


def write_arena(arena: Arena, pal: Palette) -> Path:
    out = ARENAS_DIR / arena.id
    out.mkdir(parents=True, exist_ok=True)
    _save_clean_rgb(arena.image, out / "materials.png")       # plain arena: tools, previews, re-imports
    w, h = arena.size
    bg_path = out / "background.png"
    if arena.background is not None:
        arena.background.save(bg_path, "PNG", optimize=True)
    elif bg_path.exists():
        bg_path.unlink()
    if "lights" not in arena.extra:
        arena.extra["lights"] = [list(l) for l in auto_lights(arena)]
    if "pad" not in arena.extra:
        arena.extra["pad"] = list(PAD_DEFAULT)
    rt = runtime_layout(arena, pal)
    # pieces the game actually stamps (<= TILE_MAX px each), border included
    tiles_dir = out / "tiles"
    tiles_dir.mkdir(exist_ok=True)
    for old in tiles_dir.glob("*.png"):
        old.unlink()
    tiles = []
    for x, y, tw, th, col, row in tile_grid(rt["W"], rt["H"]):
        m_name, b_name = f"m_{col}_{row}.png", f"b_{col}_{row}.png"
        _save_clean_rgb(rt["image"].crop((x, y, x + tw, y + th)), tiles_dir / m_name)
        tile = {"x": x, "y": y, "w": tw, "h": th, "materials": m_name}
        if rt["background"] is not None:
            piece = rt["background"].crop((x, y, x + tw, y + th))
            if piece.getchannel("A").getextrema()[1] > 0:        # skip pieces that are pure border
                piece.save(tiles_dir / b_name, "PNG", optimize=True)
                tile["background"] = b_name
        tiles.append(tile)
    meta = {
        "id": arena.id, "name": arena.name, "author": arena.author, "description": arena.description,
        "width": w, "height": h, "spawns": [list(s) for s in arena.spawns], "tags": arena.tags,
        "players_min": arena.players[0], "players_max": arena.players[1],
        "source": arena.source, "source_file": arena.source_file, "built_at": time.strftime("%Y-%m-%d %H:%M"),
        **arena.extra,
    }
    (out / "arena.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    base = f"mods/{MOD_ID}/files/arenas/{arena.id}"
    spawns_lua = ", ".join(f"{{ x = {x}, y = {y} }}" for x, y in rt["spawns"])
    tags_lua = ", ".join(_lua_str(t) for t in arena.tags)
    ex = arena.extra
    bx, by = rt["pad"]
    pl = rt["play"]
    lua = [
        f"-- GENERATED by tools/arena ({arena.source}: {arena.source_file or 'n/a'}). Regenerate instead of editing.",
        "-- All coordinates are relative to the top-left corner of the stamped area (arena + solid border).",
        "return {",
        f"\tid = {_lua_str(arena.id)},",
        f"\tname = {_lua_str(arena.name)},",
        f"\tauthor = {_lua_str(arena.author)},",
        f"\tdescription = {_lua_str(arena.description)},",
        f"\tkind = {_lua_str(arena.kind)},  -- designed: stamped in a sky slot | wild: frame around generated terrain",
        f"\twidth = {rt['W']}, height = {rt['H']},",
        f"\t-- the playable inside; around it a {bx} / {by} px solid unbreakable border ({PAD_MATERIAL})",
        f"\tplay = {{ x = {pl['x']}, y = {pl['y']}, w = {pl['w']}, h = {pl['h']} }},",
        f"\tmaterials_file = {_lua_str(base + '/materials.png')},  -- plain arena (tools); the game stamps `tiles`",
        "\tcolors_file = \"\",",
        "\tbackground_file = \"\",",
        f"\tedge_textures = {'true' if ex.get('edge_textures') else 'false'},",
        "\t-- spawn = feet position (pixel above the floor)",
        f"\tspawns = {{ {spawns_lua} }},",
        f"\ttags = {{ {tags_lua} }},",
        f"\tplayers_min = {arena.players[0]}, players_max = {arena.players[1]},",
    ]
    if rt["spectator"]:
        lua.append(f"\tspectator = {{ x = {rt['spectator'][0]}, y = {rt['spectator'][1]} }},  -- sealed room for the eliminated")
    if ex.get("backdrop"):
        bd = ex["backdrop"]
        lua.append(f"\t-- the game's own biome background, tiled behind the playable area at runtime (loaded by path)")
        lua.append(f"\tbackdrop = {{ file = {_lua_str(bd['file'])}, w = {bd['w']}, h = {bd['h']} }},")
    if rt["decor"]:
        lua.append("\t-- cosmetic vanilla entities, loaded by path after stamping (nothing copied from the game)")
        lua.append("\tdecor = {")
        lua += [f"\t\t{{ file = {_lua_str(d['file'])}, x = {d['x']}, y = {d['y']} }}," for d in rt["decor"]]
        lua.append("\t},")
    if rt["props"]:
        lua.append("\t-- physics props the HOST spawns when the arena is ready (Entangled Worlds syncs these files)")
        lua.append("\tprops = {")
        lua += [f"\t\t{{ file = {_lua_str(d['file'])}, x = {d['x']}, y = {d['y']} }}," for d in rt["props"]]
        lua.append("\t},")
    if rt["orbs"]:
        lua.append("\t-- hazard orbs: brittle glass (nk_orb_glass) full of liquid, shattered at the first hole by")
        lua.append("\t-- scripts/arena/orbs.lua. x, y = centre pixel, r = liquid radius, t = glass thickness (px)")
        lua.append("\torbs = {")
        lua += [f"\t\t{{ x = {o['x']}, y = {o['y']}, r = {o['r']}, t = {o['t']}, liquid = {_lua_str(o['liquid'])} }},"
                for o in rt["orbs"]]
        lua.append("\t},")
    if rt["turrets"]:
        lua.append("\t-- arena turrets (feet x, y): every game places its own copy - pinned, immune - and the host fires it:")
        lua.append("\t-- long-range homing rockets every game replays (scripts/match/turrets.lua)")
        lua.append("\tturrets = {")
        lua += [f"\t\t{{ x = {t['x']}, y = {t['y']}, file = {_lua_str(t['file'])} }}," for t in rt["turrets"]]
        lua.append("\t},")
    if rt["fountains"]:
        lua.append("\t-- heal fountains: the game's healing bolts rain from the nozzle (x, y) from FIGHT! until sudden death")
        lua.append("\t-- (scripts/arena/fountains.lua; every client rains its own; strength = Mod Settings > Healing fountain)")
        lua.append("\tfountains = {")
        for f in rt["fountains"]:
            opt = "".join(f", {k} = {f[k]:g}" for k in ("rate", "spread", "speed") if k in f)
            lua.append(f"\t\t{{ x = {f['x']}, y = {f['y']}{opt} }},")
        lua.append("\t},")
    if rt["saws"]:
        lua.append("\t-- saw spawners: from FIGHT! the game's Giga disc is launched from (x, y), one more every `every` seconds,")
        lua.append("\t-- each bouncing around the arena for the whole fight (scripts/arena/saws.lua; the host launches them)")
        lua.append("\tsaws = {")
        for q in rt["saws"]:
            opt = "".join(f", {k} = {q[k]:g}" for k in ("every", "first", "speed", "max") if k in q)
            lua.append(f"\t\t{{ x = {q['x']}, y = {q['y']}{opt} }},")
        lua.append("\t},")
    if rt["streams"]:
        lua.append("\t-- liquid inflows: from `start` s after FIGHT! for `seconds` s every game pours `rate` px of `material` per")
        lua.append("\t-- frame at (x, y) with velocity (vx, vy) px/s (scripts/arena/streams.lua; EW's world sync keeps the pixels")
        lua.append("\t-- in step). volume = the basin the tools counted for it (px)")
        lua.append("\tstreams = {")
        for s in rt["streams"]:
            vol = f", volume = {s['volume']}" if "volume" in s else ""
            lua.append(f"\t\t{{ x = {s['x']}, y = {s['y']}, vx = {s['vx']:g}, vy = {s['vy']:g}, "
                       f"material = {_lua_str(s['material'])}, start = {s['start']:g}, seconds = {s['seconds']:g}, "
                       f"rate = {s['rate']:g}{vol} }},")
        lua.append("\t},")
    if rt["seamines"]:
        lua.append("\t-- hanging sea mines (centre x, y): every game hangs its own copy on the game's chain once the arena is")
        lua.append("\t-- ready; a blast in any game sets that mine off in every game; one use (scripts/arena/seamines.lua)")
        lua.append("\tseamines = {")
        lua += [f"\t\t{{ x = {q['x']}, y = {q['y']}, file = {_lua_str(q['file'])} }}," for q in rt["seamines"]]
        lua.append("\t},")
    if ex.get("polymorph"):
        lua.append("\t-- players can be polymorphed here: their permanent polymorph protection is lifted for the fight (CR-046)")
        lua.append("\tpolymorph = true,")
    tile_base = base + "/tiles/"
    write_back_fill(arena, out, rt, tiles, tile_base)
    if ex.get("back_fill"):
        lua.append(f"\t-- the game's own {ex['back_fill']['file']} is painted into part of the back wall at mod start")
        lua.append("\t-- (back_fill.lua in this folder; scripts/arena/back_fill.lua)")
    lua.append(f"\t-- stamped piece by piece (<= {TILE_MAX} px, like vanilla's spliced scenes)")
    lua.append("\ttiles = {")
    for t in tiles:
        tbg = f", background = {_lua_str(tile_base + t['background'])}" if t.get("background") else ""
        lua.append(f"\t\t{{ x = {t['x']}, y = {t['y']}, materials = {_lua_str(tile_base + t['materials'])}{tbg} }},")
    lua.append("\t},")
    if rt["lights"]:
        lua.append("\t-- lamp positions in open air (generated); the mod puts a warm light at each")
        lua.append("\tlights = { " + ", ".join(f"{{ x = {lx}, y = {ly} }}" for lx, ly in rt["lights"]) + " },")
    if ex.get("void_sites"):
        lua.append("\t-- the same, in the ARENA world: inside the real-biome zones near the lobby (tools/world)")
        lua.append("\tvoid_sites = {")
        lua += [f"\t\t{{ x = {st['x']}, y = {st['y']}, biome = {_lua_str(st['biome'])} }}," for st in ex["void_sites"]]
        lua.append("\t},")
    if ex.get("sites"):
        lua.append("\t-- wild arena: world-space CENTRES where it fits inside one biome (" + ", ".join(ex.get("site_biomes", [])) + ")")
        lua.append("\tsites = {")
        lua += [f"\t\t{{ x = {st['x']}, y = {st['y']}, biome = {_lua_str(st['biome'])} }}," for st in ex["sites"]]
        lua.append("\t},")
    lua.append("}")
    (out / "arena.lua").write_text("\n".join(lua) + "\n", encoding="utf-8")
    return out

def write_back_fill(arena: Arena, out: Path, rt: dict, tiles: list[dict], tile_base: str) -> None:
    """back_fill.lua (CR-047): which pixels of which back-wall tile the mod paints with the game's own picture at
    start-up (files/scripts/arena/back_fill.lua, ModImage API: mod init only). Spans are tile pixels; the picture is
    tiled from the stamped area's top-left corner. Removed again when the arena has no game_texture."""
    path = out / "back_fill.lua"
    bf = arena.extra.get("back_fill")
    if not bf:
        if path.exists():
            path.unlink()
        return
    bx, by = rt["pad"]
    mask = Image.new("L", (rt["W"], rt["H"]), 0)
    d = ImageDraw.Draw(mask)
    for y, x0, x1 in bf["spans"]:
        d.line([(x0 + bx, y + by), (x1 + bx, y + by)], fill=255)
    lines = [
        f"-- GENERATED by tools/arena ({arena.source_file or arena.id}). Regenerate instead of editing.",
        "-- At mod start files/scripts/arena/back_fill.lua paints the game's own picture `file` (read from the player's",
        "-- game files; nothing of it is in the mod) into these back-wall tiles, over our procedural back wall.",
        "-- spans = { row, first x, last x, ... } in tile pixels; the picture is tiled from the stamped area's corner.",
        "return {",
        f"\tfile = {_lua_str(bf['file'])}, w = {bf['w']}, h = {bf['h']},",
        "\ttiles = {",
    ]
    total = 0
    for t in tiles:
        if not t.get("background"):
            continue
        spans = mask_spans(mask.crop((t["x"], t["y"], t["x"] + t["w"], t["y"] + t["h"])))
        if not spans:
            continue
        total += sum(s[2] - s[1] + 1 for s in spans)
        flat = ", ".join(f"{y}, {x0}, {x1}" for y, x0, x1 in spans)
        lines.append(f"\t\t{{ file = {_lua_str(tile_base + t['background'])}, x = {t['x']}, y = {t['y']},")
        lines.append(f"\t\t  spans = {{ {flat} }} }},")
    lines += ["\t},", f"\tpixels = {total},", "}"]
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


_TEXTURES: dict[str, Image.Image | None] = {}


def _texture(path: str | None) -> Image.Image | None:
    """Material texture from the local extracted game data (previews only - previews are gitignored)."""
    if not path:
        return None
    if path not in _TEXTURES:
        f = PROJECT_ROOT / "vendor" / "noita-data" / path
        try:
            _TEXTURES[path] = Image.open(f).convert("RGB") if f.is_file() else None
        except OSError:
            _TEXTURES[path] = None
    return _TEXTURES[path]


def preview_look(arena: Arena, pal: Palette) -> Image.Image:
    """Approximate in-game look: material textures tiled in arena space, the back wall behind air, hatching for
    'keep existing terrain' (wild arenas)."""
    img = arena.image
    w, h = img.size
    src = img.load()
    out = Image.new("RGB", (w, h))
    o = out.load()
    bd = arena.extra.get("backdrop")
    tiled = None
    if bd:
        tex = _texture(bd["file"])                     # the game's own background, tiled (local preview only)
        if tex is not None:
            tiled = Image.new("RGB", (w, h))
            for ty in range(0, h, tex.size[1]):
                for tx in range(0, w, tex.size[0]):
                    tiled.paste(tex, (tx, ty))
    bg = None
    if arena.background is not None:
        # our own back wall in front of the backdrop (a back wall with a region is transparent outside it)
        under = tiled if tiled is not None else Image.new("RGB", (w, h), (24, 22, 32))
        bg = Image.alpha_composite(under.convert("RGBA"), arena.background.convert("RGBA")).convert("RGB").load()
    elif tiled is not None:
        bg = tiled.load()
    tex_by_rgb: dict[tuple, Image.Image | None] = {}
    for count_rgb in img.getcolors(maxcolors=w * h + 1) or []:
        rgb = tuple(count_rgb[1][:3])
        m = pal.by_rgb.get(rgb)
        t = _texture(m.get("texture")) if m else None
        tex_by_rgb[rgb] = t
    tex_px = {rgb: (t.load(), t.size) for rgb, t in tex_by_rgb.items() if t is not None}
    for y in range(h):
        for x in range(w):
            p = tuple(src[x, y][:3])
            if p == AIR_RGB:
                o[x, y] = bg[x, y] if bg is not None else (24, 22, 32)
            elif p == KEEP_RGB:
                o[x, y] = (58, 62, 48) if (x + y) % 6 < 2 else (36, 38, 32)
            elif p in tex_px:
                tp, (tw, th) = tex_px[p]
                o[x, y] = tp[x % tw, y % th]
            else:
                o[x, y] = pal.look(p)
    bf = arena.extra.get("back_fill")
    tex = _texture(bf["file"]) if bf else None
    if tex is not None:
        # the game's own picture the mod paints into the back wall at start-up (same tiling as in game)
        bx, by = _pad_for(arena)
        tp, (tw, th) = tex.load(), tex.size
        for y, x0, x1 in bf["spans"]:
            for x in range(x0, x1 + 1):
                if tuple(src[x, y][:3]) == AIR_RGB:
                    o[x, y] = tp[(x + bx) % tw, (y + by) % th]
    return out


def render_preview(arena: Arena, pal: Palette, path: Path | None = None) -> Path:
    img = arena.image
    w, h = img.size
    scale = 3 if w <= 440 else 2
    look = preview_look(arena, pal)
    big = look.resize((w * scale, h * scale), Image.NEAREST)
    d = ImageDraw.Draw(big)
    for dec in arena.extra.get("decor", []):
        cx, cy = dec["x"] * scale, dec["y"] * scale
        ln = 8 if "short" in dec["file"] else (22 if "long" in dec["file"] else 14)
        d.line([cx, cy, cx + 2, cy + ln * scale], fill=(90, 200, 90), width=2)
    for lx, ly in arena.extra.get("lights", []):
        d.ellipse([lx * scale - 4, ly * scale - 4, lx * scale + 4, ly * scale + 4], outline=(255, 220, 120), width=2)
    for q in arena.extra.get("props", []):
        qx, qy = q["x"] * scale, (q["y"] + 6) * scale
        col = (255, 80, 60) if ("explosive" in q["file"] or "propane" in q["file"] or "seamine" in q["file"]
                                or "pressure" in q["file"]) else (255, 170, 60)
        d.rectangle([qx - 6, qy - 12, qx + 6, qy], outline=col, width=2)
    if arena.extra.get("spectator"):
        sx, sy = arena.extra["spectator"]
        d.rectangle([(sx - 4) * scale, (sy - 17) * scale, (sx + 4) * scale, sy * scale], outline=(80, 220, 255), width=2)
    for t in arena.extra.get("turrets", []):                 # red X with a box = turret (feet on its platform)
        tx, ty = t["x"] * scale, t["y"] * scale
        d.rectangle([tx - 11 * scale, ty - 14 * scale, tx + 11 * scale, ty], outline=(255, 40, 40), width=3)
        d.line([tx - 11 * scale, ty - 14 * scale, tx + 11 * scale, ty], fill=(255, 40, 40), width=2)
        d.line([tx - 11 * scale, ty, tx + 11 * scale, ty - 14 * scale], fill=(255, 40, 40), width=2)
    for f in arena.extra.get("fountains", []):              # green rain under the nozzle = heal fountain
        fx, fy = f["x"], f["y"]
        bottom = fy
        while bottom + 1 < h and img.getpixel((fx, bottom + 1)) == AIR_RGB:
            bottom += 1
        for k, dx in enumerate((-12, -6, 0, 6, 12)):
            for yy in range(fy + 2 + k * 3, bottom, 9):
                spread = (yy - fy) / max(1, bottom - fy)
                xx = fx + dx * (0.3 + spread)
                d.line([xx * scale, yy * scale, xx * scale, (yy + 4) * scale], fill=(120, 255, 110), width=2)
        d.ellipse([(fx - 4) * scale, (fy - 4) * scale, (fx + 4) * scale, (fy + 4) * scale], outline=(120, 255, 110), width=2)
    for q in arena.extra.get("saws", []):                    # a grey toothed ring = saw spawner
        qx, qy = q["x"] * scale, q["y"] * scale
        d.ellipse([qx - 9 * scale, qy - 9 * scale, qx + 9 * scale, qy + 9 * scale], outline=(200, 200, 210), width=3)
        for k in range(8):
            a = k * math.pi / 4
            d.line([qx + math.cos(a) * 9 * scale, qy + math.sin(a) * 9 * scale,
                    qx + math.cos(a) * 13 * scale, qy + math.sin(a) * 13 * scale], fill=(200, 200, 210), width=2)
    purple = (200, 90, 255)
    for s in arena.extra.get("streams", []):                 # purple arrow = liquid inflow; dashed = its flood level
        sx, sy = s["x"] * scale, s["y"] * scale
        sp = math.hypot(s.get("vx", 0), s.get("vy", 0)) or 1.0
        ux, uy = s.get("vx", 0) / sp, s.get("vy", 0) / sp
        ex_, ey_ = sx + ux * 40 * scale, sy + uy * 40 * scale
        d.line([sx, sy, ex_, ey_], fill=purple, width=3)
        for side in (-1, 1):
            d.line([ex_, ey_, ex_ - (ux * 9 - side * uy * 6) * scale, ey_ - (uy * 9 + side * ux * 6) * scale],
                   fill=purple, width=3)
        if "fill" in s:
            lv = s["fill"]["level"]
            for x0 in range(MIN_BORDER, w - MIN_BORDER, 12):
                if img.getpixel((x0, lv)) == AIR_RGB:
                    d.line([x0 * scale, lv * scale, (x0 + 6) * scale, lv * scale], fill=purple, width=2)
    for q in arena.extra.get("seamines", []):                # dark red ball on a grey chain = hanging sea mine
        qx, qy = q["x"], q["y"]
        top = qy - 8
        while top > 0 and qy - 8 - top <= 190 and img.getpixel((qx - 1, top)) == AIR_RGB:
            top -= 1
        d.line([(qx - 1) * scale, (top + 1) * scale, (qx - 1) * scale, (qy - 6) * scale], fill=(170, 170, 180), width=2)
        d.ellipse([(qx - 6) * scale, (qy - 6) * scale, (qx + 6) * scale, (qy + 6) * scale], outline=(170, 20, 20),
                  width=3)
    orb_colours = {"acid": (150, 255, 60), "lava": (255, 150, 40)}
    for o in arena.extra.get("orbs", []):
        rr = (o["r"] + o.get("t", 2) + 4) * scale
        ox, oy = o["x"] * scale + scale // 2, o["y"] * scale + scale // 2
        d.ellipse([ox - rr, oy - rr, ox + rr, oy + rr], outline=orb_colours.get(o["liquid"], (230, 230, 230)), width=1)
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
    legend = f"{arena.name} ({arena.id})  {w}x{h}px  spawns:{len(arena.spawns)}  grey box = 1 screen  magenta = spawn"
    if arena.extra.get("decor"):
        legend += "  green = vines"
    if arena.extra.get("lights"):
        legend += "  yellow = lamps"
    if arena.extra.get("props"):
        legend += "  red/orange boxes = props"
    if arena.extra.get("orbs"):
        legend += f"  rings = {len(arena.extra['orbs'])} hazard orbs"
    if arena.extra.get("turrets"):
        legend += f"  red X = turret"
    if arena.extra.get("fountains"):
        legend += f"  green rain = heal fountain"
    if arena.extra.get("saws"):
        legend += f"  grey saw = disc spawner"
    if arena.extra.get("streams"):
        legend += f"  purple arrow = inflow (dashed: flood level)"
    if arena.extra.get("seamines"):
        legend += f"  red ring = hanging sea mine"
    pad = arena.extra.get("pad", list(PAD_DEFAULT))
    if pad and pad[0]:
        legend += f"  + {pad[0]}/{pad[1]} px solid border in game"
    if arena.kind == "wild":
        legend += f"  hatched = the game's own terrain ({len(arena.extra.get('sites', []))} sites)  cyan = spectators"
    ImageDraw.Draw(canvas).text((6, big.height + 4), legend, fill=(220, 220, 230), font=font)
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
    update_settings_arena_list(ids)
    return path


SETTINGS_LUA = PROJECT_ROOT / "mods" / MOD_ID / "settings.lua"
ARENA_LIST_BEGIN, ARENA_LIST_END = "-- BEGIN GENERATED ARENA LIST", "-- END GENERATED ARENA LIST"


def update_settings_arena_list(ids: list[str]) -> bool:
    """settings.lua can't load mod files, so the Map picker (Mod Settings > Test shortcuts) carries its own copy of the
    arena list - {id, name}, sorted by name - between the two marker lines. Returns False if the block is missing."""
    if not SETTINGS_LUA.is_file():
        return False
    text = SETTINGS_LUA.read_text(encoding="utf-8")
    a, b = text.find(ARENA_LIST_BEGIN), text.find(ARENA_LIST_END)
    if a < 0 or b < a:
        print(f"warning: {SETTINGS_LUA.name} has no generated arena list block - the Map picker was not updated")
        return False
    entries = []
    for i in ids:
        meta_file = ARENAS_DIR / i / "arena.json"
        name = json.loads(meta_file.read_text(encoding="utf-8")).get("name", i) if meta_file.is_file() else i
        entries.append((str(name), i))
    entries.sort(key=lambda e: e[0].lower())
    block = ("local ARENA_CHOICES = {\n\t{ \"random\", \"Random (arena pool)\" },\n"
             + "".join(f"\t{{ {_lua_str(i)}, {_lua_str(name)} }},\n" for name, i in entries) + "}\n")
    head_end = text.find("\n", a) + 1                     # the BEGIN line itself stays
    new = text[:head_end] + block + text[b:]
    if new != text:
        SETTINGS_LUA.write_text(new, encoding="utf-8")
    return True


EXTRA_KEYS = ("notes", "kind", "edge_textures", "decor", "spectator", "sites", "site_biomes", "background_style",
              "build_stats", "lights", "pad", "backdrop", "props", "void_sites", "orbs", "turrets", "fountains",
              "saws", "streams", "seamines", "polymorph", "back_fill", "back_frames")


def load_built_arena(arena_dir: Path) -> Arena:
    meta = json.loads((arena_dir / "arena.json").read_text(encoding="utf-8"))
    img = Image.open(arena_dir / "materials.png").convert("RGB")
    bg_file = arena_dir / "background.png"
    background = Image.open(bg_file).convert("RGBA") if bg_file.is_file() else None
    return Arena(id=meta["id"], name=meta["name"], image=img, spawns=[tuple(s) for s in meta["spawns"]],
                 author=meta.get("author", ""), description=meta.get("description", ""), tags=meta.get("tags", []),
                 players=(meta.get("players_min", 2), meta.get("players_max", 4)), source=meta.get("source", ""),
                 source_file=meta.get("source_file", ""), extra={k: meta[k] for k in EXTRA_KEYS if k in meta},
                 background=background)
