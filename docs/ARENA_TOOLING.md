# Arena tooling: install, run, hand-make and generate Noita arenas

**For Claude, in later sessions.** It explains how to set up and run the arena tools and the in-game preview,
how to turn a user's hand-drawn PNG into an arena, and how to **generate arenas from a user's prompt**. §4.2 has
copy-paste prompts for the user.

**Research finding:** no maintained visual editor exists for Noita pixel scenes. Evaisa's web *noita-map-maker* is
"very basic"; Noita Arena's maps were painted in Photoshop. This project therefore ships its own pipeline:

```
 hand-drawn PNG ──► import_png.py ─┐
                                   ├─► validate ─► mods/noita_kilpakentta/files/arenas/<id>/{materials.png, arena.json, arena.lua}
 JSON spec ──────► generate.py ────┘                 + arenas/index.lua + arenas_src/previews/<id>.png
                                                                    │
                                            in game: Noita Kilpakenttä dev panel → "Stamp here" (noita_dev.exe)
```

---

## 0. Cheat sheet (run from the project root)

```powershell
.venv\Scripts\python tools\arena\generate.py --all                     # build every spec in arenas_src\specs
.venv\Scripts\python tools\arena\generate.py arenas_src\specs\X.json  # build one
.venv\Scripts\python tools\arena\generate.py X.json --dry              # validate + preview only
.venv\Scripts\python tools\arena\new_canvas.py my_map --size M         # blank canvas for hand drawing
.venv\Scripts\python tools\arena\import_png.py arenas_src\hand\my_map.png --name "My Map" --author NAME
.venv\Scripts\python tools\arena\validate.py --preview                 # re-check all built arenas
.venv\Scripts\python tools\arena\check_spawns.py                       # spawns (room, floor, a way out) + hazard orbs in the stamped tiles
.venv\Scripts\python tools\arena\wang_samples.py arenas_src\specs\X.json   # samples of the game's own generation for a spec's "wang" op (§4.15)
.venv\Scripts\python tools\arena\add_pools.py                          # small water pools over the arenas (§4.16; re-run after regenerating)
.venv\Scripts\python tools\arena\palette.py                            # rebuild palettes (after materials change)
powershell -ExecutionPolicy Bypass -File tools\setup\check_env.ps1     # what's installed / missing
```

VS Code: *Terminal → Run Task → "NK: …"* runs the same commands.

---

## 1. What an arena is

- **One pixel scene:** a PNG material map, stamped into the world with
  `LoadPixelScene(..., load_even_if_duplicate=true)`. Each pixel's **RGB** equals a material's `wang_color`.
- **Files per arena**, in `mods/noita_kilpakentta/files/arenas/<id>/`:

  | File | Contents |
  |---|---|
  | `materials.png` | opaque 8-bit RGB, no colour profile or gamma chunks (the whole arena; tools and previews use it) |
  | `background.png` | optional back wall (natural arenas) |
  | `tiles/m_C_R.png`, `tiles/b_C_R.png` | the pieces the game actually stamps, ≤ 512 px each (one big scene logs "trying to add a huge area. Might cause crashes"; vanilla splices its big scenes the same way) |
  | `arena.json` | tool metadata (source of truth) |
  | `arena.lua` | **generated** runtime metadata: id, name, size, spawns, tags, players, tiles, lamp positions, decor, sites, orbs |
  | `back_fill.lua` | only with `background.game_texture` (§4.14): the back-wall pixels the mod paints with the game's own picture at start-up |

  `arenas/index.lua` lists all ids, because Lua mods can't list folders. The same step refreshes the Map picker's
  list in `settings.lua` (Mod Settings → Test shortcuts), which can't load mod files.
- **Solid border (D35):** the stamped pieces wrap every arena in 288 px (left/right) / 176 px (top/bottom) of
  unbreakable `nk_arena_wall_dark`, with a sealed spectator room carved into the top wall. Spec `"pad": [x, y]` or
  `false`. `materials.png`, `arena.json` and previews stay the plain arena; `arena.lua` holds padded coordinates and
  a `play` rect (the inside) for the damage zone.
- **Lamps:** the tools pick lamp positions in open air (one above each spawn, then spread ~170 px apart); the mod
  puts a warm light at each. Spec key `"lights": "auto"` (default) or a list of `[x, y]`. Previews mark them in yellow.
- **After a tool update:** `generate.py --all` rebuilds spec arenas; hand-imported arenas (no spec) are refreshed with
  `validate.py <id> --rewrite` (re-writes arena.lua, pieces and lamps from arena.json + the PNGs).
- **Coordinates:** pixels, with the origin at the top-left of the image. A **spawn** is the *feet* pixel, directly
  above the floor; the mod places the player entity 3 px higher.
- **Sizes:**

  | Class | Size | Use |
  |---|---|---|
  | **S** | 420×240 (≈1 screen) | tests only |
  | **M** | 640×360 (≈1.5 screens) | matches |
  | **L** | 848×480 (≈2 screens) | matches |
  | **XL** | 1272×720 (≈3 screens, 1.5 × L) | grand showpiece maps (user request 2026-12-03) |

  The hard cap is **1984×1184** (D89, 2026-12-05): what fits one fresh fight spot with its solid border (spots are
  2560×1536 apart). Bigger than XL needs no new class: tag it `XL` (*Flooding Grounds*, 1400×1000). The user chose
  **1–2 screens with a follow camera** for most maps; XL maps are the exception for a grand feel. Noita keeps ~12
  chunks of 512 px loaded around each player's camera, so the far end of an XL arena can pause (liquids, fire, props)
  while nobody is near it - it resumes when someone comes close (arenas with streams or saws anchor the whole play
  area). Give XL maps several routes and keep the long sightlines broken: players start far apart.
