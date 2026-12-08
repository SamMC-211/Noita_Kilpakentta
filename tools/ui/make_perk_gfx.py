"""Graphics of the mod's own perks (0.3.20, files/scripts/perks/custom_perk_defs.lua) - original pixel art, drawn here.

Writes into mods/noita_kilpakentta/files/:
  ui_gfx/perk_icons/nk_comeback.png, nk_aquatic.png, nk_stillness.png,
                    nk_divine.png (0.3.24), nk_ducks.png (0.3.25), nk_reflux.png (0.3.29)   16 x 16 perk icons (HUD, perk pick, pool editor)
  particles/nk_sigil/band_01.png .. band_16.png   the Mending Sigil, cut into 16 rings from the centre outward
  entities/nk_sigil.xml                           one particle emitter per ring (perks/custom_perks.lua switches them
                                                  on one after another while the sigil is drawn)

How the sigil is drawn: the game's image-based particle emitters (ParticleEmitterComponent image_animation_file, as its
own puzzle sigils use - data/particles/image_emitters/animated_emitter.png) emit at the pixels whose red channel is set,
at the animation time given by the green channel. Every ring here is at time 0 and its emitter runs with
image_animation_speed 0 ("always emit at time 0"), so a ring keeps glowing once it is switched on; the rings come on
one after another from the centre. Radius 100 px - the game's own small sigil is 60 (user: "much of a larger radius
than the base sigil size so other players are able to see").

Usage: .venv\\Scripts\\python tools\\ui\\make_perk_gfx.py [--preview out.png]
"""
from __future__ import annotations

import argparse
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
FILES = ROOT / "mods" / "noita_kilpakentta" / "files"
R = 100                      # sigil radius (px)
BANDS = 16
SIZE = 2 * R + 3


