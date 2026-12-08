"""Build the arena world's generated files (Phase 2b). Run after changing tools/world/world_layout.py:

  .venv\\Scripts\\python tools\\world\\build_world.py

Writes into mods/noita_kilpakentta/files/world/:
  biome_map.png      70 x 48 biome map: nk_void everywhere + the wild zones (vanilla biome colours as keys)
  world.lua          zones (world rects + biome), void colour, and the lobby: the vanilla temple pieces to load (by
                     path), the seal + ring pieces, player spawns, statue spots, pool rectangles, lamp spots - all
                     measured from the vanilla temple images at BUILD time
  lobby/seal_*.png   unbreakable temple brick (our nk_temple_wall) on every open pixel of the temple rectangle that is
                     NOT the room: the right piece's exit shaft, the open strip under the halls, the top basins.
                     Black = keep, so the room and the vanilla brick are untouched. Only our material colour in
                     shapes derived from the layout - no vanilla pixels.
  lobby/ring_*.png   unbreakable temple brick AROUND the temple rectangle (pieces of at most 512 px)
  lobby/room_*.png   explicit air on exactly the room's pixels (black = keep elsewhere): every rebuild clears the
                     room - spilled liquids, rubble, and in an older save the dark-rock border of the previous layout.
                     Room, seal and the vanilla cells never write the same pixel, so their load order doesn't matter.
and files/magic_numbers/arena_world.xml (BIOME_MAP + the player start inside the temple hall).
The vanilla temple itself is never copied: the mod loads data/biome_impl/temple/* by path at runtime.
A preview of the assembled lobby (vanilla visuals included, so it stays local) goes to arenas_src/previews/lobby.png.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE))
from noita_paths import MOD_DIR, PROJECT_ROOT  # noqa: E402
import world_layout as L  # noqa: E402

DATA = PROJECT_ROOT / "vendor" / "noita-data" / "data"
TEMPLE_DIR = DATA / "biome_impl" / "temple"
OUT = MOD_DIR / "files" / "world"
PREVIEW = PROJECT_ROOT / "arenas_src" / "previews" / "lobby.png"
AIR = (0, 0, 0x42)
WATER = (0x2F, 0x55, 0x4C)
KEEP = (0, 0, 0)
GAME_PATH = "data/biome_impl/temple/"
MOD_PATH = "mods/noita_kilpakentta/files/world/lobby/"


def biome_colours() -> dict[str, str]:
    xml = (DATA / "biome" / "_biomes_all.xml").read_text(encoding="utf-8", errors="replace")
    out = {}
    for tag in re.finditer(r"<Biome\b[^>]*>", xml):
        a = dict(re.findall(r'(\w+)="([^"]*)"', tag.group(0)))
        if "color" in a and "biome_filename" in a:
            out[Path(a["biome_filename"]).stem] = a["color"].lower()
    return out


def hex_rgb(h: str) -> tuple[int, int, int]:
    h = h[-6:]
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)


def build_biome_map(colours: dict[str, str]) -> list[dict]:
    if L.VOID_COLOR.lower()[-6:] in {c[-6:] for c in colours.values()}:
        raise SystemExit(f"VOID_COLOR {L.VOID_COLOR} collides with a vanilla biome colour")
    img = Image.new("RGB", (L.MAP_W, L.MAP_H), hex_rgb(L.VOID_COLOR))
    zones = []
    for stem, cx, cy, w, h in L.ZONES:
        if stem not in colours:
            raise SystemExit(f"zone biome {stem!r} not in _biomes_all.xml")
        for y in range(cy, cy + h):
            for x in range(cx, cx + w):
                img.putpixel((x, y), hex_rgb(colours[stem]))
        wx, wy = L.cell_to_world(cx, cy)
        zones.append({"biome": stem, "x": wx, "y": wy, "w": w * L.CELL, "h": h * L.CELL})
    OUT.mkdir(parents=True, exist_ok=True)
    img.save(OUT / "biome_map.png")
    return zones


# ------------------------------------------------------------------------------------------------ the temple
def temple_material_grid() -> Image.Image:
    """The vanilla temple's material map (all three cells: top pieces + halls) as one RGB image, read locally to
    MEASURE the room (never written anywhere)."""
    grid = Image.new("RGB", (L.TEMPLE_W, L.TEMPLE_H), KEEP)
    for x, top, hall, _visual, _background in L.TEMPLE_CELLS:
        grid.paste(Image.open(TEMPLE_DIR / top).convert("RGB"), (x, 0))
        grid.paste(Image.open(TEMPLE_DIR / hall).convert("RGB"), (x, L.HALL_DY))
    return grid


def is_open(px, x, y, w, h):
    """keep pixels are the temple's rooms (air in our void), explicit air is air"""
    return 0 <= x < w and 0 <= y < h and px[x, y] in (AIR, KEEP)