- **Hard rules** (the validator enforces them):
  1. The outermost **4 px ring** is unbreakable `nk_arena_wall` / `nk_arena_wall_dark`. Use 8 px in practice; the
     generator does. That makes a sealed box with floor and roof.
  2. All empty space is explicit **air `#000042`**. Never `#000000`, which means "keep existing terrain", and
     never `#FFFFFF`, which means "biome fill". Explicit air is what makes re-stamping reset the terrain.
  3. Only palette colours. No anti-aliasing and no semi-transparent pixels. Avoid RGB-ambiguous vanilla pairs
     (honey/slime `E8BD5A`, the two hp-regeneration materials `A1F18C`).
  4. At least 2 spawns, each with a **9×20 px** air box above the feet pixel. The validator warns if there are
     fewer spawns than `players_max` (default 4).
  5. **Every spawn reaches every other spawn without digging** (CR-044, D82; `tools/arena/reach.py`). A player-sized
     box (the game's player: 5 × 8 px) must fit all the way through air, gases or liquids. Terrain, walls, powders
     (sand, soil, snow, grass...) and physics materials block it. A way only through lava, acid or toxic sludge is
     reported as such. Wild arenas: the game's own terrain (`#000000`) counts as solid rock there, so the carved
     pods, tunnels and cavern alone must join the spawns. `check_spawns.py` also notes spawns that get out only
     through a squeeze a 7 × 12 px box can't pass: a little fallen powder could close it.
- **Soft rules** (warnings):
  - liquids, powders and gases above 8% of the interior (simulation cost and network bandwidth);
  - physics (box2d) materials, which Entangled Worlds **doesn't sync**;
  - spawns closer than 64 px;
  - no ground below a spawn;
  - less than 20% air.

---

## 2. One-time setup

Status after the skeleton session: steps 2.1–2.4 are **done**. Re-run `check_env.ps1` to confirm.

| Step | Command / action | Approval needed? |
|---|---|---|
| 2.1 Python venv | `python -m venv .venv` then `.venv\Scripts\python -m pip install -r tools\requirements.txt` | no (project-local) |
| 2.2 Extract game data | `.venv\Scripts\python tools\wak\wak_extract.py`: reads `<Noita>\data\data.wak`, writes `vendor\noita-data\` (gitignored). Re-run after game updates; `check_env` tells you when. | no (read-only on the game) |
| 2.3 Palettes, catalogs, LuaLS stubs | `tools\arena\palette.py`, `tools\data\build_catalogs.py`, `tools\api\gen_luals_stubs.py` | no |
| 2.4 Pixel editor + palette | see §2.4 | user's choice of editor |
| 2.5 Install the mod in Noita | `powershell -ExecutionPolicy Bypass -File tools\setup\link_mod.ps1` (try `-WhatIf` first). Creates the junction `<Noita>\mods\noita_kilpakentta → repo\mods\noita_kilpakentta`. | **YES: ask the user** (modifies the game folder) |
| 2.6 Enable + dev tools | **user, in game:** Mods → enable *Noita Kilpakenttä (dev)*. For solo arena work, **disable** Entangled Worlds (standalone mode). Then mod settings → *Developer tools* ON. | user action |
| 2.7 Launch | `tools\setup\launch_noita.ps1` starts `noita_dev.exe` with a console showing `print()` output. Steam must be running. | no (just launches) |

### 2.4 Pixel editors and palette files

The palettes are generated into `vendor\palette\`:

| Editor | How to load the palette |
|---|---|
| **Aseprite** (paid) / **LibreSprite** (free fork) | Palette menu → *Load palette* → `noita_arena.gpl` (or `noita_arena.hex`). Use the **Pencil** tool. Turn off pixel-perfect smoothing and any "auto anti-alias". |
| **GIMP** | Windows → Dockable Dialogs → Palettes → right-click → *Import palette* → `noita_arena.gpl`. Pencil tool (not Paintbrush); hard edges. *Export As* PNG: uncheck "Save color profile" and "Save gamma". |
| **Paint.NET** | Copy `noita_arena.txt` into `Documents\paint.net App Files\Palettes\`, then pick it in the palette widget. Antialiasing off (toolbar). |
| **Krita** | Settings → Resources → import `noita_arena.gpl`. Use a pixel brush; turn off colour management on export. |
| **Photoshop** | Load `noita_arena.hex` via an Aseprite conversion, or eyedrop from `docs\generated\arena_palette.md` hex codes. Pencil tool. *Export As PNG* with "Convert to sRGB" **off**. |

`docs\generated\arena_palette.md` lists every curated material with hex code, in-game name, durability and notes.

---

## 3. Workflow A: the user draws an arena by hand

1. **Canvas:** `.venv\Scripts\python tools\arena\new_canvas.py <id> --size M --spawns 4` → `arenas_src\hand\<id>.png`.
   It comes pre-filled with the 8 px unbreakable ring, air, a diggable floor and 4 spawn markers.
2. **Paint** with the palette, hard pencil only.
   - Mark spawns with **one `#FF00FF` pixel** where the player's feet stand, directly above solid ground.
   - Leave 9×20 px of air above each spawn.
   - Transparent pixels are fine; they become air.
3. **Import:**
   ```
   .venv\Scripts\python tools\arena\import_png.py arenas_src\hand\<id>.png --name "Nice Name" --author <name> --tags M,caves --players 2 4
   ```
   - **Output:** `[OK]` plus paths, or `[FAILED]` with exact problems. Each problem names the colour and pixel
     count, or the spawn index and position.
   - **Common fixes:**
     - *"colours are not materials"*: anti-aliasing is on. Repaint with the pencil, or find the bad hex in the
       message.
     - *"outer ring must be unbreakable"*: the border was painted over.
     - *"needs a 9x20px air box"*: the spawn is too close to the ceiling or a wall.
4. **Look at** `arenas_src\previews\<id>.png`. It shows approximate in-game colours, magenta spawn hitboxes and
   a grey box the size of one screen.
5. **In game:** start a run with the dev panel (§5) → choose the arena → *Stamp here*.
6. **Iterate:** edit the PNG → re-import → in game press *Re-stamp*. If the old image still shows, the game cached
   the PNG: press `Ctrl+R` in `noita_dev.exe` (reloads pixel scenes) or start a new run.

Keep layered sources (`.aseprite`, `.psd`, `.kra`) next to the PNG in `arenas_src\hand\`. They are never shipped.

---

## 4. Workflow B: Claude generates an arena from a prompt

### 4.1 Procedure (follow exactly)

1. **Read the request.** Extract the size class (default M), theme, features, hazards, player count (default 2–4),
   symmetry (default `mirror_x` for fairness) and mood. If a key choice is missing and matters, ask once.
   Otherwise use defaults and state them.
2. **Sketch the layout in words:**
   - zones and sightlines (long, short, blocked);
   - cover;
   - verticality and levitation routes;
   - where the spawns go and why;
   - hazard placement.

   Apply the design guidelines in §4.3.
3. **Write the spec** `arenas_src\specs\<id>.json`. Use snake_case ids. Prefer the `ascii` op for structured
   layouts (precise and easy to revise), `noise` for organic caves, and shapes for details. See §4.4.
4. **Build:** `.venv\Scripts\python tools\arena\generate.py arenas_src\specs\<id>.json`. Fix every `ERROR`;
   consider every `warn`.
5. **Look at the preview** with the Read tool: `arenas_src\previews\<id>.png`. Check that:
   - the spawns are fair and mirrored;
   - no spawn is boxed in or overlooked from a dominant perch;
   - there are routes between spawns (diggable counts, but there should be a walkable or levitation route);
   - hazards don't sit on spawn routes;
   - the arena reads clearly at the screen-box scale.
6. **Revise** the spec and rebuild until it passes your own review. **Make at least one revision pass.**
7. **Report to the user:**
   - the arena name, size, spawn count and design intent (3–5 bullets);
   - the preview path;
   - anything you chose on their behalf;
   - how to view it in game: dev panel → arena → *Stamp here*.
8. **Variations:** when asked for several arenas, vary the seed, density, layout and themes, and keep each one
   distinct (different sightline profiles).

### 4.2 Prompts the user can give Claude

**Generate one arena:**

> Generate a new Noita Kilpakenttä arena. Size: M. Theme: flooded temple. Features: two raised brick platforms,
> a central water channel you can swim through, diggable rock between the platforms. Hazards: none.
> 2–4 players, mirrored. Show me the preview.

**Batch:**

> Generate 4 different M/L arenas for playtesting: one open/vertical, one tight caves (procedural), one with a
> lava hazard at the bottom, one with lots of wooden cover. Validate all and show the previews side by side.

**From a sketch:**

> Here's my layout as ASCII (each character = 16×12 px, `#` rock, `=` wood, `X` unbreakable, `~` water,
> `S` spawn, `.` air). Turn it into an arena called `pillar_pit`, mirrored left/right: <paste rows>

