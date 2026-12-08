"""Check every built arena's spawn points and hazard orbs exactly as the game will stamp them.

  .venv\\Scripts\\python tools\\arena\\check_spawns.py [arena ids...]

For each arena in mods/noita_kilpakentta/files/arenas this rebuilds the stamped area from the very tiles the game
stamps (arena.lua `tiles`) and checks every spawn point - players and the sparring enemies use the same points:
  * inside the playable rect (`play`), not in the solid border;
  * a 9 x 20 px open box above the feet (room for a player or a Hiisi);
  * a floor within 8 px below the feet (solid, or a liquid surface);
  * the enemy spawn height (feet - 7) is open as well.
and every hazard orb (arena.lua `orbs`, the positions the mod's orb watcher probes):
  * its liquid and its glass ring (nk_orb_glass) are where the watcher expects them, in the stamped tiles;
  * the ring is closed (no liquid pixel touches anything but liquid or glass, diagonals included);
  * inside the playable rect.
Material colours come from vendor/palette/materials.json (black = keep, i.e. nothing is stamped there: open space in
designed arenas). Wild arenas are skipped: their ground is the biome's own, generated at runtime.
Exit code 1 if any spawn or orb fails.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from noita_paths import MOD_DIR, PROJECT_ROOT  # noqa: E402
sys.path.insert(0, str(HERE))
import reach  # noqa: E402
from arenalib import load_palette  # noqa: E402

ARENAS = MOD_DIR / "files" / "arenas"
KEEP = (0, 0, 0)
BOX_W, BOX_H, FLOOR_SEARCH = 9, 20, 8


def material_rgb(name: str) -> tuple[int, int, int]:
    rgb = MATS[name]["rgb"]
    return int(rgb[-6:-4], 16), int(rgb[-4:-2], 16), int(rgb[-2:], 16)


MATS = json.loads((PROJECT_ROOT / "vendor" / "palette" / "materials.json").read_text(encoding="utf-8"))["materials"]
PAL = load_palette()


def orb_cells(cx: int, cy: int, r: int, t: int):
    """same geometry as tools/arena/arenalib.orb_cells and the mod's probes (scripts/arena/orbs.lua)"""
    big = r + t
    liquid, glass = [], []
    for y in range(cy - big - 1, cy + big + 2):
        for x in range(cx - big - 1, cx + big + 2):
            d2 = (x - cx) ** 2 + (y - cy) ** 2
            if d2 <= (r + 0.5) ** 2:
                liquid.append((x, y))
            elif d2 <= (big + 0.5) ** 2:
                glass.append((x, y))
    return liquid, glass


def solid_colours() -> tuple[set, set]:
    """(solid rgb set, liquid rgb set) from the material palette"""
    mats = MATS
    solid, liquid = set(), set()
    for m in mats.values():
        rgb = m.get("rgb")
        if not rgb:
            continue
        c = (int(rgb[-6:-4], 16), int(rgb[-4:-2], 16), int(rgb[-2:], 16))
        tags = m.get("tags") or ""
        if m.get("cell_type") == "solid" or "[static]" in tags or "[solid]" in tags or "[sand_ground]" in tags:
            solid.add(c)
        elif "[liquid]" in tags:
            liquid.add(c)
    return solid, liquid


def lua_table(text: str, key: str) -> str:
    """the {...} after `key = ` (balanced braces)"""
    m = re.search(r"\b" + key + r"\s*=\s*\{", text)
    if not m:
        return ""
    i, depth = m.end() - 1, 0
    for j in range(i, len(text)):
        if text[j] == "{":
            depth += 1
        elif text[j] == "}":
            depth -= 1
            if depth == 0:
                return text[i:j + 1]
    return ""


def points(block: str) -> list[tuple[int, int]]:
    return [(int(x), int(y)) for x, y in re.findall(r"x\s*=\s*(-?\d+)\s*,\s*y\s*=\s*(-?\d+)", block)]


def reach_check(name: str, img: Image.Image, spawns: list[tuple[int, int]], wild: bool) -> tuple[list[str], list[str]]:
    """(problems, notes): every spawn must reach every other one without digging (reach.py, CR-044). A passage only
    the bare player box fits through is a note (a little fallen powder can close it), not a problem."""
    res = reach.check(img, PAL, spawns, wild, reach.PLAYER_BOX)
    found = reach.problems(name, spawns, res, "player-sized box")
    notes = []
    if not found:
        roomy = reach.check(img, PAL, spawns, wild, reach.ROOMY_BOX)
        notes = [p.replace("can't reach", "reaches") .replace(" without digging", " only through a squeeze")
                 for p in reach.problems(name, spawns, roomy, "7x12 box") if "no room" not in p]
    return found, notes