def standable(px, x, y, w, h):
    """feet pixel (x, y): 9 x 20 open box above, something solid (not open, not water) right below"""
    for yy in range(y - 19, y + 1):
        for xx in range(x - 4, x + 5):
            if not is_open(px, xx, yy, w, h):
                return False
    below = px[x, y + 1] if y + 1 < h else AIR
    return below not in (AIR, KEEP, WATER)


def firm_base(px, x, y, w, h, half=7):
    """a statue needs solid ground under its whole base (not the rim of a water tank)"""
    for dx in range(-half, half + 1):
        if not (0 <= x + dx < w and y + 1 < h) or px[x + dx, y + 1] in (AIR, KEEP, WATER):
            return False
    return True


def flood(px, w, h, start, inside) -> set[tuple[int, int]]:
    """open pixels 4-connected to start, limited to the inside(x, y) predicate"""
    reach = {start}
    stack = [start]
    while stack:
        cx, cy = stack.pop()
        for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
            if (nx, ny) not in reach and inside(nx, ny) and is_open(px, nx, ny, w, h):
                reach.add((nx, ny))
                stack.append((nx, ny))
    return reach


def spread(points, n, min_d):
    """up to n points from `points`, left to right, at least min_d apart (or on clearly different floors)"""
    chosen = []
    for p in sorted(points, key=lambda q: q[0]):
        if all(abs(p[0] - c[0]) >= min_d or abs(p[1] - c[1]) > 30 for c in chosen):
            chosen.append(p)
    if len(chosen) <= n:
        return chosen
    step = len(chosen) / n
    return [chosen[int(i * step + step / 2)] for i in range(n)]


def water_pools(px, w, h, room) -> list[dict]:
    """bounding boxes of the water bodies that touch the room (the hall's tanks; the sealed basins don't count)"""
    seen: set[tuple[int, int]] = set()
    pools = []
    for y in range(L.HALL_DY, h):
        for x in range(w):
            if px[x, y] != WATER or (x, y) in seen:
                continue
            comp, stack = [], [(x, y)]
            seen.add((x, y))
            while stack:
                cx, cy = stack.pop()
                comp.append((cx, cy))
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= nx < w and L.HALL_DY <= ny < h and (nx, ny) not in seen and px[nx, ny] == WATER:
                        seen.add((nx, ny))
                        stack.append((nx, ny))
            if not any((cx, cy - 1) in room for cx, cy in comp):
                continue
            xs, ys = [p[0] for p in comp], [p[1] for p in comp]
            pools.append({"x": min(xs), "y": min(ys), "w": max(xs) - min(xs) + 1, "h": max(ys) - min(ys) + 1})
    return pools


