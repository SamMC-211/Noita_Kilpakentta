"""Layout of the Noita Kilpakentta arena world (Phase 2b, decisions D29/D37). Shared by build_world.py and the arena
tools (wild-arena sites in the arena world).

The biome map keeps the vanilla size (70 x 48 cells of 512 px; cell (35, 14) is world (0, 0)). Every cell is our
empty `nk_void` biome except a few WILD ZONES: rectangles of real vanilla biomes where the game generates its own
terrain, plants and structures, used by wild arenas so they load close to the lobby. The lobby (the game's own Holy
Mountain, loaded by path at runtime) sits at the player start.
"""
from __future__ import annotations

MAP_W, MAP_H = 70, 48
CELL = 512
ORIGIN_CX, ORIGIN_CY = 35, 14

VOID_BIOME_FILE = "mods/noita_kilpakentta/files/world/biomes/nk_void.xml"
VOID_COLOR = "ff1b0e2f"            # unique biome colour (checked against _biomes_all.xml by build_world.py)

# Wild zones: (vanilla biome file stem, cell x, cell y, width cells, height cells). 3 x 2 cells = 1536 x 1024 px,
# room for one padded wild arena (1344 x 800) with a margin. They hang far below the lobby with void around them.
ZONES = [
    ("coalmine", 21, 18, 3, 2),
    ("excavationsite", 25, 18, 3, 2),
    ("snowcave", 29, 18, 3, 2),
    ("rainforest", 40, 18, 3, 2),
    ("vault", 44, 18, 3, 2),
    ("crypt", 48, 18, 3, 2),
    ("fungicave", 52, 18, 3, 2),
]

# The lobby: the game's own Holy Mountain, all three of its cells side by side exactly as the vanilla temple biomes
# place them (temple_altar_left / temple_altar / temple_altar_right): a 300 px top piece with its 282 px hall 300 px
# below. TEMPLE_X/Y = world position of the LEFT cell's top-left corner, so the middle cell spans x -256..256.
TEMPLE_X, TEMPLE_Y = -768, -340
TEMPLE_W, TEMPLE_H = 1536, 582
HALL_DY = 300
TEMPLE_CELLS = [  # (x, top piece, hall piece, hall visual, hall background) - files in data/biome_impl/temple/
    (0, "altar_top.png", "altar_left.png", "altar_left_visual.png", "altar_left_background.png"),
    (512, "altar_top.png", "altar.png", "altar_visual.png", "altar_background.png"),
    (1024, "altar_top.png", "altar_right.png", "altar_right_visual.png", "altar_right_background.png"),
]
SPAWN_CELL = 1                      # players arrive in the middle cell (the shop hall)
# The room = every open pixel reachable from the spawn floor left of SEAL_RIGHT_X and above SEAL_BOTTOM_Y. Everything
# else that is open inside the temple rectangle becomes unbreakable temple brick: the right piece's exit shaft (user
# 2026-12-02: "block off the exit shaft on the right hand side"), the open strip under the halls, the top basins.
SEAL_RIGHT_X = 1192
SEAL_BOTTOM_Y = 552
LOBBY_PAD_X, LOBBY_PAD_Y = 256, 224   # unbreakable temple brick around the whole temple (the void never shows)


def cell_to_world(cx: int, cy: int) -> tuple[int, int]:
    return (cx - ORIGIN_CX) * CELL, (cy - ORIGIN_CY) * CELL
