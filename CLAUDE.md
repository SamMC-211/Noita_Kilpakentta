# CLAUDE.md — Noita Kilpakenttä

A ROUNDS-inspired, round-based PvP arena mode for **Noita**, built as a safe add-on to **Noita Entangled Worlds**
(EW, mod id `quant.ew`). Windows; the Steam game is at `C:\Program Files (x86)\Steam\steamapps\common\Noita`.

## Read first, in this order

0. `CHANGE_REQUESTS.md`: the user's open items from testing. Work through them first (ask if one is unclear or
   conflicts with the design), then move each to **Done** with a note of what changed and what to re-test.
1. `docs/IMPLEMENTATION_PLAN.md`: the Status table (§0.1) and the current phase. **Execute phases in order.**
2. `docs/GAME_DESIGN.md`: the rules. The design changes before the code does.
3. `docs/ARENA_TOOLING.md`: before any arena work.
4. `docs/DECISIONS.md`: what's decided and which spikes are pending.
5. `TESTING.md`: the test scripts and in-game tools. Add a test script whenever you add something testable.

Background: `reports/Noita Kilpakentta PvP arena mod.md` and `research_notes/Noita Kilpakentta PvP arena mod/*.md`.

## Hard rules

- **You can't play the game.** For in-game checks, write a short numbered test script for the user (expected
  result per step; ask for `[noita_kilpakentta]` log lines from the noita_dev console or `<Noita>\logger.txt`). Mark
  work done only after the user reports results.
- **Ask before you:**
  - modify the Noita install (`tools/setup/link_mod.ps1`, `unlink_mod.ps1`, EW updates);
  - touch `%USERPROFILE%\AppData\LocalLow\Nolla_Games_Noita` (back up first; never while the game runs);
  - push, publish or upload anything.
- **Never commit, copy or redistribute `vendor/`.** It holds Nolla Games data extracted from `data.wak`. Never
  copy Noita Arena / Noita Online code, which has no license. EW code is MIT/Apache, so adapting it is fine with
  attribution.
- **The mod is a SAFE mod** (`request_no_api_restrictions="0"`): no `require`, `io`, `os`, `ffi`. Use
  `dofile_once`.
- **EW internals** (`ctx`, `pvp`, hook tables) are touched **only** in
  `mods/noita_kilpakentta/files/scripts/net/ew_adapter.lua`. RPC definitions there are append-only. Add message *kinds*
  in `protocol.lua` instead of new RPCs. Bump `config.PROTOCOL` if the transport changes and `config.MOD_VERSION`
  for every build given to players.
- **Replication rule:** anything that changes shot behaviour must live on the wand (spells or stats) or in a perk
  EW syncs. Never add a local-only `ShotEffectComponent` or `script_shot` for gameplay.
- **Prefix global keys** (run flags, `GlobalsSetValue`, tags, translation keys) with `nk_`.
- Lua style: tabs, Noita API naming, every module returns a table. Python tools use the project venv
  `.venv\Scripts\python`.

## Commands (project root)

```powershell
powershell -ExecutionPolicy Bypass -File tools\setup\check_env.ps1     # environment status (read-only)
.venv\Scripts\python tools\lint\check_lua.py                           # Lua syntax + sandbox + prefix checks
.venv\Scripts\python tools\arena\generate.py --all                     # build arenas from arenas_src\specs
.venv\Scripts\python tools\arena\validate.py --preview                 # validate built arenas, refresh previews
.venv\Scripts\python tools\arena\check_spawns.py                       # every spawn point and hazard orb, as the game stamps them
.venv\Scripts\python tools\arena\wang_samples.py arenas_src\specs\X.json   # sample sheet of the game's own generation for a spec's "wang" op
.venv\Scripts\python tools\world\build_world.py                        # arena world: biome map, wild zones, waiting room layout
.venv\Scripts\python tools\data\build_catalogs.py                      # spell/perk catalogs from tools\data\*_rules.json
.venv\Scripts\python tools\ui\make_orb_gfx.py                          # round-orb sprite XMLs + mask images
.venv\Scripts\python tools\wak\wak_extract.py                          # re-extract game data after a Noita update
.venv\Scripts\python tools\api\gen_luals_stubs.py                      # regenerate LuaLS API stubs
powershell -ExecutionPolicy Bypass -File tools\setup\package_mod.ps1   # friend test zip (mod + README_FIRST.txt, build-stamped) -> dist\
```

Before handing over a build, run `check_lua.py` and `validate.py`; both must pass.

## Layout

- `mods/noita_kilpakentta/`: the mod, junction-linked into `<Noita>\mods`.
- `tools/`: Python and PowerShell tooling.
- `arenas_src/`: arena specs, hand drawings, previews.
- `docs/`: plan, design, tooling, decisions, plus `docs/generated/` (do not edit by hand).
- `vendor/`: extracted game data, palettes, LuaLS stubs (gitignored).