def lobby_geometry() -> dict:
    grid = temple_material_grid()
    w, h = grid.size
    px = grid.load()
    in_room_box = lambda x, y: 0 <= x < L.SEAL_RIGHT_X and L.HALL_DY <= y < L.SEAL_BOTTOM_Y  # noqa: E731
    cands = [(x, y) for y in range(L.HALL_DY + 20, L.SEAL_BOTTOM_Y - 2) for x in range(12, L.SEAL_RIGHT_X - 12, 2)
             if standable(px, x, y, w, h)]
    if not cands:
        raise SystemExit("no standable spots found in the temple halls")
    # spawns: the longest floor of the spawn cell (the main walkway of the shop hall)
    cell_x = L.TEMPLE_CELLS[L.SPAWN_CELL][0]
    by_y: dict[int, list[int]] = {}
    for x, y in cands:
        if cell_x + 12 <= x < cell_x + 500:
            by_y.setdefault(y, []).append(x)
    main_y = max(by_y, key=lambda yy: len(by_y[yy]))
    spawns = spread([(x, main_y) for x in by_y[main_y]], 4, 40)
    # the room: everything open that is reachable from the spawn floor, left of the seal line, above the strip
    room = flood(px, w, h, (spawns[0][0], spawns[0][1] - 5), in_room_box)
    # statues: reachable floor spots near the main floor height, spread over the room, away from the spawns
    others = [p for p in cands if (p[0], p[1] - 5) in room and abs(p[1] - main_y) <= 40 and firm_base(px, *p, w, h)
              and all(abs(p[0] - s[0]) >= 36 or abs(p[1] - s[1]) > 30 for s in spawns)]
    near = [p for p in others if abs(p[0] - (cell_x + 256)) <= 420]       # within a short walk of the spawns
    statues = spread(near or others, 4, 44)
    lamps = []
    for y in range(L.HALL_DY + 12, L.SEAL_BOTTOM_Y - 12, 10):
        for x in range(12, L.SEAL_RIGHT_X - 12, 10):
            if (x, y) in room and all((x + dx, y + dy) in room for dx, dy in ((8, 0), (-8, 0), (0, 8), (0, -8))):
                if all((x - l[0]) ** 2 + (y - l[1]) ** 2 >= 110 ** 2 for l in lamps):
                    lamps.append((x, y))
    # seal: every open pixel of the temple rectangle that is not the room
    seal = [[False] * w for _ in range(h)]
    sealed = 0
    for y in range(h):
        for x in range(w):
            if px[x, y] in (AIR, KEEP) and (x, y) not in room:
                seal[y][x] = True
                sealed += 1
    xs = [p[0] for p in room]
    return {"spawns": spawns, "statues": statues, "pools": water_pools(px, w, h, room), "lamps": lamps,
            "main_floor_y": main_y, "seal": seal, "sealed": sealed, "room_px": len(room),
            "room_x": (min(xs), max(xs)), "grid": grid, "room": room}


def temple_wall_rgb() -> tuple[int, int, int]:
    path = PROJECT_ROOT / "vendor" / "palette" / "materials.json"
    mats = json.loads(path.read_text(encoding="utf-8"))["materials"]
    if "nk_temple_wall" not in mats:
        raise SystemExit("nk_temple_wall missing from vendor/palette/materials.json - run tools/arena/palette.py")
    return hex_rgb(mats["nk_temple_wall"]["rgb"])


def write_mask_tiles(prefix: str, inside, rgb: tuple[int, int, int]) -> list[dict]:
    """A mask over the temple rectangle as tiles matching the temple pieces (512 x 300 tops, 512 x 282 halls):
    `rgb` where inside(x, y), black (keep) elsewhere; empty tiles are skipped."""
    tiles = []
    for cx, _top, _hall, _v, _b in L.TEMPLE_CELLS:
        for ty, th in ((0, L.HALL_DY), (L.HALL_DY, L.TEMPLE_H - L.HALL_DY)):
            img = Image.new("RGB", (512, th), KEEP)
            ip = img.load()
            n = 0
            for y in range(th):
                for x in range(512):
                    if inside(cx + x, ty + y):
                        ip[x, y] = rgb
                        n += 1
            if n:
                name = f"{prefix}_{cx}_{ty}.png"
                img.save(OUT / "lobby" / name)
                tiles.append({"x": cx, "y": ty, "file": MOD_PATH + name})
    return tiles


def write_seal(seal: list[list[bool]], rgb: tuple[int, int, int]) -> list[dict]:
    return write_mask_tiles("seal", lambda x, y: seal[y][x], rgb)


def write_room(room: set[tuple[int, int]]) -> list[dict]:
    return write_mask_tiles("room", lambda x, y: (x, y) in room, AIR)


def ring_pieces() -> list[dict]:
    """Solid brick around the temple rectangle, cut into pieces of at most 512 px that never overlap the temple."""
    W, H, px_, py_ = L.TEMPLE_W, L.TEMPLE_H, L.LOBBY_PAD_X, L.LOBBY_PAD_Y
    pieces = []
    full_w = W + 2 * px_
    for y0 in (-py_, H):                                   # top and bottom bands, corners included
        x = -px_
        while x < W + px_:
            w = min(512, W + px_ - x)
            pieces.append({"x": x, "y": y0, "w": w, "h": py_})
            x += w
    for x0 in (-px_, W):                                   # left and right bands, temple height
        y = 0
        while y < H:
            h = min(512, H - y) if H - y <= 512 else (H + 1) // 2
            pieces.append({"x": x0, "y": y, "w": px_, "h": h})
            y += h
    assert sum(p["w"] * p["h"] for p in pieces) == full_w * (H + 2 * py_) - W * H, "ring pieces must tile exactly"
    return pieces


