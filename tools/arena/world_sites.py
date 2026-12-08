"""Find places in the normal Noita world where a "wild" arena fits inside one kind of biome.

A wild arena is a frame (unbreakable border + spawn pods + spectator box) stamped around terrain the game generated
itself, so the fight happens in real Mines / Jungle / Snowy Depths terrain with its plants, props and structures.
This module reads the vanilla biome map (vendor/noita-data/data/biome_impl/biome_map.png + data/biome/_biomes_all.xml)
at BUILD time and outputs only world coordinates; no game data ends up in the mod.

World layout: the biome map is 70 x 48 cells of 512 px; cell (cx, cy) covers world x = (cx - 35) * 512 ..,
y = (cy - 14) * 512 .. (the player starts at cell (35, 13), world ~ (227, -85)).
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from noita_paths import PROJECT_ROOT  # noqa: E402

DATA = PROJECT_ROOT / "vendor" / "noita-data" / "data"
CELL = 512
ORIGIN_CX, ORIGIN_CY = 35, 14

# Biome groups usable in specs ("sites": {"biomes": ["@mines", "rainforest"]}). Names = data/biome/<name>.xml.
GROUPS = {
    "@mines": ["coalmine", "coalmine_alt", "excavationsite"],
    "@jungle": ["rainforest", "rainforest_open", "rainforest_dark", "fungiforest"],
    "@frost": ["snowcave", "winter_caves"],
    "@surface": ["hills", "desert", "winter"],
    "@deep": ["vault", "crypt", "fungicave", "sandcave", "wandcave"],
}


def load_biome_grid() -> list[list[str]]:
    xml = (DATA / "biome" / "_biomes_all.xml").read_text(encoding="utf-8", errors="replace")
    colour_to_name: dict[str, str] = {}
    for tag in re.finditer(r"<Biome\b[^>]*>", xml):
        attrs = dict(re.findall(r'(\w+)="([^"]*)"', tag.group(0)))
        if "color" in attrs and "biome_filename" in attrs:
            name = Path(attrs["biome_filename"]).stem
            colour_to_name[attrs["color"].lower()[-6:]] = name
    img = Image.open(DATA / "biome_impl" / "biome_map.png").convert("RGB")
    w, h = img.size
    px = img.load()
    return [[colour_to_name.get("%02x%02x%02x" % px[x, y], "?") for x in range(w)] for y in range(h)]


def expand(biomes: list[str]) -> set[str]:
    out: set[str] = set()
    for b in biomes:
        out.update(GROUPS.get(b, [b]))
    return out


# Surface biomes are mostly open sky: keep their sites around ground level (world y ~ 0) so the frame holds ground.
Y_WINDOWS = {"hills": (-260, 260), "desert": (-260, 260), "winter": (-260, 260)}


def arena_world_grid() -> list[list[str]]:
    """The ARENA world's biome grid (tools/world/world_layout.py): nk_void everywhere + the wild zones."""
    sys.path.insert(0, str(HERE.parent / "world"))
    import world_layout as WL
    grid = [["nk_void"] * WL.MAP_W for _ in range(WL.MAP_H)]
    for stem, cx, cy, w, h in WL.ZONES:
        for y in range(cy, cy + h):
            for x in range(cx, cx + w):
                grid[y][x] = stem
    return grid


def find_sites(biomes: list[str], arena_w: int, arena_h: int, max_sites: int = 24, min_distance: int = 1100,
               margin: int = 96, step: int = 64, exclude_near_start: int = 900, grid=None) -> list[dict]:
    """World-space centres where an arena_w x arena_h rectangle (+margin) lies entirely in the given biomes.
    grid: biome names per map cell (default: the vanilla world; arena_world_grid() for the arena world, where only
    some of the biomes exist - the missing ones are simply skipped)."""
    arena_world = grid is not None
    if grid is None:
        if not (DATA / "biome_impl" / "biome_map.png").is_file():
            raise ValueError("wild arenas need the extracted game data (run tools\\wak\\wak_extract.py)")
        grid = load_biome_grid()
    gh, gw = len(grid), len(grid[0])
    allowed = expand(biomes)
    unknown = allowed - {n for row in grid for n in row}
    if unknown and arena_world:
        allowed -= unknown
        if not allowed:
            return []
    elif unknown:
        raise ValueError(f"biome(s) not on the world map: {sorted(unknown)}")
    x_min, x_max = (0 - ORIGIN_CX) * CELL, (gw - ORIGIN_CX) * CELL
    y_min, y_max = (0 - ORIGIN_CY) * CELL, (gh - ORIGIN_CY) * CELL
    hw, hh = arena_w / 2 + margin, arena_h / 2 + margin

    def biome_at(wx: float, wy: float) -> str:
        cx, cy = int(wx // CELL) + ORIGIN_CX, int(wy // CELL) + ORIGIN_CY
        if 0 <= cx < gw and 0 <= cy < gh:
            return grid[cy][cx]
        return "?"

    cands = []
    y = y_min + hh
    while y < y_max - hh:
        x = x_min + hw
        while x < x_max - hw:
            corners = [(x - hw, y - hh), (x + hw - 1, y - hh), (x - hw, y + hh - 1), (x + hw - 1, y + hh - 1), (x, y)]
            names = {biome_at(cx, cy) for cx, cy in corners}
            # also sample the edges every half cell so a thin foreign biome can't hide between the corners
            sx = x - hw
            while sx < x + hw:
                names.add(biome_at(sx, y - hh))
                names.add(biome_at(sx, y + hh - 1))
                sx += CELL / 2
            sy = y - hh
            while sy < y + hh:
                names.add(biome_at(x - hw, sy))
                names.add(biome_at(x + hw - 1, sy))
                sy += CELL / 2
            name = next(iter(names))
            win = Y_WINDOWS.get(name)
            if len(names) == 1 and name in allowed and (abs(x) + abs(y)) > exclude_near_start                     and (win is None or win[0] <= y <= win[1]):
                cands.append((int(x), int(y), name))
            x += step
        y += step
    # spread out: prefer the most central candidate of each area, then farthest-point
    cands.sort(key=lambda c: (abs(c[0]) + abs(c[1])))
    chosen: list[tuple[int, int, str]] = []
    for c in cands:
        if all((c[0] - s[0]) ** 2 + (c[1] - s[1]) ** 2 >= min_distance ** 2 for s in chosen):
            chosen.append(c)
        if len(chosen) >= max_sites:
            break
    return [{"x": x, "y": y, "biome": b} for x, y, b in chosen]


if __name__ == "__main__":
    for group in GROUPS:
        sites = find_sites([group], 768, 448)
        print(group, len(sites), sites[:4])
