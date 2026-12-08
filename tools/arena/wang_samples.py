"""Samples of Noita-generated terrain to choose from (CR-048, D96).

  .venv\\Scripts\\python tools\\arena\\wang_samples.py arenas_src\\specs\\flooding_grounds.json
  .venv\\Scripts\\python tools\\arena\\wang_samples.py SPEC --seeds 1-40 --offsets 2 --air 40 --top 12 [--full]
  .venv\\Scripts\\python tools\\arena\\wang_samples.py SPEC --pick 28:57,31 14:33,55 --full   (finalists, exact look)

Takes the spec's "wang" op (the first one, or --op N: its index in "ops"), tries every seed in --seeds with --offsets
random windows of the generated map each (plus the spec's own seed and offset), and builds the arena up to that op
for each (with --full: the whole spec - slower, exactly what the map gets). Every candidate gets a score: how far its
open share is from --air %, plus costs for the passages and fills the op had to add and for liquids (lower is
better). The best --top go on one contact sheet with their numbers - arenas_src/samples/<id>_wang<N>.png - and in a
table. Write the chosen seed and offset into the spec (or into the sketch script that writes it) and build as usual.
"""
from __future__ import annotations

import argparse
import copy
import json
import random
import sys
import time
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE))
import arenalib as al  # noqa: E402

SAMPLES_DIR = al.ARENAS_SRC / "samples"


def parse_seeds(s: str) -> list[int]:
    out = []
    for part in s.split(","):
        part = part.strip()
        if "-" in part:
            a, b = part.split("-", 1)
            out += list(range(int(a), int(b) + 1))
        elif part:
            out.append(int(part))
    return out


def build(spec: dict, op_index: int, pal, full: bool):
    """(canvas image or the whole Arena with --full, covered area, the op's stats) for this spec"""
    if full:
        arena = al.build_from_spec(spec, pal, None)
        st = arena.extra.get("build_stats", {}).get(f"wang#{op_index}", {})
        return arena, None, st
    w, h = al.resolve_size(spec.get("size", "M"))
    cv = al.Canvas(pal, w, h, spec.get("fill", "air"), int(spec.get("seed", 1)))
    border = spec.get("border", {})
    cv.apply_border(border.get("material", "nk_arena_wall"), border.get("thickness", 8))
    st = {}
    for i, op in enumerate(spec["ops"][: op_index + 1]):
        res = getattr(cv, "op_" + op["op"])(op)
        if i == op_index:
            st = res
    cv.apply_symmetry(spec.get("symmetry"))
    return cv.img, cv.cells_area, st


def look_full(arena, box) -> Image.Image:
    """the exact preview of part of a built arena (textures, back wall, the game's back-wall picture)"""
    x0, y0 = box[0], box[1]
    ex = {"pad": [al._pad_for(arena)[0] + x0, al._pad_for(arena)[1] + y0]}
    if arena.extra.get("backdrop"):
        ex["backdrop"] = arena.extra["backdrop"]
    bf = arena.extra.get("back_fill")
    if bf:
        spans = [[y - y0, max(x0, a) - x0, min(box[2] - 1, b) - x0] for y, a, b in bf["spans"]
                 if box[1] <= y < box[3] and b >= x0 and a < box[2]]
        ex["back_fill"] = {**bf, "spans": spans}
    part = al.Arena(id="sample", name="sample", image=arena.image.crop(box), spawns=[], extra=ex,
                    background=arena.background.crop(box) if arena.background is not None else None)
    return al.preview_look(part, al.load_palette())