def write_ring(pieces: list[dict], rgb: tuple[int, int, int]) -> None:
    for size in sorted({(p["w"], p["h"]) for p in pieces}):
        Image.new("RGB", size, rgb).save(OUT / "lobby" / f"ring_{size[0]}x{size[1]}.png")
    for p in pieces:
        p["file"] = f"{MOD_PATH}ring_{p['w']}x{p['h']}.png"


def lua_points(points) -> str:
    return "{ " + ", ".join(f"{{ x = {x}, y = {y} }}" for x, y in points) + " }"


def lua_rects(rects) -> str:
    return "{ " + ", ".join(f"{{ x = {r['x']}, y = {r['y']}, w = {r['w']}, h = {r['h']} }}" for r in rects) + " }"


def write_world_lua(zones: list[dict], geo: dict, room: list[dict], seal: list[dict], ring: list[dict]) -> None:
    cells_lua = "\n".join(
        f"\t\t\t{{ x = {x}, top = \"{GAME_PATH}{top}\", top_visual = \"{GAME_PATH}altar_top_visual.png\",\n"
        f"\t\t\t  hall = \"{GAME_PATH}{hall}\", hall_visual = \"{GAME_PATH}{visual}\",\n"
        f"\t\t\t  hall_background = \"{GAME_PATH}{background}\" }},"
        for x, top, hall, visual, background in L.TEMPLE_CELLS)
    room_lua = "\n".join(f"\t\t\t{{ x = {r['x']}, y = {r['y']}, file = \"{r['file']}\" }}," for r in room)
    seal_lua = "\n".join(f"\t\t\t{{ x = {s['x']}, y = {s['y']}, file = \"{s['file']}\" }}," for s in seal)
    ring_lua = "\n".join(f"\t\t\t{{ x = {r['x']}, y = {r['y']}, file = \"{r['file']}\" }}," for r in ring)
    zones_lua = "\n".join(f"\t\t{{ biome = \"{z['biome']}\", x = {z['x']}, y = {z['y']}, w = {z['w']}, h = {z['h']} }},"
                          for z in zones)
    lua = f"""-- GENERATED by tools/world/build_world.py from tools/world/world_layout.py. Regenerate instead of editing.
-- Arena world layout (Phase 2b). Lobby positions are relative to the temple's top-left corner (temple_x, temple_y).
return {{
	void_color = "{L.VOID_COLOR}",
	biome_map_png = "mods/noita_kilpakentta/files/world/biome_map.png",
	map_w = {L.MAP_W}, map_h = {L.MAP_H}, cell = {L.CELL},
	-- real vanilla biomes embedded in the void, for wild arenas (world coordinates)
	zones = {{
{zones_lua}
	}},
	lobby = {{
		temple_x = {L.TEMPLE_X}, temple_y = {L.TEMPLE_Y}, temple_w = {L.TEMPLE_W}, temple_h = {L.TEMPLE_H},
		hall_dy = {L.HALL_DY}, pad_x = {L.LOBBY_PAD_X}, pad_y = {L.LOBBY_PAD_Y},
		-- the room's open area spans x {geo['room_x'][0]}..{geo['room_x'][1]} (the exit shaft from x {L.SEAL_RIGHT_X} on is sealed)
		room_x1 = {geo['room_x'][0]}, room_x2 = {geo['room_x'][1]},
		-- the game's own Holy Mountain, loaded by path: left end, the shop hall, the right part (as the vanilla
		-- temple_altar_left / temple_altar / temple_altar_right biomes place them)
		cells = {{
{cells_lua}
		}},
		-- explicit air on the room's pixels: a rebuild clears whatever lies in the room
		room = {{
{room_lua}
		}},
		-- unbreakable temple brick on everything open that is not the room
		seal = {{
{seal_lua}
		}},
		-- unbreakable temple brick around the temple rectangle
		ring = {{
{ring_lua}
		}},
		-- measured from the vanilla images at build time
		spawns = {lua_points(geo['spawns'])},
		statues = {lua_points(geo['statues'])},
		pools = {lua_rects(geo['pools'])},
		lamps = {lua_points(geo['lamps'])},
	}},
}}
"""
    (OUT / "world.lua").write_text(lua, encoding="utf-8")