**Refine an existing one:**

> In `layer_jungle`, widen the left water pool, add one more ledge on each side, and add a third spawn pair on
> the islands. Rebuild and show me before/after.

**Import a drawing:**

> I drew `arenas_src/hand/gallery.png`. Import it as "The Gallery", author Sam, tags M. Fix nothing yourself:
> just tell me what fails validation.

**Procedural set:**

> Generate 3 cave arenas with the noise op (sizes L, M, M), each with a guaranteed central tunnel and 4 auto
> spawns. Different seeds and densities. Keep liquids under 3%.

### 4.3 Arena design guidelines (apply when generating; tell the user when you deviate)

1. **Fairness first.** Default to `mirror_x` symmetry. Spawns come in mirrored pairs at equal height. No spawn may
   see another spawn down a long unbroken sightline at fight start: break lines with cover.
2. **Size for the fight.** Starter spells are weak, so avoid huge open boxes where nobody can hit anything. M
   arenas need 3–5 cover features. L arenas need distinct zones (left base, centre, right base, an upper route).
3. **Three heights.** Floor, mid platforms and an upper route. Levitation lasts about 3 s, so platforms should be
   ≤ ~90 px apart vertically.
4. **Digging matters.** Use diggable rock (`rock_static`, `sand_static`, `wood_static`) for shortcuts and burrows.
   Use `nk_arena_wall_dark` sparingly for pillars that must never fall. Don't encase spawns in diggable rock: every
   spawn needs an open way to every other one (hard rule 5). Supports, beams and platforms must not seal a corridor
   or a shaft: leave a gap a player fits through (Old Mine's posts hang from their cross-beams, its shaft platforms
   are side ledges).
5. **Hazards are optional spice.** Lava, acid and oil pools stay small (≤ 3% of the interior) and away from spawns.
   Water pools are good: they counter fire. Use `pool` for liquids so they sit in basins. Hazard orbs (§4.7) are
   the interactive kind: precarious, over the places people fight, never above a spawn.
6. **Roof clearance.** Keep ≥ 40 px of air under most of the ceiling so levitating players aren't pinned. Leave
   some ceiling rock to dig into.
7. **Readability.** A material's colour is its purpose: walls = unbreakable, browns = diggable or burnable.
   Avoid noise everywhere; put open lanes between cave masses (`clear` ops).
8. **Performance and sync.** No box2d materials. Avoid large powder volumes (gunpowder chains are fun but laggy).
   Keep total fluids under 8%.
9. **Name and tag.** An evocative original name. Tags: the size class plus 1–3 descriptors (`caves`, `vertical`,
   `water`, `lava`, `open`, `tight`, `procedural`, `test`).

### 4.4 Spec reference (`arenas_src/specs/<id>.json`)

