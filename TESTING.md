# TESTING — how to test Noita Kilpakenttä

This file explains how a test session works and which tools you have inside and outside the game. It also has
step-by-step test scripts for everything built so far: Phases 0–2 and the tuning UI.

## 0. The testing loop

```
 Claude builds a phase ──► you run the test scripts below ──► you write results in CHANGE_REQUESTS.md
        ▲                                                                       │
        └────────── next session: "work through CHANGE_REQUESTS.md" ◄───────────┘
```

1. Each test below has numbered steps and an **Expect** line.
2. Anything that's wrong, or that you'd like different, goes into [`CHANGE_REQUESTS.md`](CHANGE_REQUESTS.md),
   one item each. Rough notes are fine. Paste log lines if you have them (§5).
3. Start the next Claude session with: *"Read CHANGE_REQUESTS.md and work through the open items."* Claude fixes
   them, moves them to **Done**, and tells you what to re-test.

**Status (2026-12-02):** Phases 1–2 and the tuning UI are written and pass every offline check, but **nothing
has run inside Noita yet**. Test T0 is the first real run. Expect a few bugs; that's what this loop is for.

---

## 1. Before every test session

| Step | Solo testing (now) | Multiplayer testing (later) |
|---|---|---|
| Mods menu | **Entangled Worlds OFF**, **Noita Kilpakenttä (dev) ON** → the mod runs in *standalone mode* | **Entangled Worlds ON** + **Noita Kilpakenttä ON**, unsafe mods allowed |
| EW proxy | not needed | Host: game mode **PvP** + tick **Enable friendly fire** **before** starting Noita (EW hands these to the game only at start-up - changed later, quit Noita and start it again from the EW app); EW's Mod Settings → **tether range 0**. Everyone on the same EW and mod version, and **New Game** (never Continue). The host's waiting room lists anything still wrong ("Can't start yet"). |
| Mod settings | Developer → **Developer tools ON** (0.3.18 switched it off once for everyone - switch it back on) | the host: same; **guests leave it off**. The **host's** tuning values are used for everyone |
| Launch | `tools\setup\launch_noita.ps1` (developer build with a console) or Steam | start the EW proxy first, then Noita |

- **Settings marked "Restart required"** (Arena lighting, Take over EW PvP) only change after restarting Noita.
- **If you renamed the project folder,** run `tools\setup\link_mod.ps1` again before playing.

---

## 2. Tools inside the game

### 2.1 The dev panel (left side of the screen)

It appears **inside a run only**, after **New Game** or **Continue**; Noita's main menu can't show mod buttons.
**Developer tools** must be ON (it is off by default; 0.3.18 switched it off once for everyone). When your character
spawns, a line at the bottom-left confirms the mod is running: *"Noita Kilpakentta … active (solo) - dev panel is on
the left"*. **Since 0.3.18** it is a framed panel in the game's own style under the shield tile (**0.3.20:** its left
edge in line with the tile's): a title row (**-** to fold it, the title - since 0.3.20 All sight is in the Info tab),
the game's tabs, framed buttons that turn gold under the mouse, status lines
wrapped to the panel (cut at the bottom of the screen: *"+N more line(s)"*). Folded it is only its title row; every
fight starts folded (a shot aimed at the open panel would press its buttons). **In another player's game (a guest,
0.3.17)** the panel is **Kilpakentta info**: the Info tab's lines only, read-only - no tabs, no tools, no All sight;
the developer tools are the host's (§4 M21). The tabs:

