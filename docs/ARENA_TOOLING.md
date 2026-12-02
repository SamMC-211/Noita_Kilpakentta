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
.venv\Scripts\python tools\arena\new_canvas.py my_arena --size M       # blank canvas for hand drawing
.venv\Scripts\python tools\arena\import_png.py arenas_src\hand\my_arena.png --name "My Arena" --author NAME
.venv\Scripts\python tools\arena\validate.py --preview                 # re-check all built arenas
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
  | `materials.png` | opaque 8-bit RGB, no colour profile or gamma chunks |
  | `arena.json` | tool metadata (source of truth) |
  | `arena.lua` | **generated** runtime metadata: id, name, size, spawns, tags, players |

  `arenas/index.lua` lists all ids, because Lua mods can't list folders.
- **Coordinates:** pixels, with the origin at the top-left of the image. A **spawn** is the *feet* pixel, directly
  above the floor; the mod places the player entity 3 px higher.
- **Sizes:**

  | Class | Size | Use |
  |---|---|---|
  | **S** | 420×240 (≈1 screen) | tests only |
  | **M** | 640×360 (≈1.5 screens) | matches |
  | **L** | 848×480 (≈2 screens) | matches |

  The hard cap is 900×520. The user chose **1–2 screens with a follow camera**, so make M and L for matches.
- **Hard rules** (the validator enforces them):
  1. The outermost **4 px ring** is unbreakable `nk_arena_wall` / `nk_arena_wall_dark`. Use 8 px in practice; the
     generator does. That makes a sealed box with floor and roof.
  2. All empty space is explicit **air `#000042`**. Never `#000000`, which means "keep existing terrain", and
     never `#FFFFFF`, which means "biome fill". Explicit air is what makes re-stamping reset the terrain.
  3. Only palette colours. No anti-aliasing and no semi-transparent pixels. Avoid RGB-ambiguous vanilla pairs
     (honey/slime `E8BD5A`, the two hp-regeneration materials `A1F18C`).
  4. At least 2 spawns, each with a **9×20 px** air box above the feet pixel. The validator warns if there are
     fewer spawns than `players_max` (default 4).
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

> In `twin_spires`, move the floating islands 2 cells lower, widen the water pit, and add a third spawn pair on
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
   Use `nk_arena_wall_dark` sparingly for pillars that must never fall. Don't encase spawns in diggable rock.
5. **Hazards are optional spice.** Lava, acid and oil pools stay small (≤ 3% of the interior) and away from spawns.
   Water pools are good: they counter fire. Use `pool` for liquids so they sit in basins.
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
  "size": "M",                      // "S" | "M" | "L" | [width, height]
  "seed": 1,                        // default seed for noise/scatter ops
  "symmetry": "mirror_x",           // none | mirror_x (left half authoritative) | mirror_y (top half) | rotate_180 (top half)
  "border": { "material": "nk_arena_wall", "thickness": 8 },   // drawn LAST over everything
  "fill": "air",                    // background before ops
  "ops": [ /* applied in order; later ops paint over earlier ones */ ],
  "spawns": [[x, y], ...],          // feet pixels. With mirror_x give the left side only; mirrored copies are added.
                                    // or { "auto": true, "count": 4 } = pick spread-out standable spots after drawing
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
- The border is always applied last, so ops may run to the image edge.

**Examples:** `arenas_src/specs/proving_grounds.json` (S, shapes), `twin_spires.json` (M, ascii),
`crumbling_caverns.json` (L, noise + auto spawns).

---

## 5. In-game preview and test checklist (dev panel)

Prerequisites: steps 2.5–2.7. Use standalone mode, with Entangled Worlds disabled, for solo arena work.

1. New Game → the panel **"[-] Noita Kilpakenttä dev"** appears at the left. If it doesn't, check the mod setting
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