```jsonc
{
  "id": "snake_case_id",            // folder + registry id (required)
  "name": "Display Name",
  "author": "Claude",
  "description": "One sentence shown in the lobby.",
  "size": "M",                      // "S" | "M" | "L" | "XL" | [width, height]
  "seed": 1,                        // default seed for noise/scatter ops
  "symmetry": "mirror_x",           // none | mirror_x (left half authoritative) | mirror_y (top half) | rotate_180 (top half)
  "border": { "material": "nk_arena_wall", "thickness": 8 },   // painted first and again LAST over everything
  "fill": "air",                    // background before ops
  "ops": [ /* applied in order; later ops paint over earlier ones */ ],
  "spawns": [[x, y], ...],          // feet pixels. With mirror_x give the left side only; mirrored copies are added.
                                    // or { "auto": true, "count": 4 } = pick spread-out standable spots after drawing,
                                    //   only in the arena's main open area (a 7x12 box moves there freely, CR-044)
  "tags": ["M", "caves"],
  "players": [2, 4],                // min, max
  "notes": "free text kept in arena.json"
}
```

**Ops** (`material` = any name from `docs/generated/arena_palette.md`, or any vanilla/mod material name; `"air"`
= empty):

| op | Fields | Notes |
|---|---|---|
| `rect` / `platform` | `x, y, w, h, material`, `only_air?` | axis-aligned box |
| `ellipse` | `cx, cy, rx, ry?, material`, `only_air?` | |
| `polygon` | `points: [[x,y],...], material`, `only_air?` | ramps, wedges, stalactites |
| `line` | `x1, y1, x2, y2, width, material`, `only_air?` | beams, slopes |
| `pool` | `x, y, w, h, material` (liquid), `rim` (4), `rim_material` (`rock_static`) | liquid inside a rim on the sides and bottom |
| `ascii` | `x, y, cell` (int or `[w,h]`), `rows: [...]`, `legend: {char: material \| "spawn" \| null}` | grid painting; `null` = leave unchanged; `"spawn"` = air cell plus a spawn at its bottom-centre |
| `noise` | `material, region: [x,y,w,h], density (0.45), smooth (4–5), cell (px, 3–8), seed`, `only_air (true)` | cellular-automata caves; bigger `cell` = chunkier caves |
| `scatter` | `material, count, radius: [min,max], region, seed`, `only_air (true)` | rubble and cover blobs |
| `clear` | `shape: rect\|ellipse\|polygon\|line` plus that shape's fields | paints air (carve tunnels and rooms) |

Tips:

- With `mirror_x`, only the **left half** (x < width/2) matters. Draw ops that span the centre line fully; the
  right half is overwritten by the mirror.
- The `ascii` op with `cell: [16, 12]` gives a 40×30 grid on M. Use 20 columns for a mirrored half.
- After `noise`, add `clear` ops for lanes and a floor `rect` so the map stays playable.
- The border is painted before the ops (so dressing sees it) and again last, so ops may run to the image edge.

**Examples:** natural maps `arenas_src/specs/mossy_grotto.json` (cave recipe), `layer_vault.json` (rooms, pools,
props), `layer_temple.json` (structures + crumble), `wild_mines.json` (wild frame). The archived classic specs in
`arenas_src/archive/specs/` show the basic ops: `twin_spires.json` (ascii grid), `crumbling_caverns.json` (noise).

### 4.5 Natural arenas (`tools/arena/natural.py`, decided D25)

The basic ops above give clean, blocky shapes (the archived "classic" maps were built only from them). For maps
that look like Noita's own caves, use these.
They paint **vanilla materials**, so the game draws its own textures, plant sprites and rough edges; nothing from
`data.wak` is copied.

Extra top-level spec keys:

| Key | Values | Effect |
|---|---|---|
| `background` | `{ "style": "cave" \| "earth" \| "ice" \| "fungal" \| "ruins" \| "mine" \| "slate", "seed": n }` or omit | procedural back wall (`background.png`) behind the open space. Omit it for sky arenas: the real sky shows. `slate` = dark blue-grey rock, as dark as the Mines' own wall (the fallback under `game_texture`) |
| `edge_textures` | `true` / `false` (default: true when a background is set, or for wild arenas) | let the game draw its rough material edges when stamping |
| `kind` | `"designed"` (default) / `"wild"` | see §4.6 |
| `backdrop` | a vanilla biome background, e.g. `"data/weather_gfx/background_coalmine.png"` | the game's own background, tiled behind the playable area at runtime (loaded by path, never copied). Preferred over `background` for layer-themed maps |
| `pad` | `[x, y]` (default `[288, 176]`) or `false` | thickness of the solid border |
| `background.region` | a polygon `[[x, y], ...]`, a rect `[x, y, w, h]`, or `"cells"` (+ `region_erode` px) | the procedural back wall only inside it (transparent elsewhere, so the `backdrop` shows). `"cells"` = what the `cells` ops covered, shrunk by `region_erode` (the generated rock's edge wanders a few px around its cells) |
| `background.game_texture` | a game picture, e.g. `"data/weather_gfx/background_coalmine.png"` (needs a `region`) | the game's own picture painted over our back wall inside the region **when the mod starts** (§4.14) - e.g. the Mines' wall behind a mine in a jungle map |
| `background.frames` | `{ "region": [x, y, w, h], "spacing": [44, 96], "width": [30, 42], "min_h": 34, "max_h": 66, "seed": n }` | wooden mine-support frames painted into the back wall wherever a passage is `min_h`..`max_h` tall with a level floor and ceiling over a frame's width: scenery, nothing to bump into (`beams` makes solid ones). Mirrored with `mirror_x`. They stay in front of a `game_texture` |
| `polymorph` | `true` / omit | players lose their permanent polymorph protection in this arena's fights (D90) - for arenas whose liquids polymorph |

| op | Fields | Notes |
|---|---|---|
| `terrain` | `material, region, density (0.45), scale (60 px), seed, octaves (4), warp (0.4×scale), edge_solid (0–1), edge_width (40), floor (0–1), ceiling (0–1), open: [[cx,cy,rx,ry,strength?],...], solid: [...], smooth (5)`, `only_air (true)` | flowing rock from warped fractal noise; `density` is exact; `open`/`solid` softly push areas to air/rock |
| `tunnel` | `points: [[x,y],...], radius (14), wobble (0.3), drift (6), seed`, `material ("air")` | organic tunnel; carves |
| `cavern` | `cx, cy, rx, ry, roughness (0.22), flat_floor (true), seed` | blob room with a calmer floor; carves |
| `ledge` | `x, y, w, thickness (8), bump (1.2), taper (0.6), drips (3), seed, material` | natural ledge / floating island (thick + high taper = island) |
| `spikes` | `material, down (0.03), up (0), down_len [6,22], up_len [4,10], min_gap (7), clearance (6), region?, seed` | stalactites / stalagmites (`ice_static` = icicles); never from the border. `clearance` = open px left under a stalactite's tip: raise it (~24) where passages are low, or they close for players |
| `crumble` | `region, materials (["templebrick_static"]), density (0.25), scale (16), top_bias (0.5), seed` | ruins: carve noise holes into structures, more at the top |
| `naturalize` | `preset` + any override: `base, top [[mat,min,max],...], ceiling_moss, wall_moss, moss_material, roots, root_len, ceiling_plants, plant_material, patches [[mat,scale,density,min_depth],...], region?, seed` | surface dressing; run it **after** shapes and spikes. Powders (grass, soil…) only go where they can't slide off. |
| `vines` | `count (8), min_distance (36), region?, seed` | hangs vanilla vine entities (`data/entities/verlet_chains/vines/*`, loaded by path at runtime) where ≥30 px of air is below a ceiling |
| `flood` | `x, y` (an air point), `level` (fill only y ≥ level), `material`, `max_pixels (6000)`, `freeze` (px of ice crust) | natural pool shaped by the cave bottom; fails if the cave isn't closed below `level`. Run it **before** `naturalize` |
| `beams` | `region, spacing (70), span (26), min_h (22), max_h (60), post, lintel` | wooden mine supports wherever a tunnel is min_h..max_h tall (solid wood: the posts close the tunnel - for frames you can pass, use `background.frames`) |
| `cells` | `rows` (strings: `#` rock, `.` air, space = outside, left alone), `x, y` (the first cell's corner), `cell` (10), `material` ("rock_static"), `blur` (4.0), `lump` (80), `lump_scale` (14), `grain` (26), `seed` | a coarse cell map made organic the way the game's wang-tile biomes read (§4.13) |
| `wang` | `biome` ("coalmine"), `seed`, `map` [w, h] (template px), `offset` [x, y], `size` [cells w, h], `x, y`, `mask` (polygon), `skin` (1), `open` / `solid` (px rects), `replace` {material: other}, `fill`, `connect` (true), `min_pocket` (6), `mirror_x`, `blur` (4.2), `lump` (90), `lump_scale` (15), `grain` (28) | **the game's own generation**: the biome's wang tiles laid out by Noita's algorithm, a window of it rendered at the game's scale (§4.15) |
| `room` | `x, y, w, h, wall (4), material ("steel_static"), doors: [{side, at, size}]` | built rooms (Hiisi Base, Vault) |
| `bushes` | `material ("plant_material"), chance (0.05), radius [3,8], gap (14), region?, seed` | plant clumps on top surfaces |
| `props` | `entities: [paths], count (pairs with mirror_x), on ("floor"/"liquid"), away_from_spawns (80), region?, seed` | physics props spawned by the **host** at fight start; only files Entangled Worlds syncs (`SYNCED_PROPS` in arenalib; validate warns otherwise). Hanging sea mines are not props: op `seamine` (§4.12) |

**Layer arenas (D34):** `layer_*.json` are the reference for each Noita layer: material, hazard and prop choices come
from that biome's vanilla wang tiles and spawn lists (see CR-009 for the list).

`naturalize` presets: `grotto` (Mines: grass + soil, moss, roots, coal), `jungle` (lush), `frost` (snow tops, ice),
`ruins` (bricks: grass, mossy bricks, roots), `mine` (soil, coal seams), `fungal` (glowing fungi), `sky` (island tops).

Recipe that works (see `mossy_grotto.json`): `terrain` with `edge_solid` + `open` areas → `tunnel`s to connect →
a few `ledge`s → `spikes` → small `pool` → `naturalize` → `vines` → `"spawns": {"auto": true}` →
`"backdrop": "data/weather_gfx/background_coalmine.png"`. Natural maps get the tag `natural`. (The first 11 blocky
maps, tag `classic`, and the hand-drawn `my_arena` were archived on 2026-12-02: `arenas_src/archive/`.)

### 4.6 Wild arenas (experimental, decided D26)

`"kind": "wild"`: the canvas starts as `#000000` = **keep the terrain the game generated**. You only draw the frame
(border), `pod` spawn pockets, a `gallery`, and optional `cavern` / `tunnel` carves. At build time
`tools/arena/world_sites.py` finds world positions where the whole frame sits inside one biome:

```jsonc
"kind": "wild", "size": [768, 448],
"sites": { "biomes": ["@mines"], "max": 24, "min_distance": 1100 },   // groups: @mines @jungle @frost @surface @deep
"ops": [ { "op": "cavern", ... }, { "op": "pod", "x": 150, "y": 330 }, { "op": "gallery", "x": 384, "y": 34 } ]
```

| op | Fields | Notes |
|---|---|---|
| `pod` | `x, y` (feet), `rx (16), ry (18), floor ("rock_hard"), floor_w (14)` | air pocket + small hard floor; registers a spawn. Join every pod to the others with `tunnel`s and a `cavern` (hard rule 5: the terrain around a pod may be solid rock) |
| `gallery` | `x, y` (feet), `w (34), h (24), wall (4), wall_material ("nk_arena_wall")` | walled spectator box (eliminated players wait here) |

At runtime the host picks a site per fight (least recently used); the dev panel can frame the terrain around the
player instead. Wild arenas join the random pool only via the `wild` tag.

### 4.7 Hazard orbs (decided D54)

Glass orbs full of a liquid that **shatter when shot**: the "break it above your rival" hazard.

| op | Fields | Notes |
|---|---|---|
| `orb` | `x, y` (centre), `r` (liquid radius, 8), `shell` (glass px, 2), `liquid` ("acid"), `material` ("nk_orb_glass"), `hang` (`{material ("root"), width (2), max (160)}`) | paints over anything, so put orb ops **last** (after naturalize, bushes, vines). `hang` draws a stem straight up to the first non-air pixel: canopy fruit on a root, a lantern on a chain |

- **Glass:** `nk_orb_glass` (mod material, child of vanilla `glass_static`): acid can't corrode it, lava can't melt it;
  durability 2 / hp 100, so every shot that touches terrain chips it.
- **In game** (`scripts/arena/orbs.lua`, every client): short raycasts probe each glass ring; the first hole anywhere
  shatters the whole shell into `glass_broken` and the liquid pours out at once. An orb arms only once seen whole.
- **Placement:** precarious = over where people fight: hanging from ceilings (`hang`), on spires (a `polygon`, then the
  orb on its tip), under islands, half sunk into walls (aim for 40-90 % of the glass facing air). Never above a spawn.
  With `mirror_x` keep orbs off the centre line, and keep two orbs' squares apart (a shattering orb converts all orb
  glass inside its own square).
- **Checks:** `validate` errors: painted over, ring not closed, touching the edge, overlapping a spawn's room, too close
  to another orb. Warnings: hangs over a spawn, less than 25 % of the glass faces air. `check_spawns.py` re-checks
  every orb in the stamped tiles.
- **Budget:** r 6-9 holds ~140-350 px of liquid; 10 orbs ≈ 2000 px. Acid is not used up when it eats ground: it bores
  down to the unbreakable border. Lava is used up slowly by meltable rock and turns water into rock, so build lava maps
  from non-meltable rock (`rock_hard`, `rock_hard_border`, `lavarock_static`).
- **Examples:** `acid_orchard.json` (jungle, roots), `lava_lanterns.json` (volcanic, steel chains).

### 4.8 Arena turrets (decided D63)

| op | Fields | Notes |
|---|---|---|
| `turret` | `x, y` (feet), `entity` ("data/entities/animals/tank_rocket.xml") | **every game** places its own copy once the platform has loaded and removes it at the fight's end; the **host** picks the targets and every game replays each shot (`scripts/match/turrets.lua`, D85). Entangled Worlds never syncs it |

- Set up as a gun emplacement: the game's **IT-Tankki** (Hiisi rocket tank) pinned on its spot, immune to damage,
  never attacking by itself. Every 2 s the host picks the nearest fighter it can see within 720 px and broadcasts
  the shot; every game launches `files/entities/nk_turret_rocket.xml` (the game's homing rocket by reference, ~5 s
  flight) from its own copy. The blasts dig terrain.
- **Any NPC hazard follows this pattern (D85):** a local copy in every game, the host decides, every game replays.
  An enemy left to Entangled Worlds' enemy sync only really attacks in the game that runs it: the other players'
  games get a puppet, and a player only takes damage in his own game.
- Give it an **unbreakable platform** (`nk_arena_wall_dark`; validate warns otherwise) and a 21×16 px air box above
  its feet. With `mirror_x`, a turret within 4 px of the centre line stays single.
- Design for it: every spawn should be in its sight (or one step from it) and within range, but spawns must still
  not see each other; give cover to duck behind. Example: `wardens_bowl.json`.

### 4.9 Heal fountains (decided D66)

| op | Fields | Notes |
|---|---|---|
| `fountain` | `x, y` (the nozzle: an air pixel just under a spout), `rate` (bolts/s, 6), `spread` (largest sideways px/s, 40), `speed` (px/s down, 60) | the game's healing bolts rain from the nozzle from FIGHT! until sudden death (`scripts/arena/fountains.lua`); every client rains its own and heals only its own player |

- Strength is a Mod Setting, not part of the arena: **Match & fights → Healing fountain** = HP/s for a player standing
  in the middle of the stream (default 8; 0 = off). The heal per bolt follows from it (a player in the middle catches
  ~31 % of the bolts; 8 px off ~24 %, 16 px ~12 %, levitating 60 px up ~43 %).
- Bolts heal the first creature they touch and dig nothing; the shield lets them through. The last 3 s before sudden
  death the fountain sputters, then it runs dry ("The healing fountain runs dry").
- Design for it: a solid spout above (unbreakable if it must not be dug away), 100-200 px of open fall, a standable
  landing spot that more than one player can fight over, never above a spawn (validate warns). With `mirror_x` a
  fountain within 4 px of the centre line stays single. Example: `healing_nexus.json`.
- Preview: a green rain under the nozzle. In game the dev panel's *Stamp here* lets it flow non-stop.

### 4.10 Saw spawners (decided D86)

| op | Fields | Notes |
|---|---|---|
| `saw` | `x, y` (a point in open air), `every` (s, 30), `first` (s after FIGHT!, 1), `speed` (px/s, 250), `max` (12) | the **host** launches the game's Giga disc from here at `first` and one more every `every` seconds; every disc bounces for the whole fight; every game runs its own discs and follows the host's (`scripts/arena/saws.lua`) |

- Validate: a 25×25 px air box around the point (errors), closer than 110 px to a spawn (warning).
- Design for it: walls everywhere (a disc only stops when the fight ends), no dead-end pockets a disc can't leave
  that a player must enter, routes to dodge. The discs don't dig. Example: `bouncing_saw_prism.json` (built from the
  user's sketch by `tools/arena/sketches/bouncing_saw_prism.py`, which also checks sightlines and passages).

### 4.11 Liquid inflows (decided D91)

| op | Fields | Notes |
|---|---|---|
| `stream` | `x, y` (the mouth: an air point), `vx, vy` (px/s), `material`, `start` (s after FIGHT!, 10), `seconds` (60), then **either** `rate` (px per frame) **or** `fill: {x, y, level}` + `margin` (0.12) | from `start` for `seconds`, every game pours `material` at the mouth (`scripts/arena/streams.lua`); Entangled Worlds' world sync keeps the pixels in step. With `fill` the tools count the air connected to (x, y) at or below row `level` and set the rate so that every stream sharing that `fill` fills it (+ margin) in time |

- With `mirror_x` a stream off the centre line gets a mirrored twin (`vx` negated) sharing its `fill`.
- Validate: a 5×5 air box at the mouth (error), something solid within 16 px in front (warning), the inflow above
  25 % of the interior (warning). Stats list the basin, the rate and the spawns under the flood level.
- Design for it: let it pour where people fight, not into a spawn at FIGHT!; slope pipe floors towards the mouth so
  nothing is left standing in them; know what the liquid does to players (a polymorph liquid needs `polymorph: true`).
- Preview: a purple arrow at the mouth and a dashed purple line at the flood level. The dev panel's *Stamp here* does
  not run streams. Example: `flooding_grounds.json` (built by `tools/arena/sketches/flooding_grounds.py`).

### 4.12 Hanging sea mines (decided D92)

| op | Fields | Notes |
|---|---|---|
| `seamine` | `x, y` (the mine's centre, in open air), `entity` (`files/entities/nk_hanging_seamine.xml`) | the game's hanging sea mine on its own chain, fastened to the first solid pixel straight above (≤ 190 px). Every game hangs its own once the arena is ready; a blast in any game sets it off in every game; one use (`scripts/arena/seamines.lua`) |

- Validate: a 13×13 air box (error), nothing to hang from within 190 px (error), hanging from a non-solid (warning),
  over a spawn (warning), two mines closer than 36 px (warning: one sets the other off). Stats give each chain's length.
- The game's mine: 7.5 HP (a couple of hits), fire, lava and acid set it off, a 50 px blast (~25 HP to a player in
  human form) that spills 300 px of burning liquid. Players can stand on it (the chain is 3× the game's strength).
- Preview: a dark red ring on a grey chain. Example: `flooding_grounds.json`.

### 4.13 Mines-like generation: cell maps (decided D94)

The game builds the Mines from wang tiles whose pixels each stand for 10×10 world pixels. For the game's own layouts
use op `wang` (§4.15); op `cells` renders a map you generate yourself the same way: each character of `rows` is a `cell`-px square of
rock (`#`) or air (`.`); spaces are outside the map and keep what is there. The blocky map is blurred (corners round
off, a lone cell becomes a lump) and fractal noise moves the edges a few pixels (`lump` at `lump_scale` px, finer
`grain`). Inside the map every pixel becomes rock or air; just outside it the rounded edges only add rock over air.

- Generate the map in a sketch script (seeded `random`), e.g. `tools/arena/sketches/flooding_grounds.py`: start from
  an outline, carve galleries whose floor drifts a row and whose height wanders, oval chambers, chimneys and drops
  between the levels, short dead-end pockets; keep a one-cell rock skin along the outline except at doorways; then
  add lumps (cells hanging from ceilings, humps on floors, loose blocks in tall chambers) where the passage stays at
  least 3 cells high. With `mirror_x`, pass the full width (each row followed by its mirror image).
- Keep `lump + grain < 128`, or noise alone makes lumps in open air. A two-cell passage (20 px) survives; one cell of
  rock between two passages may break through (Mines-like holes); keep at least two where it must hold.
- Things that must be exact (a shaft, a tank) go in as `clear` / `rect` ops **after** `cells`. Check the result with
  `reach` (every part of the map connected) and look at the preview.
- `background.region: "cells"` puts the back wall only behind what the `cells` ops covered.

### 4.14 The game's own back wall in a region (decided D93)

`background.game_texture` puts a game picture (a biome background, e.g. the Mines' `background_coalmine.png`) behind
**part** of an arena, for example a mine hanging in a jungle map, where `backdrop` would tile it everywhere. A
`backdrop` sprite can't be clipped to an outline, and copying the picture into our PNGs would redistribute game data,
so the mod paints it in itself:

- The tools build our procedural back wall as usual (`style`, `frames`), cut to `region`, and write
  `files/arenas/<id>/back_fill.lua`: which pixels of which back-wall tile get the picture (rows of spans; the frames
  stay out, so they stay in front).
- When the mod starts, `init.lua` calls `files/scripts/arena/back_fill.lua`: the game's ModImage API (it only works
  during mod init) reads the picture from the player's own game files and writes it into those tiles in memory.
  Nothing from the game is in the mod. Log: `back wall: <id> - N px of <picture> painted into K tiles`, or a warning
  and our procedural wall stays.
- The picture is tiled from the stamped area's top-left corner. The preview shows it (from `vendor/`); the stats list
  `back_fill` (pixels).

### 4.15 The game's own generation: op `wang` and the sample sheet (decided D96)

When an area should be generated **like Noita's X**, use the game's own generation instead of hand-written rules:

- **Op `wang`** (`tools/arena/wang.py`) reads the biome (`data/biome/<biome>.xml` in `vendor/`): its wang-tile template
  (`coalmine` = the Mines, `excavationsite` = Coal Pits, `snowcave`, `rainforest`, `fungicave`, `vault`, `crypt`...),
  its random colours, its ground and its spawn-marker colours. It lays the tiles out with Noita's algorithm (stb's
  herringbone Wang tiles, corner type, ported line for line) from `seed` into a `map` of template px and cuts the
  window at `offset`: one template px is 10 world px, the game's scale.
- Colours become: white / grey = the biome's ground (`fill`; the Mines' is `sand_static`, the game's "earth"),
  materials = themselves (`replace` swaps them; `coal` always becomes `coal_static`, or it would pour out), black,
  paths and spawn markers = air (marker positions are kept for later use).
- Then, at cell level: `mask` cuts it to a shape, `skin` cells of ground line the cut, `open` / `solid` px rects are
  forced (doorways, shafts, a tank's block). Liquid pools that can't hold (open beside or under them) become air: they
  would pour out when the arena loads. `connect`: every place a player fits (2×2 open cells = 20 px) joins the outside;
  areas of fewer than `min_pocket` such places are filled, bigger ones get the cheapest 2×2 passage; sealed bubbles
  a player can't reach are filled.
- Rendered like `cells` (rounded, lumpy earth); built pieces (planks, timber, steel) stay crisp blocks; sealed liquids
  fill their pockets. `background.region: "cells"` puts the back wall behind it.
- **Choosing a sample:** `tools/arena/wang_samples.py SPEC` tries many seeds and windows for the spec's `wang` op
  (`--seeds 1-40 --offsets 2`), scores them (`--air` = the open share you want; costs for passages, fills and
  liquids) and writes a contact sheet with their numbers: `arenas_src/samples/<id>_wang<N>.png` (local, like the
  previews). `--pick 28:57,31 14:33,55 --full` renders finalists exactly as the map gets them. Write the chosen seed
  and offset into the spec (or its sketch script).
- **After choosing**, run the sketch's or `check_spawns.py`'s reach checks: the 20 px galleries of the real tiles are
  passable, but dressing that adds solid material in them (stalactites without enough `clearance`, `naturalize`'s
  solid `root` strands, thick soil) can close them. In the Mines use `ceiling_plants` (the game draws them as
  sprites you pass through) instead of `roots`.
- Baked terrain from the game's templates ships in the mod - the user's decision (D96); the templates themselves stay
  in `vendor/`. Example: the 0.3.16 Flooding Grounds mine, archived in `arenas_src/archive/flooding_grounds_0.3.16_wang/`
  (its sketch `flooding_grounds_wang_sketch.py`, the spec, the built folder) since the map went back to its `cells`
  mine (§4.13) on 2026-12-06 - the user preferred that one in play. To use the archived version again: copy the sketch
  over `tools/arena/sketches/flooding_grounds.py` and run it, then `generate.py` (or copy the built folder back).

### 4.16 Water pools over the arenas (decided D123)

`tools/arena/add_pools.py` (0.3.20, user: "Add pools of water to more maps (do this retroactively without regenerating
any of the maps if possible ...)") adds small water basins to every designed arena with less than 2000 px of water of
its own (not Flooding Grounds, not the wild arenas) **without touching the arena's files**: it writes
`files/arenas/<id>/pools/pool_<k>.png` (water, and `#000000` "keep what is there" around it) and `pools.lua` (where,
in stamped coordinates), and `arena_loader` stamps them after the arena and with every clean-up stamp.
- Spots: up to 3 basins of 26 x 6 px (shallower at the ends), 150 px apart, lower floors first. The floor along a basin
  may rise and fall 3 px (soil and grass count as floor); the rims must reach the water line, the floor under it must
  be diggable, and 26 px of air must be above it. 18 px from spawns, 40 px from orbs, turrets, fountains, saws,
  inflows and sea mines, 8 px from other liquids.
- `generate.py` keeps `pools.lua` and `pools/` - but a regenerated floor may have moved: **re-run the tool after
  regenerating** (`add_pools.py <id>`). `--preview DIR` writes a picture per arena with the pools marked; `--clear <id>`
  removes an arena's pools.

---

## 5. In-game preview and test checklist (dev panel)

Prerequisites: steps 2.5–2.7. Use standalone mode, with Entangled Worlds disabled, for solo arena work.

1. New Game → the dev panel **"[-] Kilpakentta dev"** appears at the left; open its **Arenas** tab. If it doesn't, check the mod setting
   *Developer tools*, and look for `[noita_kilpakentta]` lines in the console.
2. Use **< prev / next >** to pick an arena, then **Stamp here + go to spawn 1**. The arena is placed above your
   current position and you are teleported to spawn 1 with 2 s of protection.
3. Check:
   - you land standing at each spawn (buttons **S1…Sn**), not stuck and not falling far;
   - the border is unbreakable (dig and bomb it);
   - the interior is diggable as intended;
   - liquids stay in basins;
   - nothing is too dark (fog of war);
   - the size feels right with the follow camera.
4. **Re-stamp** resets terrain in place, which is handy after testing explosives.
5. Note any issues for the next arena revision. Screenshots help Claude: F2 saves one.

Under Entangled Worlds the same panel works, and stamped terrain syncs to peers. Use it for the S3 spike, not for
casual previews.

---

## 6. Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `materials.json` missing / palette errors | Run `tools\wak\wak_extract.py`, then `tools\arena\palette.py`. |
| "unknown material 'x'" | Typo, or the material isn't in `materials.xml`. Search `vendor\palette\materials.json`. |
| Colour collision error after adding a custom material | Pick another `wang_color` in `files/materials/materials.xml`; `palette.py` must pass. |
| Arena shows old version in game | PNG cache: `Ctrl+R` in `noita_dev.exe`, or start a new run. |
| Player spawns inside rock in game but the validator passed | Report the position. `arena_loader.SPAWN_Y_OFFSET` (−3) may need adjusting after spike 0.2. |
| Arena stamped but invisible / black | Fog of war or darkness. Phase 2.5 adds `REMOVE_FOG_OF_WAR` during fights. For previews, use the CheatGUI light / fog toggle. |
| Liquids leak out | They're in a `rect`, not a `pool`, or the rim has a gap. Look at the preview. |
| "semi-transparent pixels" | Soft brush or anti-aliasing. Repaint with the pencil, or flatten the layers and remove alpha. |

---

## 7. Later / advanced (not needed for v1)

- **Visual colour layer** (`colors_filename`): recolours material pixels. EW does **not** sync visual colours
  after terrain changes, so keep it cosmetic.
- **Background image** (`background_file`) and parallax skies (Noita Parallax library): decoration only.
- **Props** via spawn colours plus a biome Lua script (`RegisterSpawnFunction`): needs the game-mode world
  (spike S3c). Physics props need EW entity sync. Postpone.
- **In-engine procedural arenas:** `ModImageMakeEditable` + `ModImageSetPixel` at init (ABGR order). Unverified
  whether `LoadPixelScene` accepts in-memory images. Postpone.
- **Wang tiles / `wang_gen.exe`:** for procedural *biomes*, about 10 px per template pixel. Too coarse for duel
  arenas; not used.