| Tab | Button / line | What it does |
|---|---|---|
| *(top)* | Lua errors: N … / Clear error counter | Only shows when one of the mod's hooks hit a Lua error. The full error and traceback go **once** to the dev console (and, in solo mode, once to `logger.txt`); this line keeps count instead of red text filling the screen. Send Claude the `LUA ERROR in …` lines. |
| **Fight** | *Match:* Start match | **Host only.** The full loop - fights, rounds, drafts - right away (nobody needs to click Ready; alone you play the sparring enemies). While a match runs: *Running - phase*, **Stop the match**, and **Skip this pick** during a draft. |
| | Draft now | **Host only.** The between-rounds stage right away: spell draft → perk → wand upgrade → test window. Starts a match first if none is running; a fight in progress is dropped without a result. Same as Mod Settings → *Test shortcuts*. |
| | Win round | **Host only.** You take the current round outright (counts as a fight win), then the round-end draft follows. Starts a match first if none is running. |
| | Draft pools | Opens the **pool editor** - tabs Spells, Perks (with the mod's own perks in a *Modded perks* row: right click = settings), Items, Upgrades (outside fights; §4 T21, T36, T42, T43). Also a **[Draft pools]** button in the waiting room and Mod Settings → Test shortcuts. A guest's editor shows the host's pools, view only (0.3.20). |
| | *Test fights:* Random arena | **Test fights = endless practice: no rounds, no drafts** (the wins just count up). **Host only.** Picks an arena from the pool (Mod Settings → *Arena pool tags*; empty = every designed arena, wild ones excluded), places it high in the sky, and teleports everyone to spawn points. There's a frozen countdown, then **FIGHT!** |
| | On *arena* | Same, on the arena you chose in the Arenas tab. A **wild** arena goes to one of its world sites. |
| | *wild arena* HERE | Only for wild arenas: the frame is stamped around **where you stand**, so you can test any biome you walk or teleport to. Later auto-next fights reuse that spot until you press Stop. |
| | End this fight / Stop test fights | End the current fight (no winner) / end the session: players are restored, the camera returns, and the next fight doesn't start. |
| | Auto-next: ON/OFF | The next fight starts *Next fight delay* seconds after one ends. |
| | Sparring: ON/OFF | **Solo only.** One vanilla enemy on **every** spawn point no player uses (4-spawn arena = 3 enemies), each once the ground there has loaded. Type and maximum are in Mod Settings → Solo sparring. Solo matches always have them. |
| | *Status* lines | Fight number, arena, phase, who's alive, wins per player / sparring, last result. |
| **Arenas** | < Prev / Next > | Browse all built arenas (name, size, spawn count, tags). |
| | Choose / Chosen | Marks the arena for the Fight tab's "On *arena*" (click again: off). |
| | Stamp it here | Builds the arena above where you're standing and teleports you in, to look around freely. For a wild arena the button reads *Frame the terrain around me*: the frame is centred on you. |
| | New match on this map | **Host.** Drops the running match, fresh scores, fight 1 at once, every fight on this arena. |
| | Re-stamp / Go to spawn S1…Sn | Reset the terrain you dug or blew up / teleport to each spawn point. Spawns are labelled **S1, S2…** in the world. |
| **Player** | Give loadout | Replaces your wands with the three preset wands, using the values in Mod Settings → Wand 1 / Wand 2 / Wand 3 / Spells. |
| | Give test spells | Adds the spells listed in Mod Settings → Spells → *Test spells* to your inventory. |
| | Refill charges | Refills limited-use spells (bombs etc.). Fights do this automatically at the start. |
| | HP from settings / Heal | Sets your max HP to the *Health* setting / heals you to full. |
| | Wand editing anywhere: ON/OFF | **0.3.20:** the host's switch, for everyone (every game follows within 2 s; Mod Settings → Match & fights → *Wand editing*). ON (default): everyone edits wands anywhere, at any time; OFF: only in the waiting room. The *Wand editing* line under *You* says how it is here. |
| | *Custom perks / kit:* Monstrous Return · Child of the Deep · Mending Sigil · Fight kit now | **0.3.20.** Grant one of the mod's own perks to yourself / give the fight kit now (water flask, random flask, drafted items) (§4 T42, T43). The *Kit* and *Custom perks* lines under *You* show their state. |
| | Cleanse effects | Removes burning, wet, poisoned and other effects. |
| | Training dummy / Remove dummies | A target with 10 000 HP that never dies. The panel shows **last hit, damage per second over 3 s, and total**. |
| | Sparring enemy | Spawns the selected enemy type next to you. |
| | Kill me (test) | Deals lethal damage to you, to test that dying **doesn't** end the run (§4 T5). |
| | *Spike helpers:* S4 / S6 buttons | Phase 0 multiplayer experiments (§4 M5–M6). |
| **Info** | text | Mode (standalone/EW), version, host, player list, EW PvP and friendly-fire status, your herd, lighting, placement, the music (0.3.18), and a summary of the current tuning (HP, the shield, fight wins per orb, the wands). |
| | Time: … · All sight: ON/OFF | Time cycles Always noon → morning → evening → night → Vanilla cycle (same as the Mod Setting). **All sight** (here since 0.3.20, it was a big switch in the title row): everything fully lit, for everyone (the host's look). |
| | Arena brightness N% [-10] [+10] | Minimum light level everywhere, applied instantly (same as the Mod Setting). |

### 2.2 Mod Settings: the tuning UI

To open it, use **Main menu → Mods → Noita Kilpakenttä → settings**. In a run, use **Esc (pause) → Mod settings**
if your game build shows it there. Changes apply when you unpause. Values are saved between sessions. **In a run as a
guest in another player's game (0.3.17)** the menu shows only your own settings (Audio; Shield key; Developer tools =
the Info view, Log level, Take over EW PvP, On-screen error log); the rest is the host's. The main menu shows everything.

| Section | Settings |
|---|---|
| **Test shortcuts** | Buttons, not settings (in a run only). They run as soon as you close the menu: **Go to the between-rounds stage now** · **Win the current round** · **Start a match** (host) · **Edit the draft pools** (anyone). Same as the dev panel's Fight tab. |
| **Audio** (0.3.18, your own) | **Music volume** 0–100 % (default 100; 0 = off; on top of the game's own Music volume) · **Noita's own music in fights**: Off while a song plays (default) / Keep it · **Show the song title** · **Music playback**: Sound loop (default) / Noita's music system *(restart; the volume slider then only switches it on/off)* |
| **Shield (block)** | Shield on/off · **Shield key** (0.3.28): Q (default), E, R, F, G, T, Z, X, C, V, Left Shift / Ctrl / Alt, Space, Caps Lock, middle mouse, mouse 4 / 5, right mouse - your own choice · Shield up time (ms, default **500** since 0.3.20) · Shield cooldown (s, default 3) · **0.3.20:** Duration upgrade (+600 ms per pick) · Cooldown upgrade (first) (750 ms) · Later cooldown upgrades (67 % of the one before) · Shortest gap (500 ms). All but the key are the host's and apply from the next match. |
| **Developer** | Developer tools · Log level · Take over EW PvP *(restart)* · Arena lighting: No fog / Fully bright / Vanilla *(restart)* · **All sight** (everything fully lit; instant) · **Arena brightness** 0–100 % (minimum light level, default 50 %; instant) · **Time of day**: Always noon (default) / morning / evening / night / Vanilla cycle · **Clear sky** (no fog or cloud darkening) · **On-screen error log**: Hidden (default) / Show each error once / Vanilla *(restart)* |
| **Match & fights** | Fight wins per orb (default 4, 1–6; also the host's −/+ in the waiting room) · Orbs to win (2 players / 3-4 players) · Replay draws · Result pause · Draft before fight 1 · **Spells offered per category** (default 2 = 12 spells) · **Spells picked per draft** (default 2) · **Freezing** · Spell draft / perk / card pick times · **Item pick** on/off and its time (0.3.20) · **Flasks each fight**: Water + random (default) / Water only / None (0.3.20) · **Wand editing**: Anywhere, any time (default, 0.3.19) / Only in the waiting room · Test window (max) · Countdown · Fight time limit · Sudden death close time · Zone damage · Auto-start next test fight · Next fight delay · Arena pool tags (`layer` = the nine Noita-layer maps, `natural` = all natural maps, `wild` = only wild arenas, `M,L` = by size; empty = every natural map) · Always use arena (an id, e.g. `layer_mines`) · Arena placement: Fresh spot each fight / Re-stamp one spot |
| **Custom perks** (0.3.20, the host's) | Child of the Deep: speed in water (+100 %), tentacle reach (90 px), lash every (12 tenths of a second), tentacle damage (100 %) · Mending Sigil: time to heal (8 s). Also the pool editor: Perks tab, right click a modded perk. |
| **Solo sparring** | Spawn sparring enemies (test fights; solo matches always have them) · Sparring enemy (Hiisi shotgunner / sniper / SMG gunner, fire mage, teleporting wizard, robot tank, zombie, Mixed) · Sparring enemies (max): one per free spawn point, at most this many |
| **Health & damage** | Health (25–1000) · Damage taken × (0.1–4) · Levitation seconds |
| **Spells** | Starter spell: Same random for all / Random per player / Fixed · Fixed starter spell id · Digger spell (Digging bolt / Digging blast / Luminous drill / Chainsaw) · Test spells (comma-separated ids) |
| **Wand 1 – Caster** / **Wand 2 – Digger** / **Wand 3 – Reservoir** | Capacity · Spells per cast · Cast delay (frames) · Recharge time (frames) · Max mana · Mana recharge · Spread · Projectile speed × · Shuffle |

**How values reach the game:**
- **Fights** read *Health*, *Damage taken*, *Levitation*, the timers and the zone **when each fight starts**.
- **Wands and spells** apply when you press **Give loadout** or **Give test spells**. Starting loadouts become
  automatic in Phase 4.
- **In multiplayer** the **host's** settings travel with every fight start, so everyone plays the same rules.

**Spell ids:**
- Look them up in `docs/generated/spell_catalog.md`, e.g. `LIGHT_BULLET` (Spark bolt), `BOMB`, `BOUNCE`,
  `HEAVY_BULLET`, `DIGGER`.
- `docs/generated/perk_catalog.md` lists perks.
- Unknown ids are skipped with a warning.

**Units:** 60 frames = 1 second. Displayed HP = internal × 25. The defaults are the vanilla-ish "standard"
preset from `docs/GAME_DESIGN.md` §5.

### 2.3 Noita developer build (`noita_dev.exe`) keys

| Key | Does |
|---|---|
| **F1** | List all debug keys |
| **F5** | Debug mode (inspector, more keys) |
| **Ctrl+R** | Reload pixel scenes: use it after re-importing an arena PNG |
| **Ctrl+P** | Profiler, for finding lag (e.g. big lava pools) |
| **F9 / Shift+F9** | Cycle the on-screen log level / clear the on-screen log. With Mod Settings → *On-screen error log* = **Hidden** (default) the red log never shows at all |
| **Alt+C** | Restart the game |
| **F2** | Screenshot |
| console window | Shows `print()` output, including every line starting with **`[noita_kilpakentta]`**, plus Lua/XML errors |

### 2.4 Optional helper mods

| Mod | Use |
|---|---|
| **CheatGUI** | Spawn spells, wands and perks; teleport |
| **Spell Lab Shugged** | Edit wands in-game |
| **Component Explorer** | Inspect any entity (needs unsafe mods + Noita Dear ImGui) |

Use them for testing only, not in real matches.

---

## 3. Tools outside the game (project folder)

Run these from the project folder. In VS Code most are also under **Terminal → Run Task → "NK: …"**.

| Purpose | PowerShell | Git Bash |
|---|---|---|
| Environment check (what's installed / linked / enabled) | `powershell -ExecutionPolicy Bypass -File tools\setup\check_env.ps1` | `powershell -ExecutionPolicy Bypass -File tools/setup/check_env.ps1` |
| Launch the dev build | `powershell -ExecutionPolicy Bypass -File tools\setup\launch_noita.ps1` | same with `/` |
| (Re)link the mod into Noita | `powershell -ExecutionPolicy Bypass -File tools\setup\link_mod.ps1` | same with `/` |
| Build all arenas from specs | `.venv\Scripts\python tools\arena\generate.py --all` | `.venv/Scripts/python tools/arena/generate.py --all` |
| Validate arenas + refresh previews | `.venv\Scripts\python tools\arena\validate.py --preview` | `.venv/Scripts/python tools/arena/validate.py --preview` |
| Check every spawn point and hazard orb as the game stamps them (spawns: inside the arena, room above, floor below, an open way to every other spawn; orbs: whole and sealed) | `.venv\Scripts\python tools\arena\check_spawns.py` | `.venv/Scripts/python tools/arena/check_spawns.py` |
| Rebuild the round-orb sprites and masks (only after changing the tool) | `.venv\Scripts\python tools\ui\make_orb_gfx.py` | `.venv/Scripts/python tools/ui/make_orb_gfx.py` |
| Rebuild the arena world (biome map, wild zones, waiting-room layout) after editing `tools/world/world_layout.py` | `.venv\Scripts\python tools\world\build_world.py` | `.venv/Scripts/python tools/world/build_world.py` |
| New canvas to hand-draw | `.venv\Scripts\python tools\arena\new_canvas.py my_map --size M` | `.venv/Scripts/python tools/arena/new_canvas.py my_map --size M` |
| Import a hand-drawn arena | `.venv\Scripts\python tools\arena\import_png.py arenas_src\hand\my_map.png --name "My Map"` | `.venv/Scripts/python tools/arena/import_png.py arenas_src/hand/my_map.png --name "My Map"` |
| Rebuild the spell / perk / item / creature catalogs (after editing `tools\data\*_rules.json`) | `.venv\Scripts\python tools\data\build_catalogs.py` | `.venv/Scripts/python tools/data/build_catalogs.py` |
| Check the mod's Lua | `.venv\Scripts\python tools\lint\check_lua.py` | `.venv/Scripts/python tools/lint/check_lua.py` |
| Make a test package for a friend: `dist\noita_kilpakentta-<version>-<date-time>.zip` with the mod and `README_FIRST.txt` (install, settings, joining, what to send back; text from `tools\setup\friend_readme.txt`). Runs the checks first, stamps the build into the mod (shown in game and compared between players), keeps only the newest zip of its kind. `-Open` shows it in Explorer; **`-NoMusic`** (0.3.18) leaves the arena music out (`...-nomusic.zip`). Restart your own Noita afterwards so you both carry the same build | `powershell -ExecutionPolicy Bypass -File tools\setup\package_mod.ps1 -Open` | same with `/` |
| Small water pools for the arenas (0.3.20): finds flat floor in every designed arena with little water and writes the pools the game stamps over it - re-run after regenerating an arena; `--preview DIR` pictures, `--clear ID` removes | `.venv\Scripts\python tools\arena\add_pools.py` | `.venv/Scripts/python tools/arena/add_pools.py` |
| Rebuild the custom perks' icons and the Mending Sigil (only after changing the tool) | `.venv\Scripts\python tools\ui\make_perk_gfx.py` | `.venv/Scripts/python tools/ui/make_perk_gfx.py` |
| Build the arena music from the songs in `music\` into the mod (needs FMOD Studio 2.01.05; `--check` only lists the songs, `--clean` takes the music out; see `music\README.txt`) | `.venv\Scripts\python tools\audio\build_music.py` | `.venv/Scripts/python tools/audio/build_music.py` |

Arena previews are PNGs in `arenas_src/previews/`. Open them to see a map before testing it in game.

---

## 4. Test scripts

Each step says what you should see. If you see something else, stop and write a change request.

### Solo tests (standalone mode: Entangled Worlds OFF)

**T0 · Smoke test: the mod loads**
1. Mods menu: EW off, Noita Kilpakenttä (dev) on. Mod settings → Developer tools ON. Launch `noita_dev.exe`
   and start a New Game.
   **Expect:**
   - the bottom-left message *"Noita Kilpakentta 0.3.16-dev active (solo) - dev panel is on the left"*;
   - the console shows `[noita_kilpakentta] standalone mode ...` and `local player spawned`;
   - the dev panel appears on the left, under the wand slots;
   - no red errors.
2. Open the **Info** tab. **Expect:** `Mode: standalone`, `Arenas: 19` (9 layer maps, 5 other natural maps, 5 wild
   arenas), and your tuning values.

**T1 · Loadout and tuning**
1. Player tab → **Give loadout**. **Expect:** your wands are replaced by **Caster** (6 slots, a starter spell:
   Spark bolt, Spitter, Bouncing burst or Energy sphere), **Digger** (4 slots, Digging bolt) and **Reservoir**
   (16 slots, empty, 1500 mana; 0.3.11). The wand tooltips match the Mod Settings values.
2. Mod Settings → Wand 1 → Cast delay 0, Capacity 10 → unpause → **Give loadout** again.
   **Expect:** the new values on the Caster.
3. Mod Settings → Spells → Starter spell **Fixed**, id `HEAVY_BULLET` → **Give loadout**.
   **Expect:** the Caster holds Magic bolt.
4. **Give test spells.** **Expect:** BOMB, BOUNCE and HEAVY_BULLET appear in your spell inventory.
   Put them into wands (wand editing works anywhere since 0.3.19).

**T2 · Training dummy**
1. **Spawn training dummy** → shoot it.
   **Expect:** "Dummy 1: last hit … | DPS(3s) … | total …" updates. The dummy never dies.
2. Compare a few spells' damage per second and note anything surprising.

**T3 · Arena preview (once per arena)**
1. Arenas tab → choose an arena → **Stamp here + go to spawn 1**. **Expect:**
   - the arena appears above you;
   - you stand at spawn 1, not stuck in rock and not falling;
   - **S1…S4** labels show.
2. Use **S2, S3, S4**. **Expect:** each spawn is standing room on solid ground.
3. Dig and bomb the **outer wall**. **Expect:** it doesn't break. Dig the interior: it breaks.
4. **Re-stamp.** **Expect:** dug terrain is restored.
5. Note anything ugly, unfair or too dark. The arenas have their own tests: natural maps T11, layer maps T14,
   wild arenas T12. (The old blocky "classic" maps and `my_arena` were archived in 0.2.3-dev, see
   `arenas_src/archive/README.md`.)

**T4 · Solo test fight against a sparring enemy**
1. Give yourself a loadout (T1). Fight tab → Sparring ON → **Start fight (random arena)**. **Expect:**
   - "Fight 1" with the arena name;
   - you're teleported high into the sky into the arena;
   - you're frozen and invulnerable for the countdown;
   - "FIGHT!"; then a Hiisi shotgunner appears on the far spawn.
2. Kill it. **Expect:** "You win!"; after about 5 s the next fight starts on a **different** arena.
3. **Stop test fights.** **Expect:** you're unfrozen and the camera is normal.

**T5 · Death without Game Over**
1. During a fight, let the enemy kill you, or press **Kill me**. **Expect:**
   - NO Game Over;
   - "Sparring partner wins";
   - you're parked on the arena roof, invulnerable;
   - the camera follows the enemy;
   - "Eliminated - spectating" shows.
2. The next fight starts. **Expect:** you're back at full HP and can move.
3. Outside any fight, press **Kill me**. **Expect:** "Death intercepted (no fight running) - healed". No Game
   Over.

**T6 · Sudden death and out-of-bounds**
1. Mod Settings → Fight time limit **15 s**, close time **10 s**. Start a fight with sparring OFF.
   **Expect:**
   - after 15 s, "SUDDEN DEATH";
   - a pulsing red rectangle shrinks toward the arena centre;
   - staying outside it hurts more the further out you are.
2. Stand in the centre. **Expect:** the zone ends as a small box. You survive inside it until it's tiny, then
   you take damage.

**T7 · Placement and rotation**
1. Arena placement **Fresh spot each fight** (0.3.10): start 4 fights. **Expect:** each in a different place of the
   empty world (the console: `host: fight N gets fresh spot k/140 at x .., y ..`); no old arena visible nearby.
2. Arena placement **Re-stamp**: fight, dig holes, start the next fight. **Expect:** same slot, fresh terrain.
3. Always use arena = `layer_mines` → start a fight. **Expect:** the Mines map every time.

**T8 · Lighting modes** (restart after each change)
1. **No fog** (default). **Expect:** the whole arena is visible: Noita lighting, warm lamps inside, and never
   darker than *Arena brightness* (0.2.1-dev was nearly black inside arenas; fixed in 0.2.2-dev).
2. **Fully bright.** **Expect:** no darkness at all.
3. **Vanilla** with *Arena brightness* 0 %. **Expect:** fog of war and darkness like the normal game. Tell Claude
   which default you prefer.

**T9 · Error log and error counter** (build 0.2.1-dev; restart after changing the setting)
1. Mod Settings → Developer → *On-screen error log* = **Hidden** (default). Restart, start a run, open the dev panel
   and press every Fight / Player / Arenas button once.
   **Expect:** no red text on the left of the screen, ever. If the mod hits an error, a red line
   *"Lua errors: N …"* appears under the panel title instead. The full `LUA ERROR in …` text appears once in the
   noita_dev console, and (solo mode) once in `logger.txt`. Send it to Claude.
2. **Start fight (random arena)** (this crashed in 0.2.0-dev). **Expect:** the fight starts: "Fight 1", countdown,
   "FIGHT!". No error counter.
3. Optional: set the log to **Vanilla**, restart. **Expect:** the old behaviour (F9 / Shift+F9 still work).

**T10 · Time of day**
1. Default (*Always noon*). Play a few minutes. **Expect:** the sky stays bright daylight; night never falls; no
   fog or dark clouds (*Clear sky* ON).
2. Info tab → **Time of day** button: click through morning / evening / night / Vanilla cycle.
   **Expect:** the sky changes right away; *Vanilla cycle* lets time run again.
3. Tell Claude whether noon is the right brightness for the sky arenas, or if another time looks better.

**T11 · Natural arenas** (`mossy_grotto`, `overgrown_ruins`, `frozen_hollow`, `sky_isles`, `old_mine`)
1. Arenas tab → each natural arena → **Stamp here + go to spawn 1**. **Expect for each:**
   - flowing, rounded rock instead of straight lines and blocks;
   - grass on top surfaces (snow in Frozen Hollow), moss on walls and ceilings, hanging roots, stalactites
     (icicles in Frozen Hollow), rough natural material edges;
   - a back wall behind the open space (cave rock / bricks / planks / ice), except **Sky Isles**, where the real
     sky and clouds show behind the islands;
   - a few hanging **vines** that sway (Mossy Grotto, Overgrown Ruins, Sky Isles);
   - spawns S1–S4 on solid ground.
2. **Expect no** sand or dirt pouring down from ledges right after stamping (a few grains are fine). Tell Claude if
   grass or soil slides off.
3. Burn some grass, roots or wooden beams with a fire spell. **Expect:** they burn (intended: fights change the
   arena).
4. Mod Settings → *Arena pool tags* = `natural` → T4-style fights. **Expect:** only natural maps (the nine layer maps carry the tag too), and the
   lamps stay lit after **FIGHT!** (0.2.0-dev removed them at FIGHT; fixed).
5. Tell Claude per map: looks good / looks bad / plays well / plays badly.

**T12 · Wild arenas: fights inside the game's own terrain** (experimental)
1. Walk down into the Mines (or teleport anywhere with CheatGUI). Arenas tab → choose **Wild: Mines & Coal Pits**
   (or any `wild_*`) → **Frame the terrain around me + go to spawn 1**.
   **Expect:**
   - a purple unbreakable frame (about 2 screens) appears around you; inside it the normal terrain stays as it
     was: plants, props, structures, liquids;
   - a carved central cave with tunnels to four spawn pods (small air pockets with a hard floor);
   - a small walled spectator box under the top of the frame;
   - enemies and loose items inside the frame are gone; lanterns, carts and other props stay.
2. **Use for next fight** on the wild arena → Fight tab → **Start fight on: wild_… HERE (frame around me)**.
   **Expect:** a normal test fight (countdown, sparring enemy, FIGHT!) in the natural terrain. When you die you wait
   in the spectator box.
3. **Start fight on: wild_…** (without HERE). **Expect:** you are teleported far away to one of the arena's world
   sites (e.g. Coal Pits at y ≈ 1856, Snowy Depths ≈ 3392, Jungle ≈ 7500+). The countdown waits while the terrain
   generates (up to ~15 s), then FIGHT!. Note how long it took and whether anything spawned inside.
4. Mod Settings → *Arena pool tags* = `wild` → let a few auto-next fights run. **Expect:** different sites each
   time; no Game Over; enemies that wander in are removed every ~2 s (sparring enemies stay).
5. Tell Claude: is fighting in real terrain fun? Too cramped or too open? Too dark underground? Which biomes are
   best? Do the carved tunnels look out of place?

**T13 · Visibility and the solid border** (0.2.3-dev)
1. Start any fight (or Arenas tab → **Stamp here**) on a natural arena, e.g. `layer_mines`.
   **Expect:**
   - the inside is clearly readable: about half brightness everywhere, brighter around the warm lamps
     (yellow circles in the preview PNGs);
   - around the arena a **thick solid wall** (dark rock, about 290 px left/right and 180 px above/below): no sky
     and no rock *background* anywhere around it;
   - digging, explosions, lava and acid don't harm the wall; **Long-Distance Cast**, teleport bolts and other tricks
     can't get you out (try them: Mod Settings → Spells → Test spells, e.g. `LONG_DISTANCE_CAST,TELEPORT_PROJECTILE`).
2. Click **All sight: OFF** next to the panel title. **Expect:** everything instantly fully lit. Click again: back.
3. Info tab → **Arena brightness [-10] / [+10]**. **Expect:** the darkest areas get darker / brighter right away
   (0 % = plain Noita lighting).
4. Get eliminated (or **Kill me**). **Expect:** you wait in a small sealed room inside the top wall; the camera
   follows the fight.
5. Do 3 fights in a row with *Arena placement* = **Re-stamp**. **Expect:** the back wall looks the same every time
   and no "huge area" lines appear in `logger.txt`.
6. Tell Claude your favourite *Arena brightness* value so it can become the default.

**T14 · Noita layer arenas** (0.2.3-dev) - Mod Settings → *Arena pool tags* = `layer`, or Arenas tab one by one:
`layer_mines`, `layer_coal_pits`, `layer_snowy_depths`, `layer_hiisi_base`, `layer_jungle`, `layer_vault`,
`layer_temple`, `layer_hell`, `layer_fungal`.
1. **Stamp here** each one. **Expect:** the game's own background of that layer behind the arena (Mines
   scaffolding, Coal Pits red caves, Snowy Depths icicles, Hiisi Base ice, Jungle greenery, Vault machinery, Temple
   brick panels, Hell's black voids, Fungal mushrooms) and the hazards of that layer:
   - Mines: oil pits, a toxic sludge sump, explosive gunpowder specks in the rock, explosive boxes, oil barrels,
     wooden mine supports;
   - Coal Pits: coal, red TNT seams in the walls, a flooded pit with **sea mines** floating, explosive boxes;
   - Snowy Depths: icicles, ice ledges, a frozen pond (break the ice), propane tanks, oil barrels;
   - Hiisi Base: steel rooms and catwalks, a toxic sludge vat, TNT stores, propane tanks, explosive boxes;
   - Underground Jungle: thick grass and bushes, roots, vines, water pools, oil barrel, explosive box;
   - The Vault: mossy and rusted steel rooms, glass, a toxic reservoir, acid in glass tanks, pressure/propane tanks,
     toxic barrels;
   - Temple of the Art: brick halls, pillars and arches, loose sand, a lava pit, burning torch stands;
   - The Work (Hell): hell rock, skull rock, end slime, red plants, a lava lake;
   - Fungal Caverns: blue fungus rock, glowing fungus, roots, acid gas clouds, acid mushrooms, water.
2. Shoot the explosive boxes, propane tanks and TNT seams. **Expect:** they explode like in the normal game.
3. Play a few sparring fights per map. **Expect:** spawns on solid ground, no spawn in a hazard, fights end normally.
4. Tell Claude per map: looks right for the layer? Too many / too few hazards? Fun?

**T15 · Arena world and the waiting room** (0.3.1-dev; 0.3.9: the only world - no World setting any more) -
**New Game**.
1. **Expect:** you appear in the middle of the game's Holy Mountain hall (the shop hall), held for a moment while it
   loads (well under a second), then free. The room is the **whole** shrine: the cave-like left end, the shop hall
   with two water tanks under the floor, and the right room - one continuous space with **temple brick all
   around**, no dark rock and no cut-off edges. No vanilla enemies, perks or shop items. Info tab:
   `World check: arena`.
2. Walk to the far right. **Expect:** the passage that goes up and over ends in brick: the **exit shaft is blocked**.
   Dig and bomb the walls: the outer brick never breaks through (the vanilla brick of the room itself can be
   damaged by big explosions - the room is repaired every time you come back).
3. Shoot your own feet with a bomb, stand in fire. **Expect:** no damage at all inside the temple.
4. Open the inventory. **Expect:** you can edit wands anywhere in the temple.
5. Shoot a statue (one per player, spread along the hall, labelled with the player names). **Expect:** red numbers
   rise above it; under it "last … dps … total …". It never breaks.
6. Dip the flask into a water tank, or drain one. **Expect:** within ~2 s both tanks are full again.
7. Dev panel → Fight tab → **Start fight (random arena)**. **Expect:** a normal fight in the void (thick walls
   around the arena). **Stop test fights** → you are back in the waiting room.
8. Arena pool tags = `wild` → fights. **Expect:** wild arenas teleport to zones of real Mines / Coal Pits /
   Snowy Depths / Jungle / Vault / Temple / Fungal terrain a few thousand pixels away.
9. Info tab → **Go to the waiting room** / **Rebuild waiting room**. **Expect:** teleport back / repaired room.
10. `logger.txt` after the session: **no** `Couldn't find function: spawn_all_perks` line any more.
11. (0.3.9) Continue an OLD save - one from before the mod, or a 0.3.8 "Normal world" run. **Expect:** a big red
    notice in the middle of the screen ("This game is not the Kilpakentta arena world ... start a NEW GAME"), no
    waiting room built into that world, Info tab `World check: other`; starts are refused.

**T16 · A solo match** (0.3.1-dev; arena world, in the waiting room)
1. At the top of the screen: *"Waiting room - click Ready..."*. Alone, **[Start match]** is there right away (the
   host never needs to click Ready; other players do). Or use the dev panel's **Start match**.
2. Click **[Start match]**. **Expect:** "The match begins" (first to 5 orbs - 4 fight wins complete an orb).
3. **Expect (loadout):** your inventory is replaced by exactly: the Caster wand (one starter spell), the Digger wand,
   the Reservoir wand (empty) and an **empty flask**; full HP. Fill the flask at a tank.
4. The opening draft starts (T17). After it, **FIGHT** on an arena against **3 Hiisi shotgunners** (one on every
   spawn point nobody uses), with the orb rows under the timer (T26).
5. Kill all three. **Expect:** after ~4 s the next fight on another arena. Win 4 fights in all. **Expect:** after the
   4th "You complete an orb!", back in the waiting room, then the round-end draft. **Not** after 2 or 3 wins: an orb
   is 4 wins (0.3.11; it was 2).
6. Lose a fight on purpose. **Expect:** the sparring enemies get the point.
7. Play to the end (or set Mod Settings → Match & fights → Orbs to win (2 players) = 1 first). **Expect:** "you
   wins the match!", back in the waiting room with the **standings**; Start match = rematch.
8. Dev panel → Fight tab during a match: *"Match running - fight"* and **Stop the match**. **Expect:** stopping
   returns everyone to the waiting room.
9. **Note:** the dev panel's **Start fight** buttons are *test fights* - endless practice, the wins just count up,
   no rounds and no drafts. Use a match for the full loop.

**T17 · The between-rounds stage** (0.3.1-dev) - quickest: Mod Settings → Test shortcuts → **Go to the between-rounds
stage now**, close the menu.
1. **Spell draft:** a panel in the middle: *"Spell draft - pick 2 (0/2)"*, **six columns** (Damage, Digging,
   Modifiers, **Combo**, Support, World) with **two spells each = 12 spells**, drawn like the spell cards in your inventory
   (the coloured card background of the spell type + the spell's own icon). Hover: name, description, uses.
   **Expect:** you can't move or open the inventory while it's open; the dev panel folds away.
2. Left-click two spells. **Expect:** green frames, *(2/2)*; a third click does nothing until you un-pick one.
   **[Confirm]** turns green → click it. **Expect:** both spells land in your inventory.
3. Before confirming, right-click (or **F** next to) a spell you did **not** pick. **Expect:** a blue frame
   (*frozen*). At the next draft (win a round): that spell is there again marked `*`, and the draft shows **2 fewer**
   spells (8).
4. **Perk:** three perk icons with names; click one (icon or name). **Wand upgrade:** three cards with the game's
   wand-stat icons ("+1 capacity", "-4 cast delay" ...); check that **every** wand's stats change (0.3.11; it was
   the Caster only).
5. Let a timer run out. **Expect:** "Time's up - picked at random" (the spell draft picks 2 for you).
6. **Test window:** "Test window - edit and try your wands, then click Ready (next fight in N s)". Click Ready.
   **Expect:** the next fight starts right away (or after 60 s).
7. After losing a round: **Expect:** *"+1 pick (round loser bonus)"* - pick 3 spells; perk/card show 4 offers.
8. Host **Skip this pick** (dev panel) / **[Skip]** (waiting room) during a pick: random picks for whoever hasn't.

**T18 · Test shortcuts** (0.3.1-dev; host)
1. Esc → **Mod settings** → *Test shortcuts* (top of the list). Click **[Go to the between-rounds stage now]**.
   **Expect:** the button shows *"queued - close this menu"*. Close the menu. **Expect:** a match starts if none was
   running, and the spell draft opens at once (even from the middle of a fight: you're taken to the waiting room,
   the fight counts for nobody). After the test window the match goes on with the next fight.
2. During a match fight: Mod settings → **[Win the current round]**, close. **Expect:** "Round N: you", the
   scoreboard shows one more round, then the round-end draft.
3. Same two buttons in the dev panel's Fight tab (**Draft now**, **Win this round**): **Expect:** the same, instantly.
4. In the main menu (not in a run) the shortcuts are greyed out.

**T19 · Loading times** (0.3.1-dev)
1. Start a match (or test fights) and time from the arena appearing to **FIGHT!**. **Expect:** the countdown
   (3 s), not 10-15 s. Between two fights of a round: the ~4 s result pause + the 3 s countdown.
2. Win a round. **Expect:** back in the waiting room within about a second (no long freeze at the arrival spot).
3. Props (barrels, boxes) and vines still appear in the arenas; the shotgunners appear on their spawn points
   (each one as soon as the ground there has loaded - never falling through).
4. With `noita_dev.exe`: the console shows `fight N: arena ready after 0.x s` and **no**
   `the ground around your spawn had still not loaded` warnings.

**T20 · The shield** (0.3.3-dev) - solo: Start match (or dev panel test fights), fight the 3 shotgunners.
1. In the fight, look under the hotbar (top-left): a small dark tile with the blue **Shield perk icon** and `Q`
   next to it (0.3.28; `RMB` before). **Expect:** your wands show normally in the hotbar (0.3.2 hid them); the tile is not there in the
   waiting room, and it hides while the inventory is open.
2. Press **Q** (0.3.28). **Expect:** the Shield perk's full circle of blue sparks around you for a moment, a sound;
   the slot lights up and shows `UP`, then the icon dims under a dark curtain that shrinks while the seconds count
   down (`3.7 s` ... ), then `Q` again. Pressing Q during the cooldown does nothing.
3. **Throwing (0.3.27: only with the shield set to the right mouse button):** with the default Q, right-click a flask
   - it is thrown as usual. With the shield key set to *Right mouse button*: right-click with a wand and with the
   flask in hand. **Expect:** nothing is thrown - at most a throw gesture; if the item does leave your hand it is back in your inventory at once (you may have to press its
   slot key to hold it again - tell me if that happens). In the waiting room, right-click throws as usual.
4. Let a shotgunner shoot at you and right-click just before the pellets arrive. **Expect:** the pellets fly
   straight back the way they came (sparks burst on the shield, a swap sound, the slot says `reflected!`) and hurt
   the shotgunner. Too early or too late: you get hit as usual.
5. Stand next to an explosion / in fire while the shield is up. **Expect:** no damage during the 0.3 s.
6. Your own spells: shoot while the shield is up. **Expect:** they fly out normally.
7. Mod Settings → Shield (block): Shield key = Q, Shield cooldown = 2. **Expect:** Q blocks, right-click throws
   again in fights, the HUD shows `Q`, the cooldown is 2 s (from the next fight).
8. Multiplayer (M-tests, later): A shoots B, B blocks. **Expect:** B sees the shot come back; A sees it come back
   and takes the hit; both see B's shield ring.

**T21 · The spell-pool editor** (0.3.2-dev; since 0.3.17 the **Spells** tab of the pool editor) - in the waiting room: **[Draft pools]** (top bar), or dev panel →
Fight → **Draft pools**, or Mod Settings → Test shortcuts → **Edit the draft pools**.
1. **Expect:** a panel like the game's spell book: tabs *Damage · Digging · Modifiers · Support · World*, a grid of
   spell icons in the Progress menu's boxes, you can't move while it's open, the dev panel folds away.
2. Hover a spell. **Expect:** name, description, *In the draft pool* / *Not in the draft pool*, its column, mana /
   uses. Banned and excluded spells (e.g. Nuke in World, the Ocarina notes in Modifiers) look dark with a small
   warning icon; the tooltip gives the reason ("instant arena wipe", "instrument").
3. Left-click a few spells. **Expect:** they go dark (out) / light up (in); a message under the panel says so; the
   count at the bottom changes.
4. Right-click a spell → **Move to: Support**. **Expect:** it disappears from this tab and shows up in Support with
   a small info icon; its tooltip says *Column: Support (rules: ...)*.
5. *All out* on Digging. **Expect:** a warning "Few spells in: Digging (drafts may show fewer)".
6. **[Close]**, then **Go to the between-rounds stage now**. **Expect:** the draft only offers spells that are in
   the pool, in the columns you chose (a spell you switched on that the game doesn't spawn yet can still appear,
   rarely). The Digging column is empty if you took them all out.
7. Restart Noita. **Expect:** your pool is still there. *Reset all* (click twice) → everything follows the rules
   again.
8. **Combo** tab (0.3.3-dev): spells with trigger / timer / expiration trigger, Add trigger / timer / expiration
   trigger, long-distance and teleporting cast, and every multicast and formation (Double spell ... Pentagram).

**T22 · Wand editing in the waiting room is safe** (0.3.3-dev; the 0.3.2 "insignia + wand replaced" report)
1. In the waiting room, open the inventory (Tab/I) and move spells around for a while, also over the top middle of
   the screen. **Expect:** the waiting-room bar shows *"(close the inventory to use these buttons)"* instead of its
   buttons, the dev panel says *"(folded while the inventory is open)"*; nothing starts, no wand is replaced.
2. Close the inventory, click **[Start match]** once. **Expect:** it turns into *"[Click again: start - inventories
   are replaced]"* (orange) for 3 s; it only starts on the second click.
3. Esc → Mod settings. **Expect:** the **Test shortcuts** and **Shield (block)** sections are there (0.3.2's
   settings file failed to load, so they were missing). `logger.txt` has no `Error loading lua script ... settings.lua`.

**T23 · Sparring enemies spawn inside the arena** (0.3.3-dev) - solo test fights or a match, at least 8 fights,
different arenas (Arena pool tags empty).
1. Every fight: **Expect:** 3 shotgunners appear **on the spawn points** inside the arena, within a few seconds of
   FIGHT!. None in the walls, none falling out, none outside.
2. Dev panel status line: *"sparring 3 alive, 3 to beat"*, counting down as you kill them; **You win!** only when the
   last one really died (not earlier).
3. Fights 5-8 (0.3.10: each in a fresh spot). **Expect:** no leftover enemies from earlier fights show up.
4. With `noita_dev.exe`: the console shows `sparring: shotgunner spawned at ...` three times per fight; tell me if
   you ever see `left the arena`, `vanished without dying` or `no usable spawn point` (the mod fixed it, but I want
   to know where).
5. Players too: you always start on your spawn point; if an arena loads slowly you are held there with *"Waiting for
   the arena to load..."* instead of falling.

**T24 · Hazard orbs: Acid Orchard and Lava Lanterns** (0.3.4-dev) - solo. **Restart Noita first** (a new material
and two new maps are only read at startup).
1. Dev panel → **Arenas** → *next >* until **Acid Orchard** → *Stamp here + go to spawn 1*. **Expect:** a wide open
   jungle hollow with 10 glass orbs of green acid: 4 hanging from the canopy on roots, 2 on spires, 2 under the high
   islands, 2 half sunk into the side walls. Dev panel **Fight** tab: *"10 orbs: 10 whole, 0 broken, 0 loading"*.
2. Shoot one orb with any wand (a spark bolt is enough). **Expect:** the whole glass ring breaks at once (broken glass
   falls, a glass-break sound, a few shards fly) and all the acid pours out and eats down through the ground below.
   Fight tab: *"9 whole, 1 broken"*.
3. Shoot another orb on its **top** edge. **Expect:** it shatters at once too (not just a small hole).
4. Watch the acid for ~20 s. **Expect:** it eats jungle ground, islands and plants, but not the arena's outer wall and
   not the glass of other orbs.
5. Leave the other orbs alone for 30 s, also standing right next to one. **Expect:** none breaks by itself.
6. *Re-stamp (reset terrain)*. **Expect:** every orb whole again (*"10 whole"*).
7. **Lava Lanterns:** steps 1-6 again (lanterns hanging on chains, 2 braziers on columns, lanterns under the floating
   slabs). **Expect also:** lava doesn't melt the hall's rock and little catches fire; lava that reaches a mesa pool
   turns into rock with a burst of steam.
8. Real fights: Mod Settings → *Arena pool tags* = `orbs`, then dev panel test fights (or Start match), at least 4
   fights. **Expect:** only these two maps; every fight starts with all 10 orbs whole. The shotgunners' bullets can
   break orbs too - that's intended.
9. Tell me how it plays: too many or too few orbs? Too fragile (stray shots pop them all early) or not fragile
   enough? Is the acid too strong, the lava too weak?
10. After the session: `logger.txt` has no `Couldn't find function: spawn_portal` (the only error in the 0.3.3 test).
11. With `noita_dev.exe`: the console shows `orbs: watching 10 in acid_orchard` when the arena is stamped and
    `orbs: #N (acid) shattered at x,y (k of n probes open)` for each broken orb. If an orb ever shatters without being
    hit, send me that line.

**T25 · New match on a chosen map** (0.3.5-dev) - solo.
1. Esc → Mod settings → **Test shortcuts**. **Expect:** at the top *"Map: Random (arena pool)"* and *[pick from a
   list]*, then *[Start a new match on this map]*.
2. Click the Map line a few times (right click goes back), or open the list and click **Lava Lanterns**.
3. Click **[Start a new match on this map]**, close the menu. **Expect:** within a second *"The match begins"*, the
   starting loadout, then - behind a short black fade - fight 1 on Lava Lanterns, no opening draft. Try it in the
   middle of a fight, of a draft and in the waiting room: the old match just ends (no result, no trip to the waiting
   room in between).
4. Play on (or use *Win the current round*). **Expect:** every fight of that match is on Lava Lanterns.
5. Dev panel → **Arenas** → pick another map → **New match on this map**. **Expect:** the same, on that map.
6. (0.3.10) The Map only applies to *Start a new match on this map*: a normal **Start match** shuffles the arenas
   whatever the Map says. Set Map back to **Random**: the next new match uses the arena pool again. (A running match keeps its map: the
   setting is read when a match starts; test fights read it every fight.)

**T26 · Round orbs and smooth transitions** (0.3.5-dev) - a solo match (Start match, or T25).
1. In a fight. **Expect:** under the timer at the top centre two rows of small orbs: *You* (blue) and *Sparring*
   (red), 5 each (= the orbs that win the match). Unfinished orbs burn with the game's orb flame and are dark inside.
2. Win a fight. **Expect:** about 1 s later the screen dims and the big orb board appears - *"You win the fight"*,
   the first quarter of your current orb (bottom left; 0.3.11) fades in with a small flash and a chime. About 3 s
   later the screen fades to
   black and fades back in on the next arena during the countdown: no visible teleport, no *"Loading arena"*. FIGHT!
   still comes when the countdown ends.
3. Win the fourth fight of the round (0.3.11: 4 wins per orb, filling bottom-left, top-left, top-right, bottom-right).
   **Expect:** *"You complete an orb!"* - the last quarter fills, the orb flashes, its flame goes out (a solid orb)
   and the game's orb sound plays; the sparring row's unfinished orb, if it had any quarters, goes dark. About 5 s later: fade to black → the waiting room → fade in → the draft.
4. Lose a fight (let the shotgunners kill you), also the deciding fight of a round. **Expect:** no Lua error (0.3.4:
   *"LUA ERROR in fight update ... attempt to index local 'f' (a nil value)"*); you spectate, then the board shows
   *"The sparring enemies win the fight"*.
5. In the waiting room. **Expect:** above your statue a row of small real orbs - completed ones solid blue, the next
   one burning with rising blue sparks - and above the second statue spot the sparring enemies' row (red, red
   sparks) labelled *Sparring*. After winning an orb, the new one plays the game's orb sparkle and sound once.
6. Win the match (or *Win the current round* until it is over). **Expect:** the final board *"You win the match!"*
   for about 6 s, then fade → the waiting room.
7. Mod settings → Match & fights → *Result pause* (between fights) and *Orb complete pause* (after a completed orb)
   set how long the board stays.
8. Tell me: is the board too long or too short? Are the orbs readable (built quarters bright, the rest dark)? Does the
   screen ever stay black longer than an arena takes to load? Any sound missing?
9. With `noita_dev.exe` and Mod settings → Developer → log level *Debug*: the console shows
   `transition: point board (winner ...)`, `... round board ...`, `... match board ...`.

**T27 · The XL arenas: Drowned Colosseum and Worldroot** (0.3.6-dev) - solo; restart Noita first.
1. Mod settings → Test shortcuts → Map: **Drowned Colosseum** → *Start a new match on this map*. **Expect:** a vast
   cavern with an ancient colosseum: stepped stands on both sides, ruined temple fronts with lava braziers on top,
   a stone arch over a flooded pit with a spire (two more braziers), oil chandeliers on long chains, floating
   masonry ledges, a tunnel through each side's stands from the temple down to the pool, oil barrels by the
   pool, explosive crates on the second tier. You always spawn standing (temple tier or third tier), and from the
   temple spawns you walk out under the pillars without digging (gaps at the pillar bases).
2. Combos: shoot an oil chandelier over the pool (the oil should float on the water), then a brazier above it or any
   fire spell. **Expect:** the oil burns on the water; jumping in the pool puts you out.
3. Map: **Worldroot** → new match. **Expect:** a giant tree in a glowing mushroom cave: three branch levels, a root
   tunnel under the trunk, a hollow heart with two lava embers, toxic green fruit hanging under the branches, blue
   mushroom platforms and grassy ledges on both sides, spring pools in the corners.
4. Shoot a fruit: **Expect:** toxic sludge pours down. Shoot an ember in the heart: **Expect:** lava inside the
   trunk, the tree starts burning (tell me how bad the fire gets - it is a lot of wood).
5. Both maps: play 2-3 fights each. **Expect:** no visible loading after the fade; arenas show completely; tell me
   how the size feels (too big? too slow to find each other?) and whether it lags anywhere (fire, oil, sludge).
6. Normal map rotation still works (Map: Random) and nothing from an old arena shows up next to an XL one (the four
   arena slots in the sky are now further apart).

**T28 · The Warden's Bowl (the rocket turret)** (0.3.7-dev) - solo; restart Noita first.
1. Mod settings → Test shortcuts → Map: **The Warden's Bowl** → *Start a new match on this map*. **Expect:** a quarry
   bowl with a Hiisi rocket tank (IT-Tankki) on a dark plinth at the bottom centre, you on one of four ledges arcing
   around it, a split stalactite over the middle, a tunnel under the plinth, propane tanks on the floor.
2. During the countdown: **Expect:** the tank does nothing yet. At FIGHT!: it fires a homing rocket about every 2 s
   at the nearest player it can see (0.3.12: no laser sight before a shot any more - see T32 step 6).
3. **Expect:** the rockets chase you for several seconds (not just a short hop); ducking behind rock makes them hit
   the rock; each blast digs a small hole.
4. Shoot the tank, dig at its plinth, throw a bomb at it. **Expect:** nothing happens to it - immune, never moves off
   its plinth, the plinth doesn't break.
5. Win or lose the fight. **Expect:** the tank disappears with the fight's end (no rockets during the orb board);
   the next fight (same map) has a fresh one.
6. With `noita_dev.exe`: `turrets: 1 in fight N` and `turrets: #1 placed at x,y`. Dev panel **Fight** tab:
   *"turrets: 1/1 placed, N rockets here (firing)"*. Tell me if you ever see `turrets: #1 vanished - placed again`.
7. Tell me how it plays: rockets too frequent, too strong, too slow? Do they get stuck on the plinth? Is any ledge
   completely safe from it?

**T29 · Casting through the HUD; wands kept** (0.3.8-dev) - solo, dev panel on (Mod Settings → Developer tools).
1. Start a match (or Mod Settings → Test shortcuts → *Start a new match on this map*). In a fight, put the cursor on
   the orb row at the top centre, then on the timer line above it, and hold fire. **Expect:** the wand fires.
2. The same over the shield tile under the hotbar and over the kill-feed lines at the top right. **Expect:** fires.
3. Let a fight run into sudden death (Mod Settings → *Fight time limit* low, e.g. 20 s, makes it quick). While the red
   zone edge closes in, sweep the cursor across the whole screen, over the red lines too, holding fire. **Expect:**
   the wand fires everywhere. In the waiting room, aim at a training dummy's "shoot me" label and at the damage
   numbers. **Expect:** fires.
4. Open the dev panel on the Arenas tab, then start a fight. **Expect:** at the countdown the panel folds to its
   title line with *"(folded for the fight - a shot aimed here would press its buttons; [+] opens it)"*; shooting
   across where its buttons were only shoots. Click [+]: it opens for this fight. Back in the waiting room it is open
   on the Arenas tab again.
5. Start a match the normal way (waiting room → *Start match*, two clicks). **Expect:** the line *"Match start: your
   inventory was replaced with the starting wands"*, once. Pick in the opening draft, put the new spells on your wand
   in the test window, click Ready. **Expect:** in fight 1 the wand is exactly as you built it, and no second
   "inventory was replaced" line appears.
6. During that match: Mod Settings → Test shortcuts → Map: another map → *Start a new match on this map*.
   **Expect:** fight 1 of a new match on that map, orbs reset, the line *"New match on a chosen map - you keep your
   wands and items"*, and your wands and spells unchanged. The same with dev panel → Arenas → *New match on this map*.
7. If a wand still gets replaced anywhere, tell me which line appeared at the bottom left right then (or none), and
   what you clicked or did just before.

**T30 · The Healing Nexus (the heal fountain)** (0.3.8-dev) - solo; restart Noita first.
1. Mod settings → Test shortcuts → Map: **The Healing Nexus** → *Start a new match on this map*. **Expect:** a jungle
   cavern with a big temple-brick font hanging from the ceiling in the middle, a mound under it, a shelf from each
   wall; you on one of four spawns (high or low by a side wall).
2. During the countdown the font is dry. At FIGHT!: **Expect:** green healing bolts rain from its spout onto the
   mound, about 6 a second, landing in a narrow stream; they leave no holes in the mound.
3. Get hurt (let a sparring shotgunner hit you a few times), then stand on the top of the mound right in the stream
   for 5 s. **Expect:** about +40 HP (8 HP/s; less a step to the side). Tell me the numbers you see.
4. Raise the shield (Q) in the stream. **Expect:** the bolts are not reflected; they keep falling.
5. Walk each tunnel: from a high spawn along the shelf, into the gap near the wall, down the zig-zag and out of the
   shelf's underside onto the stepping ledges - and back up (levitate between the ledges). **Expect:** you fit
   everywhere without digging.
6. Let the fight reach sudden death (Mod Settings → *Fight time limit* 20 s helps). **Expect:** the fountain sputters
   for about 3 s, then *"The healing fountain runs dry"* and no more bolts while the zone closes.
7. Win/lose, next fight on the same map. **Expect:** dry during the countdown again, flowing at FIGHT!.
8. Tell me how it plays: is ~8 HP/s the right "safe but killable"? (Mod Settings → Match & fights → *Healing
   fountain* changes it at the next fight.) Does anyone camp the stream unbeatably? Can you reach the mound top fast
   enough from the low spawns?

**T31 · Upgrades on every wand, the Reservoir, orbs in quarters** (0.3.11-dev) - solo.
1. Mod settings → Match & fights. **Expect:** *Fight wins per orb* = **4** (a saved 2 was moved to 4 once), *Orbs to
   win* 5 / 3.
2. Start a match the normal way (waiting room → *Start match*). **Expect:** the banner *"The match begins - first to
   5 orbs - 4 fight wins complete an orb"*; your inventory: **Caster**, **Digger**, **Reservoir** (gold, ornate,
   empty) and the empty flask. The Reservoir's tooltip: 16 slots, mana 1500, mana charge 20, recharge 2.00 s, cast
   delay 0.33 s.
3. Opening draft → the wand upgrade. **Expect:** the panel title *"Pick a wand upgrade (all your wands)"*. Pick
   **+1 capacity** if offered. **Expect:** Caster 7, Digger 5, Reservoir 17 slots. Any other card changes every wand by
   the same step - check two wands' tooltips.
4. Test window: put spells on the Reservoir and fire until its mana is low (it refills very slowly). Click Ready.
   **Expect:** at the fight's countdown the Reservoir's mana is full again (every fight starts with full wands).
5. Win a fight. **Expect:** on the orb board the **bottom-left quarter** of your orb fades in. 2nd win: the top-left
   quarter (the left half is full); 3rd: top-right; 4th: bottom-right → *"You complete an orb!"* → the waiting room →
   the draft. **No** draft after 2 or 3 wins.
6. Let the sparring enemies win a fight or two meanwhile. **Expect:** their quarters on their (red) row; when you
   complete your orb, their quarters go dark again.
7. **Expect:** the same quarters in the small orbs at the top centre during fights and in the orbs over the statues
   in the waiting room.
8. Tell me: are the quarters easy to read at the top centre? Is the Reservoir fun, too strong, too weak? (Mod settings →
   *Wand 3 - Reservoir* changes it at the next match start or *Give loadout*.) Does the match feel too long?
   (*Orbs to win (2 players)* = 3 shortens it; *Fight wins per orb* = 2 brings back halves.)

**T32 · No explosions on loading in, no sealed spawns, every shotgunner at FIGHT!** (0.3.12-dev) - solo.
1. Mod settings → Test shortcuts → Map: **The Warden's Bowl** → *Start a new match on this map*. Watch the arena as
   it fades in and through the countdown. **Expect:** the propane tanks stand on the floor, whole - nothing explodes,
   no fireball at the start. Same on the other maps with props (Map shortcut): **Fungal Caverns** (acid mushrooms),
   **Coal Pits** (TNT crates, sea mines), **Hiisi Base** (crates, propane tanks), **The Vault** (pressure and propane
   tanks, radioactive barrels), **Snowy Depths**, **Underground Jungle**, **Mines**, **Drowned Colosseum** (barrels,
   crates) and **Temple of the Art** (torch stands).
2. Shoot a propane tank or a crate. **Expect:** it still explodes when *you* hit it - only the loading-in blasts are
   gone.
3. Sealed spawns: start a new match on each of **Fungal Caverns, Snowy Depths, Mossy Grotto, Old Mine, Overgrown
   Ruins** (Map shortcut), and look at where you and each shotgunner start. **Expect:** nobody stands in a closed
   bubble of rock; from every spawn you can walk, fly or swim to the others without digging. Old Mine: the support
   posts hang from their beams (walk under them), the shaft platforms are side ledges, and the upper walkway has a
   hatch at each shaft. Spawns moved on these maps: two of them are new spots.
4. Wild Surface (dev panel Arenas tab → *Start fight on: wild_surface*, a few times): **Expect:** a cave and tunnels
   join the four spawn pockets even where the frame sits in a hillside.
5. Shotgunners: a solo match on a big 4-spawn map (Warden's Bowl, Drowned Colosseum, Worldroot). **Expect:** all
   **3** shotgunners stand on their spawn points at FIGHT! (dev panel: *"sparring 3 alive, 3 to beat"* right away), not
   one at a time. With `noita_dev.exe`: `sparring: 3 spawn points kept streamed in for fight N` at the countdown and
   three `sparring: shotgunner spawned at ...` lines within a second or two of FIGHT!.
6. The Warden (solo): **Expect:** a rocket about every 2 s while it can see you, none while you hide behind rock. Tell
   me if you miss the old laser sight before each shot - I can add a warning flash.
7. After the session: `logger.txt` has no `PhysicsBody out of bounds (physics_torch_stand.xml)` line (the last test's
   only engine complaint - a torch stand blown out of the arena).

**T33 · Bouncing Saw Prism: endless Giga discs, temple brick** (0.3.13-dev) - solo; **restart Noita first** (the
materials changed).
1. Mod settings → Test shortcuts → Map: **Bouncing Saw Prism** → *Start a new match on this map*. **Expect:** a
   diamond hall of Holy Mountain brick: an inner box with open corners, a fin from each wall pointing at the box's
   corners, a small stone prism in the middle, a spawn ledge in each of the four tips (your purple marks). Nobody can
   see anyone else at FIGHT!.
2. FIGHT!, then ~1 s: **Expect:** a Giga disc shoots out of the upper left of the inner box (your grey saw mark),
   with its saw sound, and bounces off every wall it meets - never slowing down, never flying back like a boomerang,
   never digging into the brick.
3. Wait 30 s (dev panel Fight tab: *"saws: N disc(s) bouncing, ..."*). **Expect:** a second disc from the same spot,
   a third after 60 s, and so on. They keep their full speed the whole fight.
4. Touch one (or let a shotgunner walk into one). **Expect:** a big hit (~60 HP) plus the blade while it passes -
   usually death; the disc carries on through you. Raise the shield into a disc: **Expect:** no damage while the
   shield is up, and the disc keeps its course (it is not bounced back).
5. The brick: Digging bolt / Digging blast / explosions. **Expect:** the brick doesn't break. A **black hole** or the
   **Luminous drill** (put one on a wand in the test window or with the dev tools): **Expect:** they cut through
   it as in the Holy Mountain. A black hole that reaches the solid border behind it stops there (0.3.13: the border is
   now safe from black holes too).
6. The fight ends. **Expect:** every disc disappears with the fight's end; the next fight on this map starts again
   with one disc.
7. With `noita_dev.exe`: `saws: 1 spawner(s) in fight N`, then `saws: disc 1 launched at x,y` (and 2, 3...). Tell me
   if you ever see `saws: disc K vanished - launched again`.
8. The Healing Nexus (solo, Map shortcut): **Expect:** the font rains from FIGHT! as before; the log has
   `fountains: #1 raining (camera near)` or `(area loaded)`.
9. Tell me how it plays: too deadly (a touch kills - I can add a damage setting), too many discs too soon, or too few?

**T34 · Flooding Grounds: the polymorphine flood, polymorph, the oil tank, the sea mines** (0.3.14-dev) - solo.
1. Mod settings → Test shortcuts → Map: **Flooding Grounds** → *Start a new match on this map*. **Expect:** a big map
   (about 3 × 4 screens). You start on a jungle hilltop by a side wall or on the jungle floor by the central mound.
   Five ornate temple-brick platforms in the middle, a long temple pipe from each side wall with a grassy bank over it,
   a mine hanging from the ceiling (timbered tunnels, a big tank in its middle), two sea mines on chains under the
   mine's two lower tips.
2. FIGHT!, then wait ~10 s. **Expect:** *"The pipes burst - chaotic polymorphine floods the grounds!"*; the liquid gushes
   out of both pipe mouths, splashes over the upper platforms and pools on the floor. It keeps coming for 60 s, then
   stops: by then the floor and the central mound are under, the hilltops and the platforms stay dry. Dev panel:
   *"streams: 2 magic_liquid_random_polymorph - pouring, N px poured here"*.
3. Touch the liquid. **Expect:** you turn into a random creature (the game's chaotic polymorph); dev panel *"polymorph:
   you are a ..."*. 10 s after you leave the liquid you are yourself again, with your wands and the HP you had. The
   sparring shotgunners never turn.
4. As a creature, get killed (a shotgunner, a sea mine blast, the flood plus a blast...). **Expect:** you turn back at
   once and are eliminated (spectator box); the feed says who killed you; the next fight starts normally. Log:
   `polymorph: ending it (killing blow)`, then `eliminated (killer: ...)`.
5. The oil tank: get up into the mine - stand on a sea mine and levitate into the gap between the mine's two tips, or
   fly in at a tunnel's side opening. The tank is in the middle, a wooden column on each side facing a shaft. Set a
   column on fire or blast it. **Expect:** the oil pours into the shaft and down the tunnels, out through the gap
   between the tips (burning if lit). The brick above and below the tank doesn't break.
6. The sea mines: stand on one. **Expect:** you can stand on it (it swings a little; the chain holds). Shoot it (a
   couple of hits) or set it on fire. **Expect:** a big blast that spills burning liquid; it stays gone for the rest
   of the fight and is back in the next one. Log: `seamines: #1 went off here - telling the others`.
7. Stay a creature until the fight ends (e.g. win as one). **Expect:** you are back in your own body when it ends,
   protected; the waiting room and the next fight work as usual.
8. Start a match on any other map. **Expect:** no polymorph there, as before.
9. Tell me: how fast and how deep the flood is, whether the creatures are fun or broken, whether you got up into the
   mine, and how the map looks (pipes, platforms, the mine, the jungle).

**T35 · Flooding Grounds reworked (the mine, the pipes, the gap) and the 3-minute timer** (0.3.15-dev; this version is back in 0.3.17-dev, CR-049 - the 0.3.16 tile-generated mine is archived) - solo.
1. Start Noita (the mine's back wall is painted in while the game starts), then dev panel → **Info**. **Expect:** a line
   *"Back wall flooding_grounds: game picture painted in (239308 px, 6 tiles)"*. With `noita_dev.exe` the console
   also has `back wall: flooding_grounds - 239308 px of data/weather_gfx/background_coalmine.png painted into 6 tiles`.
   If it says *"own wall only"*, send me that line (the map then shows a plain dark rock wall in the mine instead).
2. Mod settings → Match & fights → **Fight time limit**. **Expect:** 180 s (moved from 120; a value you set yourself
   stays).
3. Map: **Flooding Grounds** → *Start a new match on this map*. Fly up to the mine. **Expect:** behind its tunnels the
   Mines' own dark blue-grey cave wall with faint wooden scaffolding (no planks); here and there a dark wooden support
   frame (two posts and a beam) standing in a passage, which you pass in front of; outside the mine the jungle
   background as before. Dig into the mine's rock: the same Mines wall is behind it.
4. Explore the mine. **Expect:** lumpy, uneven tunnels like the Mines, no straight bands:
   - a doorway in the face of each of the mine's three steps (the top one is high: fly to it from the upper part of
     the bank);
   - from the top doorway, a gallery to a tall hall over the tank (with a plank to stand on), and two small lofts up
     under the roof reached by chimneys;
   - a middle gallery from the second doorway to the shaft beside the tank, and a short low gallery from the third;
   - the shaft (plank ledges on its wall) goes down to a chamber under the tank, over the gap between the two tips.
   You get everywhere without digging.
5. Burn or blast a tank column. **Expect:** the oil runs down the shaft beside it into the chamber under the tank and
   out through the gap between the tips - nowhere else.
6. The pipes. **Expect:** narrow, a little over twice your height inside; you can walk in. At 10 s the polymorphine
   still gushes out of the mouths and floods the bottom as in T34.
7. Above the pipes. **Expect:** a much bigger gap between the bank over each pipe and the mine: about 150 px under the
   tips, 185-250 px further out (it was about 70-130).
8. Any fight, any map. **Expect:** the HUD timer at the top starts at **3:00** (was 2:00); *"SUDDEN DEATH - the zone is
   closing!"* when it runs out.
9. Start a match on **Mines** or **Old Mine** (they use the same Mines wall everywhere). **Expect:** their background
   looks as before.
10. Tell me: does the mine look like the Mines now? Are the pipes the right size and the gap big enough? Is the top
    doorway too high to reach?

**T36 · Upgrades, the perk and upgrade pools, max HP that lasts, refills, the first draft, the match end** (0.3.17-dev) - solo; **restart Noita first** (the perk catalog changed).
1. Dev panel → **Player** tab. **Expect:** two new lines under the HP line: *"Upgrades: none"* and the speeds
   *"run 154  walk max 57  fly x 52  fly up 95  fly mult 20.0"*.
2. Waiting room → **[Draft pools]** (it was *Spell pool*). **Expect:** three tabs at the top - **Spells** (as before),
   **Perks**, **Upgrades**.
   - **Perks:** every perk's icon in the spell-book grid. **Glass Cannon** is greyed out with a yellow mark; its
     tooltip says *"Not in the perk pool - out of the pool by default"*. Banned perks are greyed out with a red mark.
     Click a perk: it goes in / out (a line under the window says so).
   - **Upgrades:** two lists. *Wand upgrades - every wand you carry*: 7, with **-4 spread** greyed out and marked.
     *Player upgrades - you, for the whole match*: +75 max HP, +15% move speed, +20% fly speed, +1 s levitation,
     -0.75 s shield cooldown, +0.3 s shield. Click a name or its box to switch it.
   - Close it and open it again. **Expect:** your changes are still there. Put everything back with each tab's
     **[Reset all]** (click twice).
3. **Start match** (solo, two clicks). **Expect:** *"New game: perks and upgrades reset, your inventory was replaced
   with the starting wands"*; the spell draft says **pick 3** and *"first draft of the match"*. Pick 3.
4. The perk pick: no Glass Cannon. The upgrade pick is now titled **"Pick an upgrade"**; under each tile *"all your
   wands"* or *"you"*. Hover a player upgrade. **Expect:** its real numbers, e.g. *"Max HP 100 -> 175"*. If **+75 max
   HP** is offered take it. **Expect:** HP 175/175 at once (Player tab: *"HP 175 / 175"*, *"Upgrades: HEALTH x1"*).
   - To get upgrade picks quickly: Mod Settings → Test shortcuts → **Go to the between-rounds stage now** (spells,
     perk, upgrade, test window) - repeat it as often as you like. To be offered a particular upgrade, switch the
     others out in the Upgrades tab first.
5. Take **+15% move speed** twice, **+1 s levitation**, **-0.75 s shield cooldown** and **+0.3 s shield**. **Expect:**
   Player tab *"Upgrades: MOVE_SPEED x2, FLIGHT x1, SHIELD_COOLDOWN x1, SHIELD_DURATION x1"* (plus HEALTH if you have
   it) and *"run 200  walk max 74 ..."* (+30%); walking is visibly faster; levitation 4.0 s.
6. A fight (the match goes on after the test window). **Expect:** you start it with your full max HP (175 with the
   Health upgrade - not 100) and 4 s of levitation; your shield stays up longer (0.6 s) and the shield tile's cooldown
   runs 3.25 s instead of 4. Win or lose: the next fight starts with the same max HP.
7. **Extra Health**, the perk from the bug report: Perks tab → **[All out]**, then click **Extra Health** in. Go to the
   between-rounds stage; the perk pick offers only it - take it. **Expect:** max HP ×1.5. Play two fights. **Expect:**
   still the same max HP at the start of each (it used to drop back to 100). Perks tab → **[Reset all]** afterwards.
8. **Refills:** Mod Settings → Spells → *Test spells* `BOMB`; dev panel **Give test spells**, put the bomb in a wand,
   use all 3. Test shortcut **Win the current round**. **Expect:** back in the waiting room the bomb has 3 uses again;
   console: `waiting room: 1 limited-use spell(s) refilled`. Use them up in the test window: the next fight starts
   with 3 again (`fight N: 1 limited-use spell(s) refilled`).
9. **The match end:** Mod Settings → Match & fights → *Orbs to win (2 players)* **1** (solo counts as 2 players).
   Start a match, then **Win the current round**. **Expect:** after the final orb board, in the waiting room: *"You won
   the match!"*, **[Continue: first to 3 orbs]** (green) and **[New game]**.
   - **Continue.** **Expect:** *"The match goes on - first to 3 orbs"*, then the draft; your upgrades, perks, wands and
     orb stay (Player tab), the orb rows show 3 orbs. Win the round twice more (shortcut).
   - **[New game]** → *Click again: new game - everything resets* → click. **Expect:** *"New game: perks and upgrades
     reset ..."*; perk icons gone from the top right, Player tab *"Upgrades: none"*, HP 100/100, *"run 154 ..."*,
     levitation 3.0 s, the starting wands, and the opening draft offers 3 picks again.
   - Put *Orbs to win (2 players)* back (5).
10. With Unlimited Spells (switch only it in, take it): your bombs show no number and keep none at the next fight's
    start (they used to go back to 3 every fight).
11. Tell me: are the upgrade sizes right? Is the Upgrades tab clear? Anything in the pool editor in the way?

**T37 · The new panels, the orbs at a fight's start and on Tab, fight wins per orb, the shield, Homing Shots out**
(0.3.18-dev) - solo; **restart Noita first** (the perk catalog and the orb pictures changed).
1. Mod Settings. **Expect:** *Developer → Developer tools* is OFF (0.3.18 switches it off once for everyone) - switch
   it ON. *Shield*: up time 750 ms, cooldown 3 s. A new **Audio** group at the top (Music volume 100 % ...).
2. **The dev panel** (left, under the shield tile). **Expect:** a dark framed panel: a title row (**-**, *Kilpakentta
   dev*, **All sight: OFF**), the game's own tabs (Fight / Arenas / Player / Info) and framed buttons that turn gold
   under the mouse, with a click sound. Every label fits its button; no text runs outside the frame; the panel ends
   above the bottom of the screen (the Info tab says *"+N more line(s)"* if it had to cut). Click **-**: only the title
   row stays, narrow. Try each tab: Arenas (*< Prev*, *Next >*, *Choose*, *Stamp it here*, *New match on this map*),
   Player (buttons in two columns, the HP / wand editing / upgrades lines), Info (first the buttons - *To
   the waiting room*, *Rebuild the room*, *Time of day*, brightness *-10 / +10* - then the lines).
3. **The waiting room panel** (top centre). **Expect:** one framed panel: *Waiting room* with *1 player(s)* at the
   right, the instruction line, your name with *not ready*, a line, **Fight wins per orb [-] 4 [+]**, then **Ready**,
   **Start match** and **Draft pools**. Click **Ready**: your row says **READY** (green) and the button turns gold.
   Open the inventory: the buttons grey out and a line says *"Close the inventory to use these buttons"*.
4. **Fight wins per orb:** **[-]** twice → **2**. **Start match** (it asks *Confirm start* - click again). **Expect:**
   the orbs are in halves (top rows, orb board, statues). Win a round (Test shortcut *Win the current round*). In the
   waiting room between rounds set **3**. **Expect:** console `host: 3 fight win(s) per orb from now on`; the next
   orb fills in thirds, also over your statue; Mod Settings → Match & fights → *Fight wins per orb* shows 3. Try 5 and
   6 too (the statue orb in fifths / sixths). Put it back to 4.
5. **The orbs during fights:** start a fight. **Expect:** the orb rows at the top during the countdown; **FIGHT!** in
   big gold letters under them (no game banner over the rows); about 3 s after FIGHT! the rows fade away. Press
   **Tab** (the inventory opens). **Expect:** a framed scoreboard at the bottom centre - *"Round N - first to K orbs -
   F fight win(s) per orb"* and everyone's orbs; Tab again: it's gone. The kill feed at the top right sits left of
   Noita's perk icons, each line on a dark strip.
6. **The shield:** block. **Expect:** up 0.75 s, the tile's cooldown counts down from 3.0. Upgrades - in the pool
   editor's Upgrades tab leave only the two shield ones in, then use *Draft now* for each pick:
   - **"-0.75 s shield cooldown"** (tooltip *Shield cooldown 3.00 s -> 2.25 s*). Take it. Next time: **"-0.50 s"**
     (2.25 → 1.75), then **"-0.33 s"** (1.75 → 1.42), then **"-0.17 s"** (1.42 → 1.25), then it is no longer offered.
   - **"+0.6 s shield"**: up 0.75 → 1.35 s. After the cooldown picks above the tooltip also says the cooldown grows
     (*"Cooldown 1.25 s -> 1.85 s (it always drops for a moment)"*): the shield never stays up for good.
   - Put the pool back (**[Reset all]**, two clicks).
7. **Homing Shots:** pool editor → Perks. **Expect:** *Homing Shots* greyed out with the yellow mark (*out of the pool
   by default*), like Glass Cannon; click it in and it can be offered again. Put it back.
8. Tell me: do the panels look like part of the game now? Anything overlapping or hard to read (a screenshot helps)?
   Are 3 s of orbs after FIGHT! right?

**T38 · Arena music** (0.3.18-dev) - solo; needs FMOD Studio 2.01.05 (see `music\README.txt`) and 2-3 songs.
1. Put the songs into `music\`. Run `.venv\Scripts\python tools\audio\build_music.py --check`. **Expect:** each song
   with its length, channels and sample rate (a format it can't read is listed with the reason). Then without
   `--check`. **Expect:** *"Installed: files/audio/nk_music.bank (... MB), N song(s)"*. If FMOD's builder fails, send me
   all of its output.
2. Restart Noita. Dev panel → Info. **Expect:** *"Music: N song(s) (loop), not playing, volume 100%"*; console
   `music: bank registered` and `music: N song(s) (built ...)`.
3. Start a test fight. **Expect:** at FIGHT! a song fades in; *"Now playing: <title>"* at the bottom for ~5 s; if
   Noita's own music was playing it fades out. Info: *"playing 02 '<title>'"*; console `music: fight N plays ...`.
4. End the fight (or win it). **Expect:** the song fades out over ~2 s. The next fight plays another song from its
   start; only after every song has played does one come again.
5. During a fight: Esc → Mod settings → Audio → *Music volume* 30 %, unpause. **Expect:** quieter at once. 0 %: silent,
   and the next fight starts none. Back to 100 %. Then Noita's own Options → Music volume lower. **Expect:** the arena
   song gets quieter too.
6. Is a song about as loud as Noita's own music? If one is much louder or quieter: `music\song_settings.txt`
   (e.g. `loud_song.mp3 = -4`), build again, restart.
7. **No song at all?** Send me the console lines starting `music:`. Then Mod Settings → Audio → *Music playback* =
   *Noita's music system*, restart Noita and try step 3 again (the volume slider then only turns it on/off).
8. Packages: `package_mod.ps1`. **Expect:** *"with N song(s) of arena music (x MB bank)"*. Then
   `package_mod.ps1 -NoMusic`. **Expect:** `...-nomusic.zip`, *"without the arena music"*, and the first zip is
   still in `dist\` (each kind keeps its own newest zip).

**T39 · Wand editing everywhere, at any time** (0.3.19-dev) - solo.
1. Restart Noita. Dev panel → Player. **Expect:** *"Wand editing: on (anywhere, any time)"*.
2. In the waiting room open the inventory and move a spell from one wand to another. **Expect:** as before.
3. Start a test fight. During the countdown and again after FIGHT!: open the inventory (Tab), move a spell, close it.
   **Expect:** it works anywhere in the arena, and the wand fires the new way.
4. Get eliminated (Player tab → *Kill me (test)*) and edit a wand while spectating. **Expect:** that works too.
5. Mod Settings → Match & fights → *Wand editing* = **Only in the waiting room**, unpause. Next fight: the inventory
   opens but spells don't move; the Player tab says *"Wand editing: off (only in the waiting room)"*. Back in the
   waiting room you can edit again. Set it back to **Anywhere, any time**.
6. Pool editor → Perks. **Expect:** *Tinker with Wands Everywhere* is banned (red mark: every player can edit wands
   anywhere already).

**T40 · 0.3.20 screen layout, and the camera after a polymorph death** (0.3.20-dev) - solo.
1. Restart Noita, Developer tools ON. **Expect:** the dev panel's left edge lines up with the shield tile's (in a fight
   the tile is right above it); its title row is only **-** and *Kilpakentta dev* - no All sight button.
2. Info tab: **Time: noon** and **All sight: OFF** side by side. Switch All sight on and off. **Expect:** everything
   fully lit / back.
3. Player tab: **Wand editing anywhere: ON**. Switch it OFF, start a test fight: spells can't be moved in the arena;
   switch it ON mid-fight: within 2 s they can. Leave it ON.
4. Waiting room panel: **Expect:** it starts right of the hotbar's last slot (and right of the open dev panel), the
   same right edge as before. Click its **-**: only the title row stays (title, timer, Ready). Open the inventory:
   the panel folds and sits under the inventory's spell row; close it: back as it was.
5. In a match fight open the inventory (Tab). **Expect:** the fight line is at the top right under the health bars,
   the orb scoreboard at the bottom right - neither under a wand panel or the spell row. Close it: both back.
6. Hold Tab during the countdown (the inventory doesn't open then). **Expect:** the scoreboard at the bottom centre.
7. Flooding Grounds (polymorph): get turned into a creature and let it be killed. **Expect:** spectating from the
   gallery with a steady camera on the other fighter - no flicker. Send the log lines `spectating:` / `polymorph:`.

**T41 · Shield 0.5 s and its numbers in Mod Settings** (0.3.20-dev) - solo.
1. Mod Settings → Shield (block). **Expect:** Shield up time **500 ms** (moved once from 750), cooldown 3 s, and the
   four new lines: Duration upgrade +600 ms per pick, Cooldown upgrade (first) -750 ms, Later cooldown upgrades 67 %,
   Shortest gap 500 ms.
2. A test fight: right click. **Expect:** the shield up for half a second (the tile says UP briefly), 3 s cooldown.
3. Set Duration upgrade to 1000 ms, start a match, draft to the upgrade pick until a shield duration offer shows.
   **Expect:** its title says *+1 s shield*; its text *Shield up 0.50 s -> 1.50 s*. Set it back.

**T42 · Flasks every fight, and items in the spell draft** (0.3.21-dev) - solo.
1. Start a match. **Expect:** no flask at the match start; at fight 1's start two flasks in the item slots: water,
   and one more (log `kit: 2 item(s) (water_random ...)`; the dev panel's *Kit* line names the second liquid).
2. Drink or throw both. Next fight. **Expect:** both back, full; the second one rolled again.
3. Draft (*Draft now*). **Expect:** the spell draft has a 7th column, **Items**, with 2 items (flasks tinted by their
   liquid, in inventory-slot boxes, no F button). There is no separate item pick any more. Take one item and one spell
   (2 picks). **Expect:** the item is in your inventory at once.
4. Next fight. **Expect:** the two flasks and your item, all full.
5. Draft twice more, taking an item each time. On the third: **Expect:** after Confirm, *Your item slots are full* with
   all three (two held, one marked *new*); click one: it goes, the others stay (log `kit: drafted items now ...
   (gave up ...)`). *Back* returns to the cards with your selection.
6. Let a spell draft with an item selected over full slots run out. **Expect:** the oldest held item goes.
7. Pool editor → **Items** tab: 44 items; out-of-pool ones dim with a warning mark, ambrosia / invisibility / worm
   pheromone with the red mark. Mod Settings → Match & fights → *Items in the spell draft* OFF: the next spell draft
   has 6 columns.

**T43 · The mod's own perks** (0.3.20-dev) - solo (Training dummy and a sparring enemy help).
1. Pool editor → Perks. **Expect:** under the game's perks a **Modded perks** row: Monstrous Return, Child of the Deep,
   Mending Sigil, each with a small "i" mark; Breathless dim (out by default).
2. Right click **Monstrous Return**. **Expect:** a big window over the editor (nothing of the perk tab showing through):
   cards with each creature standing at 2x (the big ones 1x), moving, with name and HP; 23 of 43 in the pool (2 pages).
   Each card says *flies* or *walks* under the HP (0.3.23). Click one: in / out. Click **Try** on a wizard: the editor
   closes and you are exactly that creature (not a sheep) for 10 s in the waiting room. You move about as fast as
   yourself and **fly freely** while holding up (no meter). Then you are yourself again and **can move and open the
   inventory at once** (0.3.23). Try a walker (Eldari / firemage): normal speed, about 3 s of levitation. Log:
   `polymorph: you are ... - flies (its AI): run 154, ...` / `- walks ...`.
3. Dev panel → Player → *Monstrous Return*. Start a test fight, let the sparring enemy kill you (or *Kill me*).
   **Expect:** "Monstrous Return - You rise again as ..." and you fight on as a creature from the pool, no time limit.
   The creature has the grace bubble for 3 s (T46 step 4). Let it be killed: eliminated as usual (spectating).
   Log: `polymorph: ...loaded`, `Monstrous Return: <id>`, `death turned into a comeback`, `you are <id> now`. If you
   just die, send the `Monstrous Return: no comeback - ...` or `still protected` line (0.3.23). 0.3.25: also try it
   with a shotgunner's spread. The creature must not vanish a moment after it appears (CR-096).
4. Same fight again (next fight): the comeback works once per fight - die twice: the second time you are out.
5. *Child of the Deep*: swim in a water pool (or Drowned Colosseum). **Expect:** much faster in water; stay under -
   you never drown (no damage from lack of air).
6. In a test fight in water near a sparring enemy / the training dummy: tentacles lash at it about every 1.2 s.
   Right click the perk in the pool editor: change the reach / speed / damage - **Expect:** applies from the next fight.
7. *Mending Sigil*: stand still in the waiting room. **Expect:** after a moment the shield ring rises and a big golden
   sigil is drawn outward under you, ring by ring, complete after 8 s - then (if hurt) you are at full HP and it starts
   over. Move or fire: it vanishes at once.
8. In a fight: get hit while standing still - **Expect:** it keeps going (hits don't break it); the shield blocks some.

**T44 · Water pools in the arenas** (0.3.20-dev) - solo.
1. Dev panel → Arenas: *Stamp it here* on **Mossy Grotto**, **Acid Orchard**, **Temple of the Art**, **Sky Isles**.
   **Expect:** small basins of water (about a player and a half wide, a few px deep) on floors - two or three per map,
   none at a spawn point. The rest of each map as before.
2. Set yourself on fire (a fire spell at your feet) and jump into one. **Expect:** the fire goes out.
3. A test fight on one of them: the pools are there from the start, also after the clean-up stamps.

**T45 · The picks one after another, and the warning before the next fight** (0.3.21-dev) - solo, then with a
friend for step 3.
1. *Draft now*. **Expect:** the spell draft (*Spell draft (1/3)*), Confirm → at once *Pick a perk (2/3)*, pick → at
   once *Pick an upgrade (3/3)* - no waiting in between, and you can't move or open the inventory until the last one.
   Each panel's timer bar is its own (45 / 25 / 25 s).
2. After the upgrade: **Expect:** "Your picks are done - edit and try your wands, then click Ready"; the waiting room
   panel says *Test window* and *next fight in N s* (solo: the countdown starts at once).
3. With a friend: you finish first. **Expect:** your panel says *Test window - 1 still picking*; you can move, edit and
   click Ready; the countdown starts when they are done. Their summary line under their panel shows your picks and
   "(done)".
4. Leave a pick open until its time runs out: **Expect:** "Time's up - picked at random", and the next pick opens.
5. Don't click Ready; watch the countdown. **Expect:** at 10 s a chime; at 5, 4, 3, 2, 1 a tick each and a big number in
   the upper middle under "Wand editing ends - the next fight starts". Click Ready in another round: the fight comes at
   once, no warning.

**T46 · Grace after FIGHT! and after a comeback; how creatures move** (0.3.23-dev) - solo, with a sparring enemy.
1. Start a test fight. **Expect:** a shield bubble around you from the moment you arrive (also during the countdown);
   at FIGHT! it stays for 3 more seconds, then it goes. Log: `grace: shield bubble up (arena)`, `grace: arena - no
   damage for 3.0 s`, `grace: arena ended: time after 3.0 s`.
2. Another fight: let the shotgunner hit you right after FIGHT! (don't shoot). **Expect:** no damage until the bubble
   goes. Move around in it: you can.
3. Another fight: shoot right after FIGHT!. **Expect:** the bubble goes at once (log `ended: you shot after 0.x s`).
   Raising the shield (Q) does NOT end it.
4. With *Monstrous Return*: die in a fight. **Expect:** the creature appears with the bubble and takes no damage for
   3 s (log `grace: comeback - no damage for 3.0 s`).
5. Mod Settings > Match & fights > *Grace after FIGHT!* = 0, next fight: no bubble after FIGHT!. Set it back to 3.
6. With a friend (M23): each sees the other's bubble at the fight start and after a comeback.

**T47 · Divine Intervention** (0.3.24-dev; 0.3.25: a 2 s fuse) - solo with sparring enemies, then with a friend.
1. Pool editor → Perks. **Expect:** *Divine Intervention* in the Modded perks row (a pale bomb under a halo).
   Right-click it. **Expect:** a settings window: Bomb damage 200, Blast radius 180 px, Health on return 50 %, Fuse
   2.0 s.
2. Dev panel → *Divine Intervention* (grants it). Start a test fight. Once the grace bubble is gone, stand next to a
   shotgunner (within about 150 px) and let it kill you, or use *Kill me*. **Expect:** "Divine Intervention - A holy
   bomb where you fell", you go to the spectators. The bomb hangs where you stood, with a ring of yellow sparks
   showing its reach. After **2 s** it explodes like the game's
   holy bomb (a big crater). The shotgunner dies, and you appear back at the bomb's spot with half your health, in
   the grace bubble: "Your holy bomb took a life - you rise again". Log: `Divine Intervention: holy bomb where you
   fell`, `the bomb took <name> (solo)`, `host: ...'s holy bomb took ... - ... is back in the fight`, `back in fight N
   at x,y with 50 / 100 HP`.
3. Same fight: die again (*Kill me*). **Expect:** no second bomb; you are out (log `no bomb - used already this
   fight`).
4. Next fight: die far from every enemy. **Expect:** the bomb goes off and kills nobody. The fight then ends as
   usual ("Sparring partner wins"), about 3 s after you fell, not at once. Log: `the bomb took no enemy`, `host:
   ...'s holy bomb took no life`.
5. Next fight, kill every enemy but one, then die next to the last one. **Expect:** the bomb takes it, you come back,
   and the fight ends "You win!".
6. Also take *Monstrous Return* (dev panel). Let a **shotgunner** kill you (its spread of pellets is what broke this
   in 0.3.24). **Expect:** first the creature, no bomb. It fights on (it is not ended a moment later), and the log may
   show `Monstrous Return: a blow on your body while you turned - ignored`. When the creature dies, the bomb drops
   where it died, and a kill brings you back as yourself. Send the `Monstrous Return:`, `polymorph:` and `Divine
   Intervention:` lines if not.
7. Mod Settings > Custom perks: the four *Divine Intervention* settings are there. Set the radius to 60 and check the
   next bomb's ring and crater are smaller. Set it back to 180.
8. With a friend (1-on-1): take the perk, stand next to your friend and get killed. **Expect:** the fight does NOT end
   when you fall. Your friend sees the bomb and the ring too. If it kills them, you come back and win the fight. Their
   kill feed says "killed by <you>'s holy bomb". If they get away, they win about 3 s later. Also: your friend with
   an unused Monstrous Return gets caught by your bomb. **Expect:** they turn into their creature, and you still come
   back. Send the `Divine Intervention:` and `host:` lines from both logs.

**T54 · Spawning inside rock** (0.3.31-dev) - a multiplayer session (it happened with 4 players).
1. Play a normal match. **Expect:** nobody starts a fight inside rock; FIGHT! comes on time for everyone.
2. If FIGHT! is held for someone: their log shows `FIGHT! still held after 5 s (ground loaded ..., floor under the
   spawn ..., spawn inside rock ..., fade ..., stamps ...)` - that line says which check failed. A line `the arena
   changed under your spawn after it was cleaned up - stamping it again` means the repair ran.
3. If someone still starts inside rock: within a moment they are put back on their spawn or freed ("You were stuck
   inside the rock - freed"; log `you were inside rock at x,y ...`).
4. Right after the session, before anyone starts Noita again: everyone copies `<Noita>\logger.txt` into
   `debugging\` (Noita rewrites it at every launch). Say which map and who was stuck.

**T53 · Monstrous Return's clock** (0.3.31-dev) - solo with sparring enemies, then with friends.
1. Pool editor → Perks → right click *Monstrous Return*. **Expect:** two numbers at the top: *Time to kill* 30 s, *Time
   per kill* +30 s.
2. Dev panel → *Monstrous Return*. Start a test fight with sparring shotgunners; let one kill you. **Expect:** you
   become a creature, "You rise again as ... - 30 s to take a life (+30 s for each)", and under the fight timer
   `MONSTROUS RETURN: 30 s to take a life (+30 s each)` counting down. Log: `Monstrous Return: the clock runs - 30 s`.
3. Kill a shotgunner as the creature. **Expect:** "Monstrous Return: +30 s (a sparring enemy fell) - N s left"; the
   count goes up by 30.
4. Then stay away from them. **Expect:** the last 10 s blink red; at 0 "Time's up", you turn back and are out of the
   fight (kill feed: "Monstrous Return: time ran out"; no "no comeback - used already" message). With *Divine
   Intervention* too: its holy bomb drops where you were.
5. With friends: one takes Monstrous Return and dies. **Expect:** everyone's kill feed "<name> is a creature: 30 s to
   take a life". The creature kills someone: "<name>: more time as a creature (N s left)" and the creature's own count
   goes up. If the creature kills the last other player it wins the fight. If its time runs out first: "<name>: the
   creature's time ran out", and the fight goes on without it.
Send the `Monstrous Return` lines (and a screenshot of Info → Recent log if anything is off).

**T52 · Shield spells bounce shots but don't take them over** (0.3.30-dev) - solo with sparring enemies, then
with a friend.
1. Mod Settings > Spells > Test spells: `ENERGY_SHIELD,ENERGY_SHIELD_SHOT,HOMING,LIGHT_BULLET`. Dev panel → *Give test
   spells*, put *Energy Shield* on a wand and hold that wand. Start a test fight with sparring shotgunners. Don't
   press Q.
2. Let a shotgunner shoot you. **Expect:** the pellets bounce off the energy shield, as in the normal game, but they
   don't hurt the shotgunner that fired them. Log: `shields: N shot(s) bounced off a game shield - they stay their
   shooter's` (at most one line a second).
3. Now press Q as a shot arrives. **Expect:** the Q shield still sends it straight back and it hurts the shotgunner, as
   before (no `shields:` line for it).
4. With a friend: they give a homing shot (e.g. *Homing* + *Spark Bolt*) to a wand and shoot at you while you hold the
   Energy Shield wand. **Expect:** it bounces off your shield and turns back toward you (it stays theirs), never toward
   them. Then they shoot while you press Q: the shot comes back and homes on them.
5. Same with the *Shield* perk instead of the spell (expect as in step 2), and with *Projectile Energy Shield* on their
   shots (a bounced shot of yours stays yours).
Send the `shields:` lines and, if anything is off, a screenshot of Info → Recent log.

**T51 · Acid Reflux** (0.3.29-dev) - solo with sparring enemies, then with a friend.
1. Pool editor → Perks. **Expect:** *Acid Reflux* in the Modded perks row (a green face throwing up). Right-click it:
   Every 10 s, Stream length 3 s, Amount 5 a frame.
2. Dev panel → *Acid Reflux*. Start a test fight. **Expect:** 10 s after FIGHT! you retch (the game's food-poisoning
   sound) and a jet of green acid comes out of your mouth toward your mouse for 3 s, reaching about 60 px, then falls and
   spreads. Move the mouse: the jet follows. You can walk and shoot meanwhile. It comes again at 20 s, 30 s ... The dev
   panel's *Acid Reflux* line counts down to the next one. Log: `Acid Reflux: stream 1 at 10 s - 3.0 s, 5 drops a frame`.
3. Stand in your own acid. **Expect:** no damage (watch your HP). Aim the jet at a shotgunner. **Expect:** it is hurt
   (and the ground under the acid gets eaten away).
4. Take *Monstrous Return* too and die so you are a creature when a stream is due. **Expect:** no acid from the
   creature (log `skipped a stream (you are a creature)`).
5. Waiting room: nothing comes out.
6. With a friend: they see your jet come out of your mouth toward where you aim, and their own player is hurt by it.
   Send the `Acid Reflux` lines and, if anything is off, a screenshot of Info → Recent log.

**T50 · The shield key** (0.3.27-dev; 0.3.28: Q) - solo.
1. Mod Settings > Shield (block) > *Shield key*. **Expect:** **Q** (it was Right mouse button, or E in 0.3.27). Click
   it: the next key in the list (E, R, F ... right mouse button); right click goes back. Leave it on Q.
2. Start a test fight. **Expect:** the shield tile under the hotbar shows `Q`; Q raises the shield.
3. Right-click with a flask in hand. **Expect:** it is thrown, as in vanilla. Right-click with a wand: it is thrown.
4. Pick another key (say Left Shift) in Mod Settings, back to the fight. **Expect:** the tile shows `LShift` and that
   key raises the shield at once (no restart). Try a mouse side button if you have one (M4 / M5).
5. Set it to *Right mouse button* for one fight. **Expect:** right click raises the shield and throwing is off in
   fights, as before. Set it back to Q.

**T49 · Monstrous Return on its own, and the Recent log** (0.3.26-dev) - solo, with sparring enemies.
1. Dev panel → Info → **Recent log**. **Expect:** the mod's last log lines, newest at the bottom (warnings red,
   on-screen messages blue). *Back to info* returns. From now on, when something goes wrong, open this and take a
   screenshot - `logger.txt` never has the mod's lines.
2. A new game (no perks). Dev panel → Player → *Monstrous Return* only. Start a test fight and let a shotgunner kill
   you. **Expect:** the banner "Monstrous Return - You rise again as ..." and, a moment later, you ARE that creature,
   in the grace bubble. It stays until it is killed.
3. If you are not: read what is on screen. It is one of "Monstrous Return: no comeback - <why>", "Monstrous Return: the
   game dropped the polymorph - trying again", or "Monstrous Return failed: ... - HP .., polymorph effects on you ..,
   polymorph protections .. + .., all-protection ..". Open Info → Recent log and send me a screenshot.
4. Waiting room: **Try** a creature in the pool editor still works (10 s).

**T48 · Duck you!** (0.3.25-dev) - solo with sparring enemies, then with a friend.
1. Pool editor → Perks. **Expect:** *Duck you!* in the Modded perks row (a cross yellow duck). Right-click it.
   **Expect:** a settings window: Cooldown 7 s, Duck damage 100 % (0.3.28: it goes down to 10 %).
2. Dev panel → *Duck you!* (grants it). Start a test fight, wait for the grace bubble to go, and let a shotgunner hit
   you. **Expect:** three ducks fly from you at the nearest shotgunner, wobbling like normal ducks, with a white spark
   trail, and curve in on it (they may hit another enemy on the way). They burst in a splatter as usual. Log:
   `Duck you!: ducks at <name> (N px away), next in 7 s`.
3. Keep getting hit for a few seconds. **Expect:** no new ducks until 7 s after the last flock (dev panel: *Duck you!:
   recharging x.x s*), then the next hit sends a flock.
4. Hurt yourself only (your own explosion, or stand in fire). **Expect:** no ducks.
5. With *Monstrous Return* too: die, and get hit as the creature. **Expect:** the ducks fly from the creature.
6. Pool editor: set Cooldown to 2 s. **Expect:** the CURRENT fight still waits 7 s; the next fight uses 2 s (the
   settings apply from the next fight, for everyone). Set it back to 7.
7. (0.3.28) Pool editor: set Duck damage to **30 %**, then let the fight end. In the NEXT fight get hit. **Expect:** the
   dev panel's Duck you! line says `this fight's duck damage 30%` and `last: each duck 12 hit + 9 fire + 18 burst
   (30%)`, and a shotgunner survives a duck or two it used to die from. Set it back to what you want.
8. With a friend: hit them while they have the perk. **Expect:** you see their ducks come at you, curve after you, and
   hurt you when they hit. If they kill you, the kill feed names your friend. Both send the `Duck you!` lines.

### Multiplayer tests (need a second player: EW ON for both)

**M1 · Handshake.** Both join an EW lobby and start a New Game.
**Expect:** each console shows `hello from <name> (Kilpakentta 0.3.31-dev)`. The Info tab lists both players.

**M2 · S1 hostility.**
1. Host: game mode **PvP** without friendly fire → shoot each other.
2. Then **with** friendly fire.

**Expect:** damage only with friendly fire. Record both results.

**M3 · S2 takeover** (PvP + friendly fire, *Take over EW PvP* ON).
**Expect:**
- the Info tab says "PvP takeover: active (N hooks removed)";
- players are **not** teleported into vanilla biomes;
- there's no Holy Mountain timer.

**M4 · Test fights.**
1. Host → **Start fight**. **Expect:** both spawn on opposite spawns, same arena, and can hurt each other.
2. Kill the other player. **Expect:** "<name> wins!"; the loser spectates on the roof; the next fight starts.
3. Run 5 fights.

**M5 · S3 terrain sync.** Placement **Re-stamp**. Player A digs a big hole.
**Expect:** B sees the same hole. Next fight: terrain is fresh for both.

**M6 · S4 wand edits.** A (the host - guests have no dev tools since 0.3.17) holds a wand → Player tab → **S4: held wand cast delay −5** → fires.
**Expect:** B sees A fire faster.

**M7 · S6 perks.** A (the host) → **S6: perk BOUNCE** → shoots at a wall.
**Expect:** the shots bounce on **B's** screen too. Repeat with GLASS_CANNON.

**M8 · Wand edits mid-fight** (0.3.19; it was the S7 edit-window spike). In a fight A opens the inventory, swaps
two spells on the held wand (or puts a new one in), closes the inventory and fires at once. **Expect:** B sees the new
spells fire from A's first shot on (A's game sends its wands the moment the inventory closes). Then B does the same.

**M9 · The host's setup checklist** (0.3.9). Host alone in an EW lobby that is NOT in PvP mode. **Expect:** the
waiting room shows *Can't start yet:* with "set the game mode to PvP"; Start match / shortcuts / dev-panel fights all
refuse with that reason. Fix it (PvP + friendly fire; EW Mod Settings tether range 0) → the list empties, Start works.
Then the friend joins: until their game reports in, the list says "<name>: no word from their Kilpakentta"; a different
zip → "<name> has Kilpakentta X, you have Y".

**M10 · One world.** The friend **continues an old save** instead of New Game. **Expect:** on their screen the big
red notice; nothing built into their world; the host's list: "<name>'s game is not the arena world". They quit, New
Game → they appear in the waiting room next to you (Info tab `World check: arena`), see the Ready panel, the list
empties.

**M11 · No ghost.** In a match fight, kill the friend; let them die to their own spell; let the zone get them.
**Expect:** each time they go to the spectator gallery, keep control of nothing, **no** Entangled Worlds ghost walks
their body; next fight they play normally. Outside fights (waiting room edge cases) a lethal hit just heals them
("Death intercepted").

**M12 · The host brings everyone.** (a) Start a match while the friend stands anywhere in the waiting room (or is
still loading in). **Expect:** within ~2 s they are in the draft / the arena with you. (b) During a fight the friend
quits to the main menu, New Game, rejoins. **Expect:** within a few seconds they are brought into the running fight and
watch from the gallery ("You watch this one"); at the next draft: "You join the match", starting wands, no orbs, they
draft and play.

**M13 · A two-player match when one leaves.** Mid-match the friend quits. **Expect:** "<name> left the match"; the
current fight ends; you are taken to the waiting room with "Waiting for another player to join - the match ends in 60 s
otherwise". (a) They rejoin within 60 s → they draft (no orbs) and the match goes on. (b) They don't → you win
"everyone else left".

**M14 · Fresh arenas under Entangled Worlds** (0.3.10). A match with the friend, 8+ fights, the same map several times
(Mod Settings → Map) and some with digging/explosions. **Expect:** every fight's arena is whole from the first frame to
FIGHT! and stays whole - **no** earlier fight's holes snapping back over it; never "Waiting for the arena to load...".
With `noita_dev.exe`: `fight N: arena cleaned up (3 stamps)` before every FIGHT!.

**M15 · Immunities and the lethal guard** (0.3.10). The friend takes the Electricity perk in a draft's perk pick (skip
picks until it's offered) and you shoot them with electric spells. **Expect:** no damage, never eliminated by
electricity. Then kill them normally (and once with a big critical hit if you can). **Expect:** each time they go to
the spectator gallery with 1 HP, no Entangled Worlds ghost.

**M16 · Homing at players; shuffled maps** (0.3.10). 1. Solo first: put Homing / Accelerative homing on a wand and fire it
in the waiting room and at a sparring enemy. **Expect:** your shots never curve back to you; they home onto the
enemy. 2. With the friend: fire Accelerative homing past them (aim beside them). **Expect:** on both screens the
shot curves onto them and hits; it does the damage it should (Accelerative homing at full speed usually kills). 3. Leave Mod
Settings → Map on some map and start a normal match (waiting room *Start match*). **Expect:** different arenas every
fight, no "map locked" on the countdown line. *Start a new match on this map* → every fight on that map, and the
countdown line says "(map locked for this match)".

**M17 · The Warden hits everyone** (0.3.12). Start a new match on **The Warden's Bowl** with the friend (Map shortcut).
1. Both stand where the tank can see you. **Expect:** it fires at whoever is nearest; on **both** screens the same
   rockets leave the tank at the same moment and fly the same way.
2. The friend lets a rocket hit them. **Expect:** they take damage (~25 HP + the blast) and can be eliminated by it;
   the kill feed names the tank. Then you get hit. **Expect:** the same for you.
3. One player hides in the tunnel under the plinth, the other stays in sight. **Expect:** the rockets go to the one in
   sight.
4. With `noita_dev.exe` on both: `turrets: #1 placed at x,y` once per fight on **each** game; dev panel *"turrets:
   1/1 placed, N rockets here"* with about the same N on both. Tell me if either console shows `shot of #1 missed - no
   turret here yet` after the first second of a fight.

**M18 · The saws on both screens; the Healing Nexus for the friend** (0.3.13). Both restart Noita (materials changed).
1. Start a new match on **Bouncing Saw Prism** (Map shortcut). **Expect:** at FIGHT! the first disc leaves the saw
   mark on **both** screens and the discs fly the same way on both (compare by voice/screen-share: where is disc 1
   now?). A disc may lag a hair on the friend's screen; it must never be somewhere else entirely.
2. The friend walks into a disc. **Expect:** they take the hit (and usually die), on their screen and in your HP view.
   Then you. **Expect:** the same.
3. After 30 s, 60 s: **Expect:** the new disc appears on both screens at the same time.
4. With `noita_dev.exe` on the friend's game: dev panel *"saws: N disc(s) bouncing, N launched here, K corrections"*.
   A few corrections per minute is normal (a bounce that went differently); tell me if K climbs fast (several per
   second) or the discs visibly jump around.
5. **Healing Nexus:** start a new match there (Map shortcut). The friend walks to the central mound. **Expect:**
   they see the bolts raining from the font and the bolts heal them. Their log: `fountains: #1 raining (camera near)`
   or `(area loaded)`. If they see no bolts, send me their log lines starting with `fountains:`.

**M19 · Flooding Grounds with two players** (0.3.14, updated in 0.3.15). Both use the new zip.
1. Start a new match on **Flooding Grounds** (Map shortcut). **Expect:** both of you see the two sea mines under the
   mine. At ~10 s both screens show the flood starting, and it looks the same on both (compare the water line). Small
   differences at the edges for a moment are normal (Entangled Worlds syncs the world in chunks).
2. The friend touches the polymorphine. **Expect:** on **both** screens they become the same creature; they move
   (and attack, if the creature can) as it; 10 s after leaving the liquid they are themselves again on both screens.
3. Shoot the friend's creature until it dies. **Expect:** they turn back and are eliminated (their screen: the spectator
   box; the feed on both: killed by you). Neither of you is eliminated twice, and **you** are not eliminated by it.
4. One of you shoots a sea mine. **Expect:** it goes off on both screens at the same moment; dev panel on both: *"sea
   mines: 1 hanging, 0 waiting for the arena, 1 gone off"*. If a screen still shows it after a second, send both logs.
5. Burn a column of the oil tank. **Expect:** the oil pours out on both screens.
6. Both: dev panel → Info. **Expect:** *"Back wall flooding_grounds: game picture painted in"* on both, and both see
   the Mines' cave wall behind the mine's tunnels (every game paints its own at start-up).
7. Send me the lines starting `streams:`, `seamines:`, `polymorph:`, `back wall:` and `eliminated` from both games.

**M20 · 0.3.17 with two players: no shared perks, the thrower, hit markers, upgrades, a new game** (0.3.17). Both
use the new zip; both restart Noita.
1. **Shared perks:** both dev panels → **Info**. **Expect:** *"EW shared perks: off (PvP)"*. Host: Perks tab → **[All
   out]**, click **Unlimited Spells** in, go to the between-rounds stage. The friend takes it (only it is offered).
   **Expect:** only the friend's limited spells become endless; yours keep their numbers, and your log has no
   `spawn_perk UNLIMITED_SPELLS` line. Perks tab → **[Reset all]**.
2. **Personal Fireball Thrower:** host: Mod Settings → Spells → *Test spells* `FIREBALL_RAY_ENEMY,LIGHT_BULLET`, dev
   panel → **Give test spells**; put both in a wand (thrower first). Shoot the friend in a fight.
   - A real hit (it took HP in their game). **Expect:** on **both** screens they throw fireballs in all directions
     for a while; the fireballs can hurt either of you. Your log: `fx: <friend> has Personal Fireball Thrower in their
     own game - shown here too`.
   - A shot that hits them only on your screen. **Expect:** no thrower on them on your screen (it is taken off within
     a frame).
   - The next fight: nobody throws fireballs on either screen. Info tab: *"thrower effects: mine [none] ..."* on both.
     If it ever keeps going on one screen only, send me both logs' `fx:` lines.
3. **Hit markers:** shoot each other in a fight. **Expect:** a yellow number rises over the other player when your hit
   counted in their game (their HP bar drops too); a hit you see without a number didn't count. Info tab: *"hit markers: N
   hits reported to shooters, M shown here"* - both numbers grow.
4. **Upgrades for two:** the friend takes **+75 max HP** and **+15% move speed**. **Expect:** on your screen their HP
   bar shows the bigger max HP in the next fight, and they run faster.
5. **New game for two:** *Orbs to win (3-4 players / 2 players)* = 1, a match, someone wins a round. Host: **[Continue:
   first to 3 orbs]**. **Expect:** both keep everything; the draft follows on both. Finish it, then **[New game]**
   (two clicks). **Expect:** on both: perks and upgrades gone, starting wands, 3 picks in the opening draft; about 4 s
   later each game rebuilds the other player's body (it may blink) - log: `rebuilt Entangled Worlds' copy of <name>
   (their perks were reset)`. E.g. a Glass Cannon the friend had no longer boosts their shots.
6. Send me the lines starting `fx:`, `upgrade`, `new game:`, `rebuilt`, `EW's shared perks`, `waiting room:` from both
   games.

**M21 · Only the host has the developer tools** (0.3.17). Both use the new zip; the friend has *Developer tools* ON.
1. The friend, in the running game: **Esc → Mod settings → Noita Kilpakenttä**. **Expect:** a yellow note *"You are a
   guest in another player's game ..."*, then only **Shield** (the key) and **Developer** (Developer tools, Log level,
   Take over EW PvP, On-screen error log) - since 0.3.18 **Audio** too. No Test shortcuts, no match / wand / spell /
   lighting settings. In their main menu they still see everything.
2. The friend's dev panel. **Expect:** it is titled **Kilpakentta info**: no tabs, no All sight button, only lines
   (version, players, EW status, ...) ending with *"Looks (the host's): time noon, brightness 50%, all sight off ..."*.
   Their log: `access: this game is the guest - developer tools are the host's (Info view only)`.
3. The host: dev panel as before (all four tabs). Click **All sight: OFF** to turn it ON. **Expect:** within 2 s the
   friend's screen is fully lit too, and their Info line says *all sight on*; turn it OFF again - theirs goes dark.
   Host: Mod Settings → Developer → Arena brightness 80 %: the friend's arenas get brighter too.
4. The friend: quit to the main menu, Mod Settings → Developer → **Arena lighting: Fully bright**, start again and
   rejoin. **Expect:** the host's waiting room lists *"<friend>: Arena lighting 'full_bright' (the host's is 'no_fog')
   - quit to the main menu ..."* and **Start match** is blocked; the friend's own panel lists *"your Arena lighting
   ..."*. Set it back to *No fog* and restart: the line goes away.
5. Send me the lines starting `access:` and `dev tool refused` from both games.

**M22 · 0.3.18 with two players: the same song, fight wins per orb, the guests' side** (0.3.18-dev). Both use the
new zip (with music, T38); both restart Noita.
1. The friend: Mod Settings. **Expect:** *Developer tools* OFF after the update - leave it off: no dev panel, and the
   line at the bottom-left on spawning has no hint about it. In the running game the menu shows the yellow guest note,
   then **Audio**, the Shield key and Developer.
2. The host's waiting room panel: **Fight wins per orb [-] 4 [+]**; the friend's: *"Fight wins per orb 4 (the
   host's)"*. Host: set **2**. **Expect:** the friend's line says 2 within ~2 s.
3. A match. In each fight **both hear the same song** from FIGHT! (compare by voice) and *"Now playing"* shows the
   same title on both. Both logs: `music: fight N plays <id> ...` with the same id. The friend sets *Music volume* 0 %:
   silent for them only, you still hear it.
4. Both: the orb rows only during the countdown and ~3 s after FIGHT!; Tab shows the scoreboard on each screen; the
   orbs are in halves (2 fight wins) everywhere, also over the statues.
5. Send me the lines starting `music:` and `host:` (fight wins) from both games.

**M23 · 0.3.20 with two players: the host's pools, the wand-editing switch, the new perks and items** (0.3.20-dev).
Both use the new zip; both restart Noita.
1. A match to the first draft. **Expect:** each goes through spells → perk → upgrade on their own (the first one done
   can test and click Ready while the other picks); items are the spell draft's 7th column; each sees their own two
   flasks at every fight start; the other's items show in their hands on your screen.
2. The friend opens **Draft pools**. **Expect:** a note *The HOST's pools - view only*; their clicks say only the host
   changes them; no All in / All out / Reset. The host switches a perk out: within ~10 s the friend's editor (reopened)
   shows it out.
3. Host: dev panel → Player → *Wand editing anywhere* OFF during a fight. **Expect:** within 2 s the friend can't move
   spells; ON again: they can.
4. The friend picks **Monstrous Return** in a draft (so that it is offered, the host first switches the other perks
   out in the pool editor). Kill them in a fight. **Expect:** on both screens they come back as a
   creature with the grace bubble around it (0.3.23); killing that creature eliminates them and the kill feed names you.
5. **Child of the Deep** on one player in water during a fight; the other comes close. **Expect:** tentacles lash at the
   other player on both screens, and they do take damage (their own game decides).
6. **Mending Sigil**: one stands still. **Expect:** the other sees the sigil being drawn and the shield ring on them;
   it vanishes on both screens when they move.
7. Send both logs (`kit:`, `Monstrous Return`, `perk_fx`/`sigil`, `polymorph:` lines).

Record M2–M23 outcomes in `docs/DECISIONS.md` (the Pending table), or just write them in CHANGE_REQUESTS.md and
Claude will copy them.

---

## 5. What to send back

- **Console lines:** the `noita_dev.exe` console window is the only place with **all** of the mod's
  `[noita_kilpakentta]` lines (`print()` output never reaches `logger.txt`). Copy the lines around the problem.
- **Log file:** `C:\Program Files (x86)\Steam\steamapps\common\Noita\logger.txt` (the latest run) holds engine
  messages and Lua errors: in solo mode each new error caught by the mod is written there once. With EW, also
  `ew_log.txt` in the same folder.
- **Profiler:** `profiler_data.txt` / `profiler_game.txt` in the same folder (written by the dev build) help with
  lag questions.
- **Screenshots:** F2 in the dev build. Say which arena and what you expected.
- **Version:** from the dev panel's Info tab (e.g. `0.3.18-dev`).

Put it all in a CHANGE_REQUESTS.md item.

---

## 6. Troubleshooting

| Symptom | Try |
|---|---|
| No dev panel | Mod settings → Developer tools ON, then unpause (0.3.18 switched it off once for everyone). Check the console for red errors and report them. |
| No arena music | Dev panel → Info → *Music:* line. *no music in this build*: run `tools\audio\build_music.py` (FMOD Studio 2.01.05) or the zip was made with `-NoMusic`. Otherwise Mod Settings → Audio → *Music volume* above 0; then try *Music playback* = Noita's music system (restart) and send the `music:` lines. |
| Red error text fills the left of the screen | Mod Settings → Developer → *On-screen error log* = Hidden (restart). Shift+F9 clears what is already there. Send Claude the `LUA ERROR in …` lines from `logger.txt`. |
| Arenas are dark / night falls | Click **All sight** next to the dev panel title, or raise Mod Settings → Developer → *Arena brightness*. *Time of day* = Always noon and *Clear sky* ON are the defaults. |
| Game crashes at start with the mod on | Disable the mod, start again, and send `logger.txt` (likely the materials or shader patch). |
| Frozen at a spawn | Wait 15 s (the arena is loading). Otherwise Fight tab → **Stop test fights**. |
| Fight never ends | **End this fight**. Report what was alive. |
| Real Game Over happened | Since 0.2.2-dev solo runs intercept every death (also before the first fight and after Stop). If it still happens, report the steps and logs (important!). |
| Arena looks like an old version | Ctrl+R in the developer build, or start a new run. |
| Wand has no picture / weird stats | Report the Mod Settings values you used. |
| "Arena ... missing on this client" (multiplayer) | Players have different mod versions. Re-share the zip. |