def check_arena(folder: Path, solid: set, liquid: set) -> list[str]:
    text = (folder / "arena.lua").read_text(encoding="utf-8")
    wild = re.search(r'kind\s*=\s*"wild"', text) is not None
    w = int(re.search(r"width\s*=\s*(\d+)", text).group(1))
    h = int(re.search(r"height\s*=\s*(\d+)", text).group(1))
    play = re.search(r"play\s*=\s*\{\s*x\s*=\s*(\d+),\s*y\s*=\s*(\d+),\s*w\s*=\s*(\d+),\s*h\s*=\s*(\d+)", text)
    px, py, pw, ph = (int(v) for v in play.groups()) if play else (0, 0, w, h)
    img = Image.new("RGB", (w, h), KEEP)
    tiles = re.findall(r'x\s*=\s*(\d+)\s*,\s*y\s*=\s*(\d+)\s*,\s*materials\s*=\s*"([^"]+)"', lua_table(text, "tiles"))
    if not tiles:
        return [f"{folder.name}: no tiles found in arena.lua"], 0, [], wild
    for x, y, path in tiles:
        img.paste(Image.open(PROJECT_ROOT / path).convert("RGB"), (int(x), int(y)))
    pix = img.load()

    def is_solid(x, y):
        return not (0 <= x < w and 0 <= y < h) or pix[x, y] in solid

    def is_floor(x, y):
        return not (0 <= x < w and 0 <= y < h) or pix[x, y] in solid or pix[x, y] in liquid

    spawns = points(lua_table(text, "spawns"))
    problems, notes = reach_check(folder.name, img, spawns, wild)
    if wild:        # the rest is the game's own ground at runtime: only the carved way between the spawns is ours
        return problems, 0, notes, wild
    for i, (sx, sy) in enumerate(spawns, 1):
        where = f"{folder.name} spawn #{i} ({sx},{sy})"
        if not (px <= sx < px + pw and py <= sy < py + ph):
            problems.append(f"{where}: outside the playable rect")
        blocked = [(x, y) for y in range(sy - BOX_H + 1, sy + 1) for x in range(sx - BOX_W // 2, sx + BOX_W // 2 + 1)
                   if is_solid(x, y)]
        if blocked:
            problems.append(f"{where}: {len(blocked)} solid px in the {BOX_W}x{BOX_H} box above the feet")
        if not any(is_floor(sx, sy + d) for d in range(1, FLOOR_SEARCH + 1)):
            problems.append(f"{where}: no floor within {FLOOR_SEARCH} px below the feet")
        if is_solid(sx, sy - 7):
            problems.append(f"{where}: the enemy spawn height (feet - 7) is inside terrain")
    orb_block = lua_table(text, "orbs")
    orbs = re.findall(r'x\s*=\s*(\d+)\s*,\s*y\s*=\s*(\d+)\s*,\s*r\s*=\s*(\d+)\s*,\s*t\s*=\s*(\d+)\s*,\s*liquid\s*=\s*"(\w+)"',
                      orb_block)
    if orb_block and not orbs:
        problems.append(f"{folder.name}: an orbs table this checker can't read")
    glass_rgb = material_rgb("nk_orb_glass") if orbs else None
    for i, (ox, oy, r, t, liquid) in enumerate(orbs, 1):
        ox, oy, r, t = int(ox), int(oy), int(r), int(t)
        where = f"{folder.name} orb #{i} ({ox},{oy} {liquid})"
        big = r + t
        if not (px <= ox - big and ox + big < px + pw and py <= oy - big and oy + big < py + ph):
            problems.append(f"{where}: not inside the playable rect")
        liq_rgb = material_rgb(liquid)
        liquid_px, glass_px = orb_cells(ox, oy, r, t)
        wrong = sum(pix[x, y] != liq_rgb for x, y in liquid_px if 0 <= x < w and 0 <= y < h) \
            + sum(pix[x, y] != glass_rgb for x, y in glass_px if 0 <= x < w and 0 <= y < h)
        if wrong:
            problems.append(f"{where}: {wrong} px differ from what the orb watcher expects")
        cells = set(liquid_px) | set(glass_px)
        if any((x + dx, y + dy) not in cells for x, y in liquid_px for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
            problems.append(f"{where}: the glass ring is not closed")
    return problems, len(orbs), notes, wild


def main() -> int:
    solid, liquid = solid_colours()
    ids = sys.argv[1:]
    folders = [ARENAS / i for i in ids] if ids else sorted(p.parent for p in ARENAS.glob("*/arena.lua"))
    checked, problems, orb_total, all_notes = 0, [], 0, []
    for f in folders:
        found, n_orbs, notes, wild = check_arena(f, solid, liquid)
        problems += found
        all_notes += notes
        checked += 1
        orb_total += n_orbs
        print(f"[{'OK' if not found else 'FAIL'}] {f.name}" + (f"  ({n_orbs} orbs)" if n_orbs else "")
              + ("  (wild: only the carved way between the spawns)" if wild else ""))
    for p in problems:
        print("  - " + p)
    for n in all_notes:
        print("  note: " + n)
    print(f"{checked} arenas checked ({orb_total} hazard orbs), {len(problems)} problems, {len(all_notes)} notes")
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