# ------------------------------------------------------------------------------------------------ icons
def outline(img: Image.Image, color: tuple) -> Image.Image:
    """A 1 px dark outline around every opaque pixel (like the game's perk icons)."""
    w, h = img.size
    src = img.load()
    out = img.copy()
    dst = out.load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3] == 0 and any(
                    0 <= x + dx < w and 0 <= y + dy < h and src[x + dx, y + dy][3] > 0
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                dst[x, y] = color
    return out


def from_grid(rows: list[str], palette: dict) -> Image.Image:
    img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    px = img.load()
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch in palette:
                px[x, y] = palette[ch]
    return img


def icon_comeback() -> Image.Image:
    rows = [
        "................",
        "................",
        ".....######.....",
        "...###hhhh###...",
        "..##hh####hh##..",
        "..#GG######GG#..",
        ".##GGg####gGG##.",
        ".###g######g###.",
        ".######..######.",
        "..####....####..",
        "..#W#W####W#W#..",
        "...#W######W#...",
        "....########....",
        ".....######.....",
        "................",
        "................",
    ]
    pal = {"#": (112, 58, 150, 255), "h": (150, 96, 190, 255), "G": (140, 255, 90, 255), "g": (60, 170, 50, 255),
           "W": (236, 232, 214, 255)}
    return outline(from_grid(rows, pal), (34, 14, 46, 255))


def icon_aquatic() -> Image.Image:
    rows = [
        "................",
        "..........tt....",
        ".........tTTt...",
        ".........T..T...",
        ".........Ts.....",
        "........TT......",
        "........Ts......",
        ".......TT.......",
        "......TTs.......",
        ".....TTT........",
        "..b.TTTb..b..b..",
        ".bBbTTbBbbBbbBb.",
        "BBBBBBBBBBBBBBBB",
        "wwBBBwwwBBBwwwBB",
        "wwwwwwwwwwwwwwww",
        "................",
    ]
    pal = {"T": (70, 170, 160, 255), "t": (110, 210, 190, 255), "s": (200, 120, 170, 255),
           "B": (52, 110, 190, 255), "b": (120, 180, 240, 255), "w": (30, 64, 130, 255)}
    return outline(from_grid(rows, pal), (10, 22, 40, 255))


def icon_stillness() -> Image.Image:
    img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    gold, light, green = (240, 196, 70, 255), (255, 236, 150, 255), (110, 240, 110, 255)
    d.ellipse((1, 1, 14, 14), outline=gold)
    d.ellipse((3, 3, 12, 12), outline=(200, 150, 50, 255))
    for a in range(6):                                   # a six-point star of short spokes
        ang = math.pi / 3 * a - math.pi / 2
        d.line((7.5 + 2.5 * math.cos(ang), 7.5 + 2.5 * math.sin(ang), 7.5 + 4.5 * math.cos(ang), 7.5 + 4.5 * math.sin(ang)), fill=light)
    d.line((7, 6, 7, 9), fill=green)
    d.line((8, 6, 8, 9), fill=green)
    d.line((6, 7, 9, 7), fill=green)
    d.line((6, 8, 9, 8), fill=green)
    return outline(img, (60, 34, 10, 255))


def icon_divine() -> Image.Image:
    """Divine Intervention (0.3.24): a pale holy bomb with a gold cross, its fuse lit, under a halo."""
    rows = [
        "................",
        "....HHHHHHHH....",
        "...H........H...",
        "....HHHHHHHH....",
        ".......**.......",
        "......*ff*......",
        ".......ff.......",
        ".....BBBBBB.....",
        "....BbbbbbbB....",
        "...BbbbCCbbbB...",
        "...BbbCCCCbbB...",
        "...BbbbCCbbbB...",
        "...BbbbCCbbbB...",
        "....BbbbbbbB....",
        ".....BBBBBB.....",
        "................",
    ]
    pal = {"H": (255, 236, 130, 255), "*": (255, 255, 225, 255), "f": (150, 110, 60, 255),
           "B": (226, 196, 110, 255), "b": (250, 242, 205, 255), "C": (224, 158, 36, 255)}
    return outline(from_grid(rows, pal), (60, 40, 10, 255))


def icon_ducks() -> Image.Image:
    """Duck you! (0.3.25): a cross yellow duck, frowning."""
    rows = [
        "................",
        "................",
        ".........YYY....",
        "........YkkYY...",
        "........YYkYYOO.",
        "........YYYYYOOO",
        ".........YYY....",
        "..y.....YYYY....",
        "..yY...YYYYY....",
        "..yYYYYYYYYY....",
        "...YYwwwwYYYY...",
        "...YYYwwwYYYY...",
        "....yYYYYYYYy...",
        ".....yyyyyyy....",
        ".......O..O.....",
        "................",
    ]
    pal = {"Y": (250, 210, 60, 255), "y": (205, 150, 30, 255), "w": (255, 238, 140, 255), "k": (20, 16, 12, 255),
           "O": (240, 128, 30, 255)}
    return outline(from_grid(rows, pal), (58, 36, 6, 255))


def icon_reflux() -> Image.Image:
    """Acid Reflux (0.3.29): a queasy green face throwing up a glowing acid stream."""
    rows = [
        "................",
        "....FFFFFF......",
        "...FFFFFFFF.....",
        "..FFkFFFkFFF....",
        "..FFFFFFFFFF....",
        "..FFFFFFFFFF....",
        "..FFFFFFMMAA....",
        "...FFFFFMAAAAA..",
        "....FFFFF...AAA.",
        ".............AA.",
        ".............AA.",
        "............AAA.",
        "..........AAAAAA",
        "........AAAAAAAA",
        "................",
        "................",
    ]
    pal = {"F": (150, 200, 90, 255), "k": (30, 40, 20, 255), "M": (70, 22, 34, 255), "A": (120, 255, 40, 255)}
    return outline(from_grid(rows, pal), (20, 40, 10, 255))


# ------------------------------------------------------------------------------------------------ the sigil
def sigil_mask() -> Image.Image:
    """The Mending Sigil as a 1-bit drawing, centred, radius R."""
    img = Image.new("L", (SIZE, SIZE), 0)
    d = ImageDraw.Draw(img)
    c = SIZE // 2

    def circle(r):
        d.ellipse((c - r, c - r, c + r, c + r), outline=255)

    def polar(r, a):
        return c + r * math.cos(a), c + r * math.sin(a)

    def ray(r1, r2, a):
        d.line((*polar(r1, a), *polar(r2, a)), fill=255)

    # the heart: a small cross (the first ring to light up), a ring, a six-point star of two triangles, a ring around it
    d.line((c - 3, c, c + 3, c), fill=255)
    d.line((c, c - 3, c, c + 3), fill=255)
    circle(8)
    for start in (-math.pi / 2, math.pi / 2):
        pts = [polar(24, start + k * 2 * math.pi / 3) for k in range(3)]
        d.polygon(pts, outline=255)
    circle(27)
    # spokes out to the second ring, with small ticks past it
    for k in range(12):
        ray(27, 40, k * math.pi / 6)
    circle(40)
    for k in range(36):
        ray(41, 45 if k % 3 else 48, k * math.pi / 18)
    circle(52)
    # a band of sixteen glyphs (simple strokes: a triangle, a cross, a diamond, a fork, in turn)
    for k in range(16):
        a = k * math.pi / 8 + math.pi / 16
        gx, gy = polar(62, a)
        kind = k % 4
        s = 5
        if kind == 0:
            d.polygon([(gx, gy - s), (gx - s, gy + s - 1), (gx + s, gy + s - 1)], outline=255)
        elif kind == 1:
            d.line((gx - s, gy, gx + s, gy), fill=255)
            d.line((gx, gy - s, gx, gy + s), fill=255)
            d.point((gx + s - 1, gy - s + 1), fill=255)
        elif kind == 2:
            d.polygon([(gx, gy - s), (gx + s, gy), (gx, gy + s), (gx - s, gy)], outline=255)
            d.point((gx, gy), fill=255)
        else:
            d.line((gx, gy + s, gx, gy - 1), fill=255)
            d.line((gx, gy - 1, gx - s + 1, gy - s), fill=255)
            d.line((gx, gy - 1, gx + s - 1, gy - s), fill=255)
    circle(72)
    # twelve petals (leaf shapes) between the outer rings
    for k in range(12):
        a = k * math.pi / 6
        pts = []
        for i in range(13):
            t = i / 12
            r = 76 + 16 * t
            w = math.sin(t * math.pi) * 0.11
            pts.append(polar(r, a + w))
        for i in range(12, -1, -1):
            t = i / 12
            r = 76 + 16 * t
            w = math.sin(t * math.pi) * 0.11
            pts.append(polar(r, a - w))
        d.polygon(pts, outline=255)
        ray(80, 90, a + math.pi / 12)
    # the outer double ring with notches
    circle(96)
    circle(R)
    for k in range(48):
        ray(96, R, k * math.pi / 24)
    return img


def write_sigil(out_dir: Path, xml_path: Path) -> list[int]:
    mask = sigil_mask()
    out_dir.mkdir(parents=True, exist_ok=True)
    c = SIZE // 2
    src = mask.load()
    bands = [Image.new("RGB", (SIZE, SIZE), (0, 0, 0)) for _ in range(BANDS)]
    counts = [0] * BANDS
    for y in range(SIZE):
        for x in range(SIZE):
            if src[x, y] > 0:
                r = math.hypot(x - c, y - c)
                k = min(BANDS - 1, int(r / (R + 1) * BANDS))
                bands[k].putpixel((x, y), (255, 0, 0))     # red: emit here; green 0: at animation time 0
                counts[k] += 1
    for k, img in enumerate(bands, 1):
        img.save(out_dir / f"band_{k:02d}.png", optimize=True)
    emitters = []
    for k in range(1, BANDS + 1):
        emitters.append(f"""	<ParticleEmitterComponent
		_tags="nk_band_{k:02d}"
		_enabled="0"
		emitted_material_name="spark_yellow"
		gravity.x="0" gravity.y="0"
		x_vel_min="0" x_vel_max="0" y_vel_min="0" y_vel_max="0"
		lifetime_min="0.35" lifetime_max="0.7"
		count_min="1" count_max="1"
		render_on_grid="1"
		render_back="0"
		render_ultrabright="1"
		fade_based_on_lifetime="1"
		cosmetic_force_create="1"
		collide_with_grid="0"
		airflow_force="0"
		emission_interval_min_frames="2" emission_interval_max_frames="2"
		emit_cosmetic_particles="1"
		image_animation_file="mods/noita_kilpakentta/files/particles/nk_sigil/band_{k:02d}.png"
		image_animation_speed="0"
		image_animation_loop="1"
		image_animation_emission_probability="0.06"
		is_emitting="1" >
	</ParticleEmitterComponent>
""")
    xml = ("<!-- GENERATED by tools/ui/make_perk_gfx.py - the Mending Sigil (custom perk NK_STILLNESS): one emitter per ring,\n"
           "     switched on one after another from the centre by files/scripts/perks/custom_perks.lua. Never synced\n"
           "     (every game draws its own). -->\n"
           "<Entity name=\"nk_sigil\" tags=\"nk_sigil\">\n"
           "\t<InheritTransformComponent only_position=\"1\" >\n\t</InheritTransformComponent>\n\n"
           + "\n".join(emitters) + "</Entity>\n")
    xml_path.parent.mkdir(parents=True, exist_ok=True)
    xml_path.write_text(xml, encoding="utf-8")
    return counts


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--preview", type=Path, help="also write a preview sheet here")
    args = ap.parse_args()
    icons_dir = FILES / "ui_gfx" / "perk_icons"
    icons_dir.mkdir(parents=True, exist_ok=True)
    icons = {"nk_comeback": icon_comeback(), "nk_aquatic": icon_aquatic(), "nk_stillness": icon_stillness(),
             "nk_divine": icon_divine(), "nk_ducks": icon_ducks(), "nk_reflux": icon_reflux()}
    for name, img in icons.items():
        img.save(icons_dir / f"{name}.png", optimize=True)
        print(f"icon  : {icons_dir / (name + '.png')}")
    counts = write_sigil(FILES / "particles" / "nk_sigil", FILES / "entities" / "nk_sigil.xml")
    print(f"sigil : {BANDS} rings, {sum(counts)} pixels ({', '.join(map(str, counts))})")
    if args.preview:
        sheet = Image.new("RGB", (SIZE + len(icons) * 80 + 40, max(SIZE, 80)), (24, 20, 28))
        mask = sigil_mask().convert("RGB")
        sheet.paste(mask, (0, 0))
        for i, img in enumerate(icons.values()):
            big = img.resize((64, 64), Image.NEAREST)
            sheet.paste(big, (SIZE + 20 + i * 80, 8), big)
        sheet.save(args.preview)
        print(f"preview: {args.preview}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