def look(img: Image.Image, area: Image.Image | None, back: str | None, pal) -> Image.Image:
    """the game's textures for the terrain; the game's back wall picture behind open space inside the area"""
    out = al.preview_look(al.Arena(id="sample", name="sample", image=img, spawns=[]), pal)
    tex = al._texture(back) if back else None
    if tex is not None and area is not None:
        tiled = Image.new("RGB", img.size)
        for ty in range(0, img.size[1], tex.size[1]):
            for tx in range(0, img.size[0], tex.size[0]):
                tiled.paste(tex, (tx, ty))
        air = al.natural.color_mask(img, [al.AIR_RGB])
        from PIL import ImageChops
        out.paste(tiled, (0, 0), ImageChops.multiply(air, area))
    return out


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("spec", type=Path)
    ap.add_argument("--op", type=int, default=None, help="index of the wang op in ops (default: the first)")
    ap.add_argument("--seeds", default="1-24")
    ap.add_argument("--offsets", type=int, default=2, help="random windows per seed")
    ap.add_argument("--air", type=float, default=40.0, help="wanted open share inside the mask, %%")
    ap.add_argument("--top", type=int, default=12, help="candidates on the sheet")
    ap.add_argument("--full", action="store_true", help="build the whole spec per candidate (slow, exact)")
    ap.add_argument("--scale", type=float, default=0.5, help="thumbnail scale")
    ap.add_argument("--pick", nargs="*", default=None, help="only these candidates: seed:ox,oy ...")
    args = ap.parse_args()

    spec = json.loads(args.spec.read_text(encoding="utf-8"))
    ops = spec.get("ops", [])
    idx = args.op if args.op is not None else next((i for i, o in enumerate(ops) if o.get("op") == "wang"), None)
    if idx is None or ops[idx].get("op") != "wang":
        print("no wang op in this spec")
        return 1
    base = ops[idx]
    cw, ch = base["size"]
    mw, mh = base.get("map", [cw + 40, ch + 40])
    win_w = cw * 10 * (2 if base.get("mirror_x") else 1)
    x0, y0 = int(base.get("x", 0)), int(base.get("y", 0))
    back = (spec.get("background") or {}).get("game_texture")
    pal = al.load_palette()

    cands = [(int(base.get("seed", 1)), list(base.get("offset", [(mw - cw) // 2, (mh - ch) // 2])))]
    if args.pick:
        cands = []
        for item in args.pick:
            s, off = item.split(":")
            cands.append((int(s), [int(v) for v in off.split(",")]))
    for s in ([] if args.pick else parse_seeds(args.seeds)):
        rng = random.Random(s * 977 + 5)
        for _ in range(args.offsets):
            cands.append((s, [rng.randint(0, mw - cw), rng.randint(0, mh - ch)]))
    seen, uniq = set(), []
    for s, off in cands:
        if (s, tuple(off)) not in seen:
            seen.add((s, tuple(off)))
            uniq.append((s, off))

    t0 = time.time()
    results = []
    for n, (s, off) in enumerate(uniq, 1):
        sp = copy.deepcopy(spec)
        sp["ops"][idx]["seed"], sp["ops"][idx]["offset"] = s, off
        img, area, st = build(sp, idx, pal, args.full)
        score = (abs(st.get("air_pct", 0) - args.air) + 0.15 * st.get("carved", 0) + 0.5 * st.get("pockets_filled", 0)
                 + 0.05 * st.get("liquid_cells", 0))
        results.append({"seed": s, "offset": off, "score": round(score, 1), "stats": st, "img": img, "area": area})
        print(f"\r  {n}/{len(uniq)} candidates ({time.time() - t0:.0f} s)", end="", flush=True)
    print()
    results.sort(key=lambda r: r["score"])

    top = results[: args.top]
    box = (x0, y0, x0 + win_w, y0 + ch * 10)
    if base.get("mask"):                                # just the masked shape (both halves when mirrored)
        xs = [float(p[0]) for p in base["mask"]]
        ys = [float(p[1]) for p in base["mask"]]
        lo, hi = int(min(xs)), int(max(xs))
        if base.get("mirror_x"):
            w_full = al.resolve_size(spec.get("size", "M"))[0]
            lo, hi = min(lo, w_full - 1 - hi), max(hi, w_full - 1 - lo)
        box = (max(0, lo - 8), max(0, int(min(ys)) - 4), hi + 9, int(max(ys)) + 12)
    tw, th = int((box[2] - box[0]) * args.scale), int((box[3] - box[1]) * args.scale)
    cols = 3 if tw <= 760 else 2
    label_h = 30
    rows = (len(top) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * (tw + 12) + 12, rows * (th + label_h + 12) + 40), (18, 18, 22))
    d = ImageDraw.Draw(sheet)
    font = ImageFont.load_default()
    d.text((12, 12), f"{spec.get('name', spec.get('id'))}: wang op #{idx} ({base.get('biome', 'coalmine')}) - "
                     f"{len(results)} candidates, best {len(top)} (score: lower is better; target open {args.air:.0f}%)",
           fill=(230, 230, 230), font=font)
    for k, r in enumerate(top):
        cx, cy = 12 + (k % cols) * (tw + 12), 40 + (k // cols) * (th + label_h + 12)
        if args.full:
            thumb = look_full(r["img"], box)
        else:
            area = r["area"].crop(box) if r["area"] is not None else None
            thumb = look(r["img"].crop(box), area, back, pal)
        thumb = thumb.resize((tw, th), Image.NEAREST)
        sheet.paste(thumb, (cx, cy))
        st = r["stats"]
        d.text((cx, cy + th + 3), f"#{k + 1}  seed {r['seed']}  offset {r['offset'][0]},{r['offset'][1]}  "
                                  f"score {r['score']}", fill=(255, 220, 140), font=font)
        d.text((cx, cy + th + 16), f"open {st.get('air_pct', '?')}%  passages {st.get('passages', 0)} "
                                   f"({st.get('carved', 0)} cells)  pockets filled {st.get('pockets_filled', 0)}  "
                                   f"liquid {st.get('liquid_cells', 0)}", fill=(200, 200, 200), font=font)
    SAMPLES_DIR.mkdir(parents=True, exist_ok=True)
    out = SAMPLES_DIR / f"{spec['id']}_wang{idx}{'_picked' if args.pick else ''}.png"
    sheet.save(out)
    print(f"{'#':>3} {'seed':>5} {'offset':>9} {'score':>6} {'open':>5} {'pass':>5} {'carved':>6} {'filled':>6} {'liquid':>6}")
    for k, r in enumerate(results[: max(args.top, 20)]):
        st = r["stats"]
        print(f"{k + 1:>3} {r['seed']:>5} {r['offset'][0]:>4},{r['offset'][1]:<4} {r['score']:>6} {st.get('air_pct', 0):>4}% "
              f"{st.get('passages', 0):>5} {st.get('carved', 0):>6} {st.get('pockets_filled', 0):>6} {st.get('liquid_cells', 0):>6}")
    print(f"sheet: {out}")
    best = top[0]
    print(f'best: "seed": {best["seed"]}, "offset": [{best["offset"][0]}, {best["offset"][1]}]')
    return 0


if __name__ == "__main__":
    sys.exit(main())