def write_magic_numbers(geo: dict) -> None:
    sx, sy = geo["spawns"][1] if len(geo["spawns"]) > 1 else geo["spawns"][0]
    start_x, start_y = L.TEMPLE_X + sx, L.TEMPLE_Y + sy - 3
    xml = f"""<MagicNumbers
  BIOME_MAP="mods/noita_kilpakentta/files/world/biome_map.lua"
  DESIGN_PLAYER_START_POS_X="{start_x}"
  DESIGN_PLAYER_START_POS_Y="{start_y}"
  >
</MagicNumbers>
"""
    path = MOD_DIR / "files" / "magic_numbers" / "arena_world.xml"
    path.write_text(xml, encoding="utf-8")


def write_preview(geo: dict, rgb: tuple[int, int, int]) -> None:
    """Local check only (vanilla visuals inside, gitignored): temple visuals, seal and ring in our colour, the room
    tinted, spawns (green), statues (orange), lamps (yellow), pools (blue outline)."""
    from PIL import ImageDraw
    px_, py_ = L.LOBBY_PAD_X, L.LOBBY_PAD_Y
    W, H = L.TEMPLE_W + 2 * px_, L.TEMPLE_H + 2 * py_
    ours = (150, 118, 72)                                  # our brick, tinted so the seal and ring stand out
    img = Image.new("RGB", (W, H), ours)
    draw = ImageDraw.Draw(img)
    grid = geo["grid"]
    gp = grid.load()
    vis = Image.new("RGBA", grid.size, (0, 0, 0, 0))
    for x, top, hall, visual, _b in L.TEMPLE_CELLS:
        vis.alpha_composite(Image.open(TEMPLE_DIR / "altar_top_visual.png").convert("RGBA"), (x, 0))
        vis.alpha_composite(Image.open(TEMPLE_DIR / visual).convert("RGBA"), (x, L.HALL_DY))
    vp = vis.load()
    out = img.load()
    for y in range(L.TEMPLE_H):
        for x in range(L.TEMPLE_W):
            c = gp[x, y]
            if geo["seal"][y][x]:
                col = ours
            elif (x, y) in geo["room"]:
                col = (40, 34, 52)
            elif c == WATER:
                col = (40, 80, 140)
            else:
                v = vp[x, y]
                col = v[:3] if v[3] > 0 else c
            out[x + px_, y + py_] = col
    for sx, sy in geo["spawns"]:
        draw.rectangle([sx + px_ - 3, sy + py_ - 12, sx + px_ + 3, sy + py_], fill=(60, 220, 90))
    for sx, sy in geo["statues"]:
        draw.rectangle([sx + px_ - 4, sy + py_ - 20, sx + px_ + 4, sy + py_], fill=(240, 150, 40))
    for lx, ly in geo["lamps"]:
        draw.ellipse([lx + px_ - 3, ly + py_ - 3, lx + px_ + 3, ly + py_ + 3], fill=(255, 230, 90))
    for p in geo["pools"]:
        draw.rectangle([p["x"] + px_, p["y"] + py_, p["x"] + p["w"] + px_, p["y"] + p["h"] + py_], outline=(90, 170, 255))
    draw.rectangle([px_, py_, px_ + L.TEMPLE_W - 1, py_ + L.TEMPLE_H - 1], outline=(255, 255, 255))
    PREVIEW.parent.mkdir(parents=True, exist_ok=True)
    img.save(PREVIEW)


def main() -> int:
    colours = biome_colours()
    zones = build_biome_map(colours)
    geo = lobby_geometry()
    rgb = temple_wall_rgb()
    (OUT / "lobby").mkdir(parents=True, exist_ok=True)
    for old in (OUT / "lobby").glob("*.png"):
        old.unlink()
    room = write_room(geo["room"])
    seal = write_seal(geo["seal"], rgb)
    ring = ring_pieces()
    write_ring(ring, rgb)
    write_world_lua(zones, geo, room, seal, ring)
    write_magic_numbers(geo)
    write_preview(geo, rgb)
    print(f"biome map : {OUT / 'biome_map.png'}  ({len(zones)} wild zones)")
    print(f"lobby     : room {geo['room_px']} px (x {geo['room_x'][0]}..{geo['room_x'][1]}), sealed {geo['sealed']} px "
          f"in {len(seal)} tiles, room mask {len(room)} tiles, ring {len(ring)} pieces")
    print(f"            spawns {geo['spawns']}  statues {geo['statues']}")
    print(f"            pools {geo['pools']}  lamps {len(geo['lamps'])}")
    print(f"world.lua : {OUT / 'world.lua'}")
    print(f"preview   : {PREVIEW}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
