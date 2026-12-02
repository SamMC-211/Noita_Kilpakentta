# Noita Kilpakenttä — Implementation plan

**For future Claude sessions that build the mod.** The user can read it too. Start each session by reading
`CLAUDE.md`, then the **Status** table below, then the current phase.

Companion docs:

- [`GAME_DESIGN.md`](GAME_DESIGN.md): the rules (what to build).
- [`ARENA_TOOLING.md`](ARENA_TOOLING.md): the arena workflow.
- [`DECISIONS.md`](DECISIONS.md): the decision log.
- Research: [`../reports/Noita Kilpakentta PvP arena mod.md`](../reports/Noita%20Kilpakentta%20PvP%20arena%20mod.md) and
  `../research_notes/`.

---

## 0. How to use this plan

### 0.1 Status (update as you go)

| Phase | Title | Status | Notes |
|---|---|---|---|
| — | Research, design Q&A, skeleton + tools | **done** (2026-12-02) | 3 sample arenas; spell/perk catalogs generated; renamed to Noita Kilpakenttä; EW 1.6.8, unsafe mods and mod link done |
| 0 | Setup & spikes (de-risking) | not started | needs the user + a 2nd client |
| 1 | Core framework (net, player control, elimination) | not started | |
| 2 | Arena system (placement, zone, cleanup) | not started | |
| 3 | Match controller, scoring, HUD | not started | |
| 4 | Starting loadout | not started | |
| 5 | Progression framework (rooms, timers, UI kit) | not started | |
| 6 | Spell draft (+ freeze, tiers, loser bonus) | not started | |
| 7 | Perk pick | not started | |
| 8 | Wand-stat cards | not started | |
| 9 | Edit & test window | not started | |
| 10 | Lobby & settings | not started | |
| 11 | PvP hardening & balance | not started | |
| 12 | Content & polish | not started | |
| 13 | Release (friends → Workshop) | not started | |

### 0.2 Working rules

1. **One phase at a time.** A phase is done only when its acceptance criteria pass. Update the Status table and
   `DECISIONS.md` as you go.
2. **You cannot see or play the game.** Every in-game check is a short test script for the user:
   - numbered steps;
   - the expected result for each step;
   - what to send back: lines starting `[noita_kilpakentta]` from the `noita_dev.exe` console or
     `<Noita>\logger.txt`, plus screenshots if visual.

   Wait for the results before marking the phase done. Keep scripts to 10 steps or fewer.
3. **Ask first** before you:
   - touch the Noita install (`link_mod.ps1`, `unlink_mod.ps1`, EW updates);
   - edit anything in `%USERPROFILE%\AppData\LocalLow\Nolla_Games_Noita\` (back it up first; never while the game
     runs);
   - publish, push or upload anything.
4. **Never commit or redistribute `vendor/`.** It is Nolla Games' data. Never copy Noita Arena / Noita Online code
   (no license). EW code is MIT/Apache, so adapting it is fine with attribution in `CREDITS.md`.
5. **EW-internal access lives only in `files/scripts/net/ew_adapter.lua`.** RPC definitions there are
   **append-only**. Prefer adding a new message *kind* (see `protocol.lua`) to adding an RPC.
6. **Before handing a build to the user:**
   - run `tools\lint\check_lua.py` and `tools\arena\validate.py`;
   - bump `MOD_VERSION` in `config.lua`, and `PROTOCOL` if the transport changed;
   - package with `tools\setup\package_mod.ps1` if a second machine needs it.
7. **Gameplay changes start in `GAME_DESIGN.md`**, then the code, then the config defaults (§9).
8. **Prefix everything global with `nk_`:** run flags, `GlobalsSetValue` keys, entity tags, translation keys.
   The linter warns otherwise.

---

## 1. Architecture

### 1.1 Runtime picture

```
 Player A's PC                                                   Player B's PC
 ┌───────────────────────────────────────────────┐               ┌─────────────────────────┐
 │ noita_proxy.exe (Entangled Worlds, Rust)  ◄───┼─ Steam P2P ───┼─► noita_proxy.exe        │
 │        ▲ local TCP 127.0.0.1:21251             │   or direct IP│        ▲                │
 │ Noita ─┴─ mod quant.ew (EW, unsafe: DLLs)     │               │ Noita + quant.ew        │
 │        └─ extra module: mods/noita_kilpakentta/files/ew_module.lua │ + noita_kilpakentta          │
 │             └─ core/app.lua ──► systems (match, arena, progression, draft, perks, cards, lobby, ui)
 └───────────────────────────────────────────────┘               └─────────────────────────┘
 Standalone (EW disabled): init.lua callbacks ──► core/app.lua (net = net_local loopback; this client = host)
```

### 1.2 Who owns what

The **host** (`ctx.is_host`) runs `match/match_controller.lua`. It decides:

- the roster, match seed, arena, origin and spawn slots;
- phase transitions and deadlines;
- the scoring, and when the match ends.

It broadcasts each decision as a message (`protocol.lua`).

**Each client** owns its own player. It:

- applies teleports, heals, loadout, perks, cards and spells **to its own player only**;
- computes its own offers from the broadcast seed;
- reports its picks, readiness and deaths.

| Synced by EW (free) | Synced by Noita Kilpakenttä (messages) |
|---|---|
| Player position and inputs | Lobby settings, roster, match seed |
| Wand fire, replayed deterministically on each client with synced RNG | Phase changes and deadlines (host clock: frame numbers) |
| **Inventories**: wands, spells, stats (hash check every 5 frames; call `force_update_inventory()` after non-vanilla edits) | Picks (for display, validation and the summary strip) |
| **Perks** (every ~120 frames) | Eliminations (`died`), fight, round and match results |
| Terrain (128-px chunks; not box2d bodies, not visual colours) | Arena id, origin and spawn slots |
| Most entities (Rust entity sync; tags control it) | Death-zone state |

> **The replication rule.** Anything that changes how a *shot* behaves must be one of:
>
> - a spell or always-cast **on the wand**;
> - a **wand stat**;
> - a **perk that EW syncs**.
>
> Never add a local-only `ShotEffectComponent` or `script_shot` LuaComponent for gameplay. The other clients
> replay your shots on their copy of you, which doesn't have it, so the bullet behaves differently on their
> screens. The design keeps cards to wand stats for exactly this reason. Verify perks in spike S6.

### 1.3 Module map

| File (`mods/noita_kilpakentta/…`) | Responsibility | Phase |
|---|---|---|
| `init.lua` | entry: materials, EW registration or standalone callbacks, Mod* patches | 0+ |
| `settings.lua` | personal mod settings (dev tools, log level, EW-PvP takeover) | 0 |
| `files/ew_module.lua` | thin EW hook forwarder | 0 |
| `files/scripts/core/{app,config,log,state_machine,util}.lua` | app object, tunables, logging, FSM, seeded RNG helpers | 0–1 |
| `files/scripts/net/{ew_adapter,net_local,protocol}.lua` | transport and message kinds; ONLY place for EW internals | 1 |
| `files/scripts/player/{player_util,death,loadout}.lua` | local player control, elimination, starting wands | 1, 4 |
| `files/scripts/arena/{arena_registry,arena_loader,death_zone}.lua` | arena data, stamping, out-of-bounds and sudden death | 2 |
| `files/scripts/match/{match_controller,scoring}.lua` | host state machine, scoring | 3 |
| `files/scripts/phases/{progression,edit_window}.lua` | progression orchestration, edit window | 5, 9 |
| `files/scripts/draft/{spell_pool,spell_draft}.lua` | spell catalog, offers, picks, freeze | 6 |
| `files/scripts/perks/perk_draft.lua` | perk offers and grants | 7 |
| `files/scripts/cards/{card_registry,card_defs}.lua` | wand-stat cards | 8 |
| `files/scripts/lobby/lobby.lua` | lobby UI, presets, settings broadcast | 10 |
| `files/scripts/ui/gui.lua` | shared GUI widgets | 5+ |
| `files/scripts/dev/arena_preview.lua` | dev panel (arena preview; later: kill-me, give-test-wand, start-test-fight) | 0+ |
| `files/data/{spell,perk}_catalog.lua` | **generated** by `tools/data/build_catalogs.py` | — |
| `files/arenas/<id>/…`, `files/arenas/index.lua` | **generated** by `tools/arena/*` | — |
| `files/materials/materials.xml` | unbreakable arena wall materials | — |

### 1.4 Determinism and seeds

- **Match seed.** The host picks it at match start (e.g. `Random(1, 2^30)` after
  `SetRandomSeed(GameGetFrameNum(), host_hash)`) and broadcasts it in `match_start`.
- **Per-offer seeds.** Derive them as
  `util.hash(peer_id) + phase_no * 7919 + kind_salt, match_seed`, then call `util.weighted_sample(...)`. Every
  client can recompute any offer, so offers never need to be sent; only picks are broadcast.
- **Avoid frame-number seeding** for anything that must match across peers. Vanilla wand code does this, and EW
  compensates for wand fire only.

---

## 2. Environment and test rig

The one-time tool setup is in [`ARENA_TOOLING.md` §2](ARENA_TOOLING.md#2-one-time-setup). It was already done in
the skeleton session: venv, data extraction, palette, catalogs and LuaLS stubs.

**User actions needed before Phase 0.** Items 1-3 were **done on 2026-12-02**: EW 1.6.8 installed, unsafe mods allowed, mod linked into `<Noita>\mods\noita_kilpakentta`. Item 4 is still open. Re-check any time with `tools\setup\check_env.ps1`.

1. **Update Entangled Worlds to ≥ 1.6.8.** 1.6.2 is installed. Use the proxy's self-update button or the GitHub
   release. **All players must run the same EW version.**
2. **Allow unsafe mods** in Noita's Mods menu. Currently `mods_sandbox_enabled=1`. EW needs this; Noita Kilpakenttä
   itself does not.
3. **Approve linking the mod:** `tools\setup\link_mod.ps1` creates
   `<Noita>\mods\noita_kilpakentta → <repo>\mods\noita_kilpakentta`. Then enable *Noita Kilpakenttä (dev)* in the Mods menu.
4. **Arrange a second client** (options below).

### Two-client options

| Option | How | Status |
|---|---|---|
| **A. Two PCs** (LAN/Internet) | Both install EW (proxy) and the Noita Kilpakenttä zip (`package_mod.ps1`). Host: proxy → create lobby (Steam or IP) → share the ID. Guest joins. Both start Noita and a New Game with the mods enabled. | standard EW flow |
| **B. A friend over Steam** | Same as A. Send them `dist\noita_kilpakentta-<ver>.zip` and the EW link. | standard |
| **C. One PC, two instances** | Second copy of the game folder started with `-always_store_userdata_in_workdir` (separate saves). Second proxy on another port, with `NP_NOITA_ADDR` set for the second Noita so its EW mod talks to it. | **EXPERIMENTAL**: try in spike S8, keep if it works |
| **Solo** | EW disabled → standalone mode in `noita_dev.exe`. Dev panel, training dummy, "kill me" button. | for everything except networking |

---

## 3. Phases

Each phase lists its **Goal**, **Tasks**, **Acceptance** criteria and **Test**. "User test" means a script the
user runs (rule 0.2-2).

### Phase 0 — Setup and spikes (de-risk before building)

**Goal:** confirm the six risky assumptions from the research and choose the world strategy.

**Tasks**

**0.1 Setup.** Walk the user through items 1–4 of §2 and re-run `check_env.ps1` until everything shows OK.

**0.2 Standalone smoke test** (user test). EW disabled, *Noita Kilpakenttä (dev)* enabled, Mods settings →
*Developer tools* ON, launch `noita_dev.exe`, New Game.

- **Expect:** the console shows `[noita_kilpakentta] standalone mode…` and `local player spawned`, and the dev panel
  appears at the left.
- **Then:** for each of the 3 arenas, click *Stamp here + go to spawn 1*.
  - Spawns: no falling through, no being stuck in rock.
  - Walls are **unbreakable**: test with the Digging-bolt wand and a bomb. Use CheatGUI or Spell Lab Shugged to
    get spells.
  - The custom wall texture shows.
  - *Re-stamp* restores dug terrain.
  - The S1..Sn buttons teleport correctly.
- **Record:** whether `Ctrl+R` or a restart is needed to see a changed PNG.

**0.3 EW smoke test** (user test, 2 clients). EW in normal co-op mode, both with Noita Kilpakenttä.

- **Expect:** each console shows `hello from <peer> (Noita Kilpakenttä 0.1.0-dev)`.
- **Optional:** change `MOD_VERSION` on one side to see the mismatch warning on screen.

**0.4 Spikes.** For each, write the minimal test code (often a dev-panel button), run it as a user test, and
record the outcome in `DECISIONS.md`.

- **S1 Hostility.** Host selects *PvP*, with and without *Enable friendly fire*. Can A's spark bolt damage B?
  Expected from code reading: friendly fire is **required** (remote players join herd `player_pvp` only then).
- **S2 PvP takeover.** EW ≥1.6.8 + PvP mode + setting *Take over EW PvP* ON.
  - Players are **not** teleported to vanilla biomes, and no Holy Mountain timer runs.
  - Dying calls our handler (log line `eliminated (killer: …)`) instead of moving the player to a Holy Mountain.
  - No Lua errors.
  - If this fails, the fallback is EW *local health* mode without `pvp`. We then handle hostility (herds) and
    death ourselves (S5).
- **S3 World strategy** (the biggest decision). Test three variants.
  - **(a) Normal EW world:** stamp `twin_spires` at the same far-away coordinates on both clients (e.g. a fixed
    point high in the sky, or `x = ±BiomeMapGetSize()*512*k` parallel-world offsets). Dig on A: does B see it?
  - **(b) Re-stamp:** after digging, both clients re-stamp with `load_even_if_duplicate=true`. Is the terrain
    identical again on both?
  - **(c) Game-mode variant:** a test copy with `is_game_mode="1"`, `ModMagicNumbersFileAdd` with
    `BIOME_MAP` → a Lua map filled with one `_EMPTY_` biome, plus an empty `data/biome/_pixel_scenes.xml`, as
    Noita Arena does. Both choose the mode in New Game: does EW connect and sync terrain?
  - **Decide:**
    - placement (fresh copy per fight at rotating coordinates vs re-stamp in place);
    - world (normal vs custom game mode);
    - whether `DoesWorldExistAt` waiting is needed.
- **S4 Wand-edit replication.**
  - On A, change the held wand's cast delay via Lua, call `force_update_inventory()`, and fire: does B see the
    new rate?
  - Add a spell with `CreateItemActionEntity` + `EntityAddChild` (or `AddGunAction`): is it replicated?
- **S5 Death path.**
  - In EW PvP/local-health mode, does EW keep the player alive at 0 HP and call `pvp.move_next_hm(true)`?
  - Without EW (standalone): does our planned `wait_for_kill_flag_on_death` + `damage_received(is_fatal)` path
    avoid Game Over?
  - Does `damage_received` run before HP is subtracted?
- **S6 Perk replication.** A takes BOUNCE (a `ShotEffectComponent` perk) via `perk_pickup(..., true)`. Do A's
  shots bounce on B's screen? Repeat with GLASS_CANNON (stats) and PROJECTILE_REPULSION (child entity). This
  decides whether perks need extra replication.
- **S7 Edit window.** `GetGameEffectLoadTo(p, "EDIT_WANDS_EVERYWHERE", true)` with `frames = 1800`: can you edit
  wands mid-world? After setting `frames = 1`, is editing disabled again?
- **S8** (optional) Two-client option C on one PC.

**Acceptance:** every spike has a recorded outcome and decision; the world strategy is chosen; `GAME_DESIGN.md`
is updated if any rule changed.

### Phase 1 — Core framework

**Goal:** two clients can enter a test fight, eliminate each other and see the result, using the real message
layer.

**Tasks**

**1.1 Roster.** In `ew_adapter`/`net_local`:

- track the roster by diffing `players()` every frame → `on_join`/`on_leave` events;
- provide `is_host()`, `my_peer_id()`, `peer_name(peer)`;
- in EW mode, map entity → peer via EW player data. This is **EW-internal**; keep it in the adapter.

**1.2 `player_util`:**

- `lock(p)`/`unlock(p)`: ControlsComponent `enabled`, plus disabling CharacterData and PlatformShooter as Noita
  Arena does, and InventoryGuiComponent while menus are open;
- `cleanse(p)`: stains and ingestions from `data/scripts/status_effects/status_list.lua`, fire timers, timed effect
  children; keep `perk_entity` children;
- `kill_projectiles_near(x, y, r)`;
- `prepare_for_match(p)`:
  - `wait_for_kill_flag_on_death`;
  - a permanent `PROTECTION_POLYMORPH`;
  - levitation per settings;
  - HP per settings;
  - tag `nk_player`.

**1.3 `death.lua`.** Detect elimination using the path chosen in S5. Send `died {fight_no, killer}`, then switch to
spectator mode:

- hide the player (sprite off or move to a safe box), invulnerable;
- camera via `GameSetCameraFree(true)` + `GameSetCameraPos` following a living player;
- restore on the next fight.

**1.4 Dev panel additions:**

- *Kill me* (inflict lethal damage);
- *Heal*;
- *Start test fight (host)*: stamp `proving_grounds`, assign slots, teleport everyone, 3-s countdown, fight until
  ≤1 alive, print the winner.

**1.5 Training dummy** `files/entities/nk_dummy.xml`:

- DamageModel with a huge HP pool and `ui_report_damage`;
- a hitbox and a simple sprite, reusing a vanilla sprite path referenced by name (don't copy files).

**1.6 Debug view.** EW's `on_draw_debug_window(imgui)` hook shows phase, roster, seed and scores.

**1.7 Match flags.** At match start, set `no_progress_flags_perk/action/animal` (see the `init.lua` comment).

**Acceptance:** with 2 clients, the host starts 3 test fights in a row:

- both players spawn on opposite spawns;
- damage works;
- the loser spectates and the winner is announced on both screens;
- no Lua errors; nobody sees Game Over.

**Test:** a user test with option A/B/C. Solo: the standalone test fight vs the dummy plus *Kill me*.

### Phase 2 — Arena system

**Goal:** a fresh arena every fight, reliable placement, spawns, cleanup, out-of-bounds and sudden death.

**Tasks**

- **2.1** Implement the placement strategy chosen in S3, e.g. rotating origins over K slots far from anything,
  or re-stamping in place. Wait until `arena_loader.is_ready()` (with a timeout and retry) before teleporting.
- **2.2** Spawn assignment. The host does a seeded shuffle of spawn indices → `slots[peer]`. With 2 players,
  pick the pair of spawns that are farthest apart.
- **2.3** Cleanup before each fight:
  - kill projectiles, items and physics bodies in the rect (`PhysicsBodyIDQueryBodies` → `EntityKill`);
  - `RemovePixelSceneBackgroundSprites`;
  - `ConvertMaterialOnAreaInstantly` for stray liquids if re-stamping doesn't cover it.
  - Never `ConvertMaterialEverywhere`: it is permanent and global.
- **2.4** `death_zone.lua`:
  - static out-of-bounds damage (rect + margin; damage grows with distance; `EntityInflictDamage` on the local
    player only);
  - sudden death after `fight_time_limit`, shrinking toward the centre over `sudden_death_close_time`;
  - an on-screen edge indicator and a HUD warning.
- **2.5** Visibility. Make sure arenas aren't dark or fogged: a `REMOVE_FOG_OF_WAR` game effect on players during
  fights (EW's PvP does this), plus light sources if needed. Check night time: freeze
  `WorldStateComponent.time` if needed.
- **2.6** Pool filtering by `settings.arena_tags_any` and `players_max >= #roster`, with `random_no_repeat`
  selection.
- **2.7** Content: generate 5+ more M/L arenas with the `ARENA_TOOLING` workflow. Get the user's review of the
  previews.

**Acceptance:** 10 consecutive test fights on random arenas:

- terrain is fresh each time;
- no spawning inside rock;
- anyone who escapes the rect dies to the zone;
- sudden death ends a stalled fight within ~150 s;
- peers agree on the arena and spawns (log both).

### Phase 3 — Match controller, scoring and HUD

**Goal:** the full points → rounds → match flow for 2–4 players, without progression yet.

**Tasks**

- **3.1** `scoring.lua` (pure): record fight results (including draws), round winner and losers, match winner,
  standings.
- **3.2** `match_controller.lua` states: lobby → countdown → fight → fight_over → round_over → match_over, using
  `core/state_machine.lua` and host-only ticks (`on_world_update_host`):
  - host deadlines are frame numbers, broadcast to clients;
  - a fight ends at ≤1 alive, or on draws;
  - leavers are removed from the roster.
- **3.3** Client handlers for `match_start`, `fight_start`, `died`, `fight_end`, `round_end`, `match_end`.
- **3.4** HUD (`ui/gui.lua`):
  - a scoreboard (points this round, rounds won);
  - the fight timer, and the sudden-death warning;
  - a kill feed;
  - round and match banners (`GamePrintImportant` is fine at first).
- **3.5** Match end: a standings screen and a host *Rematch* button that resets state.

**Acceptance:** a full duel to 5 rounds and a 3-player FFA to 3 rounds complete, with correct scores on every
client, draws replayed, and a leaver handled.

### Phase 4 — Starting loadout

**Tasks**

- **4.1** Strip vanilla starting items: `GameKillInventoryItem` for the starting wands and potion, like Daily
  Practice.
- **4.2** Create the two preset wands.
  - Start from `EntityLoad("data/entities/items/wand_level_01.xml")`, or a mod wand XML with a fixed sprite.
  - Delete its procedural spells (kill the action children).
  - Set AbilityComponent stats with `ComponentSetValue2` / `ComponentObjectSetValue2`:
    - `gun_config`: `deck_capacity`, `actions_per_round`, `reload_time`, `shuffle_deck_when_empty`;
    - `gunaction_config`: `fire_rate_wait`, `spread_degrees`, `speed_multiplier`;
    - `mana_max`, `mana`, `mana_charge_speed`.
  - Add spells with `AddGunAction` and pick up with `GamePickUpInventoryItem(p, wand, false)`.
- **4.3** Resolve `$STARTER` (`starter_spell_mode`, from the match seed) and `$DIGGER`, set HP, apply
  `starting_flask`.
- **4.4** Call `force_update_inventory()`. Verify both peers see identical wands; the log prints the wand stats.

**Acceptance:** on match start, both players hold exactly the preset wands, which are identical across peers;
the starter spell follows the mode setting.

### Phase 5 — Progression framework

**Tasks**

- **5.1** Workshop rooms: a small room PNG made with the arena tools (tag `room`), one slot per player, stamped
  per the S3 strategy. Players are teleported in for the phase.
- **5.2** Sub-phase state machine on the host: spells → perk → card → edit, each with a `deadline_frame` from the
  settings timers. Advance when everyone has sent `ready`/`picked`, or at the deadline. Clients auto-pick at
  random on their own deadline, just before the host does.
- **5.3** UI kit (`ui/gui.lua`):
  - a modal panel built with `GuiImageNinePiece`;
  - card or spell tiles with icon, name and tooltip;
  - a timer bar and a "waiting for others" indicator;
  - a summary strip of everyone's picks.

  While a menu is open, disable `InventoryGuiComponent` to stop click-through, and lock movement.
- **5.4** Loser bookkeeping from `round_end`: who gets the bonus this phase. The opening phase has no bonus.

**Acceptance:** an empty progression phase (sub-phases with placeholder "pick 1 of 3 dummy items") runs between
rounds for all players, honours timers, ends early when everyone is ready, then the next fight starts.

### Phase 6 — Spell draft

**Tasks**

- **6.1** `spell_pool.lua`:
  - load `files/data/spell_catalog.lua`, and the runtime `actions` table via
    `dofile_once("data/scripts/gun/gun_actions.lua")` for sprite, name, description and max uses;
  - filter by status, enabled categories and the tier rule (`GAME_DESIGN` §6.1; levels > 6 count as tier 4);
  - weight by vanilla probability.
- **6.2** Offer generation, deterministic from the match seed and peer:
  - per-category counts;
  - insert the frozen spell, then apply `freeze_penalty` (take from the largest categories, minimum
    `spell_picks + 1`);
  - for losers, apply `extra_offer_per_category` if that bonus is chosen.
- **6.3** Pick UI:
  - category columns of spell icons; shift-hover shows details;
  - pick N (+ bonus), then an optional *Freeze* toggle on one unpicked spell; Confirm.
  - Broadcast `picked {kind="spells", ids, frozen}`.
- **6.4** Grant the spells: `CreateItemActionEntity(id, x, y)` + `GamePickUpInventoryItem(p, e, false)` into the
  full inventory, then `force_update_inventory()`.
- **6.5** Refill limited-use charges at fight start (`refill_limited_uses`): set every held spell's
  `ItemComponent.uses_remaining` to the action's `max_uses`.
- **6.6** Build tooling: add `--check` to `build_catalogs.py` so it fails if any category has fewer than
  `count + freeze` spells available at tier 1.

**Acceptance:**

- all 5 categories show up;
- counts change with the settings;
- freeze reappears next phase with the reduced offer;
- losers get +1 pick;
- picked spells appear in the inventory on every client;
- banned spells never appear in 200 generated offers (add a dev-panel "simulate offers" button that logs them).

### Phase 7 — Perk pick

**Tasks**

- **7.1** Fetch EW's `docs/perks_that_dont_work_properly.md` from GitHub (read only), compare it with
  `perk_rules.json`, and ban or flag accordingly. Rebuild the catalogs.
- **7.2** Offers: 3 perks from the pool, honouring stackable flags, `stackable_maximum`, `max_in_perk_pool` and
  already-owned non-stackables (`GameHasFlagRun("PERK_PICKED_"..id)`).
- **7.3** UI with perk icons (`ui_icon` from `perk_list`), names and descriptions via `GameTextGetTranslatedOrNot`.
- **7.4** Grant: `dofile_once("data/scripts/perks/perk.lua")`, then
  `perk_pickup(0, player, PERK_ID, false, false, true)`. Verify replication per S6.

**Acceptance:** perks are offered, granted and visible on the HUD of the owner. Effects are visible to the
opponent where relevant (S6).

### Phase 8 — Wand-stat cards

**Tasks**

- **8.1** `card_registry.lua`:
  - load `card_defs.lua`;
  - `offer()` uses rarity weights, no duplicates, and the `requires` filter against the player's wands;
  - `apply(card, wand)` maps stats to fields (see the `card_defs.lua` header), clamps min/max, then calls
    `force_update_inventory()`.
- **8.2** UI: 5 cards → pick 1 → choose Wand 1 or 2, with a live before → after preview of the numbers.
- **8.3** Broadcast `picked {kind="card", ids={card}, wand=n}` for the summary.

**Acceptance:** each card's effect is visible in the vanilla wand tooltip on the owner's and the opponent's
client (S4 rules); rarity frequencies look right over 200 simulated offers.

### Phase 9 — Edit and test window

**Tasks**

- **9.1** On entry: `GetGameEffectLoadTo(p, "EDIT_WANDS_EVERYWHERE", true)` with `frames = edit_window*60`, a
  fresh room re-stamp, and a training dummy spawned.
- **9.2** A *Ready* button (sends `ready`); the host ends the window early when everyone is ready.
- **9.3** On exit: expire the effect (`frames = 1`), kill projectiles, `force_update_inventory()`, then
  teleport to the fight.

**Acceptance:** players can rearrange spells between wands, test-fire safely without hurting each other, and
can't edit wands during fights.

### Phase 10 — Lobby and settings

**Tasks**

- **10.1** A lobby room/state after all players spawn (messages work only after spawn).
  - The host panel has presets (Standard / Quick / Chaos / Custom) and grouped settings from
    `config.defaults`: number steppers, toggles, category counts.
  - Clients see a read-only summary.
- **10.2** Ready-up and a *Start* button for the host, enabled when every peer's hello reported the same
  version/protocol and ≥2 players are ready.
- **10.3** Broadcast `lobby_settings` at start, validate ranges, and freeze the settings for the match.
- **10.4** Optionally persist the host's last settings: `GlobalsSetValue` in the current run, or mod settings via
  `ModSettingSet`.

**Acceptance:** every setting in `GAME_DESIGN` §9 can be changed in the lobby and takes effect; mismatched
versions block the start with a clear message.

### Phase 11 — PvP hardening and balance

**Tasks**

- **11.1** Playtest sessions (5+ matches). Collect per-match logs: fight lengths, picks, winners. Tune the
  defaults (HP, timers, tiers, offers).
- **11.2** Review the spell and perk flags marked `review`; move items between allowed, banned and patched.
  - Patch, rather than ban, where possible: append files to `gun_actions.lua` / `perk_list.lua` that rewrite
    behaviour, e.g. a non-lethal BLOOD_MAGIC, or a SAVING_GRACE adapted to our elimination path.
  - Make ALWAYS_CAST and GAMBLE draw only from our pool.
- **11.3** Robustness:
  - leaver during a phase;
  - host leaving (EW ends the session; detect it and show a message);
  - late joiner (spectate until the match ends);
  - a periodic state-hash check (phase, round, scores) between host and clients, with a resync message on
    mismatch.
- **11.4** Performance: profile with `Ctrl+P` in `noita_dev.exe` on arenas with liquids. Cap hazard sizes in the
  generator if needed.
- **11.5** Fairness: the host sanity-checks `died` messages, e.g. ignores deaths reported during the countdown.

### Phase 12 — Content and polish

- 12+ arenas (M/L) covering themes, made both by hand and generated.
- Card frame art and per-card icons in `files/ui_gfx/cards/`. Placeholder icons can be generated by script; the
  user may hand-draw final art.
- Sounds: use vanilla FMOD events by name; no audio files copied.
- English text in `translations.csv`, appended to `common.csv` at init the way EW does.
- Help text in the lobby and a *How to play* panel.
- Optional ROUNDS-style **block/parry** ability (`GAME_DESIGN` §10), only if the user wants it.

### Phase 13 — Release

- **Friends release:** `package_mod.ps1` → zip, plus a short `INSTALL.txt` (install EW, allow unsafe mods,
  extract into `mods/`, enable both, host settings). Tag the version and keep a changelog.
- **Later Workshop release** as **Noita Kilpakenttä** (D15). Describe it as inspired by ROUNDS; never lead with "ROUNDS". Then:
  - `workshop.xml` with tags `game modes,mod dependencies` and an EW requirement in the description;
  - a 16:9 `workshop_preview_image.png`;
  - upload with `noita_dev.exe -workshop_upload` (user-run; it needs their Steam account), and keep
    `workshop_id.txt`;
  - `CREDITS.md` with EW attribution if any EW code was adapted.

---

## 4. Testing strategy

| Layer | What | Who / how |
|---|---|---|
| Static | `tools\lint\check_lua.py` (syntax, sandbox-safety, `nk_` prefixes); LuaLS diagnostics in VS Code; `tools\arena\validate.py`; `tools\data\build_catalogs.py` warnings | Claude, every change |
| Solo in-game | standalone mode in `noita_dev.exe`: dev panel, dummy, *Kill me*, simulated offers | user test scripts |
| Multiplayer | 2–4 clients via EW (options A/B/C) | user test scripts per phase |
| Regression | after each EW or Noita update: re-run spikes S1–S6 and `check_env.ps1`; re-extract data and rebuild catalogs if `_version_hash.txt` changed | Claude + user |

**Logging conventions.** Use the `log.lua` levels with the prefix `[noita_kilpakentta]`. Log every state transition
with the frame number and phase/fight/round numbers, so two clients' logs can be lined up. Ask the user for both
logs when debugging sync issues.

**Test script template** (paste into chat):

```
Test <phase>.<n> - <name>        Build: noita_kilpakentta <MOD_VERSION>, EW <ver>
Setup: <mods enabled / EW mode / settings>
1. <step>  -> expect: <result>
...
Send back: [noita_kilpakentta] console lines (or logger.txt), screenshot of <x>, and any red error text.
```

---

## 5. Risk register

| # | Risk | Impact | Mitigation | Watch in |
|---|---|---|---|---|
| R1 | EW internals change (PvP takeover, `ctx` fields) | mode breaks after an EW update | all access in `ew_adapter.lua`; spikes rerun on update; propose an upstream "round controller" capability (`ctx.cap`) PR to EW | 0, 11 |
| R2 | Players can't damage each other / herds | no PvP | S1; fallback: set herds ourselves (`GenomeDataComponent.herd_id`) on remote avatars | 0, 1 |
| R3 | Terrain desync on custom arenas | unfair fights | S3; explicit air in PNGs; fresh copy per fight; avoid box2d | 0, 2 |
| R4 | Spell/perk effects not replicated | ghost hits / misses | the replication rule (§1.2); S4/S6 | 0, 6–8 |
| R5 | Real player death → Game Over | session over | S5; `wait_for_kill_flag_on_death`; never kill the player entity | 0, 1 |
| R6 | Matches too long / fights too slow (vanilla damage) | boredom | timers, sudden death, Quick preset, HP knob | 11 |
| R7 | Liquids/fire lag + sync bandwidth | stutter | generator warns above 8%; small hazards; `*_static` liquids | 2, 11 |
| R8 | Version mismatch between players | silent RPC misrouting | hello handshake; start blocked on mismatch | 0, 10 |
| R9 | Host leaves | match lost | detect, show a message; nothing else is possible with EW | 11 |
| R10 | Game update changes data | catalogs stale | `check_env` compares the version hash; re-extract + rebuild | any |
| R11 | Naming/trademark and Modding Agreement | takedown / legal | original public name; free, non-commercial; no game assets redistributed | 13 |

---

## 6. Reference cheat sheet

**Units and conventions**

- **HP:** internal 1.0 = 25 displayed HP; the player default `hp=4` = 100 HP.
- **Time:** 60 frames = 1 s; cast delay and recharge are in frames.
- **Screen:** ~427×242 world px (`VIRTUAL_RESOLUTION`; don't change it).
- **Spawn points:** feet pixel; entity y = feet y − 3. The collision box is y −4.5..+2.1 and the hitbox
  y −12..+4.

**Init-time only** (file scope / `OnModInit` / `OnModPostInit` / `OnMagicNumbersAndWorldSeedInitialized`):
`ModLuaFileAppend`, `ModTextFileSetContent`, `ModMaterialsFileAdd`, `ModMagicNumbersFileAdd`,
`ModImageMakeEditable`.

**Common calls**

- **Entities:** `EntityGetWithTag("player_unit")`, `EntityGetFirstComponentIncludingDisabled(e, "X")`,
  `ComponentGetValue2/SetValue2`, `ComponentObjectGetValue2/SetValue2(comp, "gun_config"|"gunaction_config", field)`,
  `EntityApplyTransform`, `EntityInflictDamage`.
- **Effects:** `GetGameEffectLoadTo(e, "PROTECTION_ALL", true)` → set `frames`.
- **Arenas:** `LoadPixelScene(mat, colors, x, y, bg, skip_biome_checks, skip_edge_textures, {}, 50, load_even_if_duplicate)`,
  `DoesWorldExistAt(x1, y1, x2, y2)`.
- **Spells and perks:** `CreateItemActionEntity(id, x, y)`, `GamePickUpInventoryItem(p, item, false)`,
  `GameKillInventoryItem(p, item)`, `AddGunAction(wand, id)`,
  `perk_pickup(0, p, ID, false, false, true)` (after `dofile_once("data/scripts/perks/perk.lua")`).
- **GUI:** `GuiCreate`/`GuiStartFrame`/`GuiIdPushString`/`GuiButton`/`GuiImage`/`GuiImageNinePiece`/`GuiText`/
  `GuiGetPreviousWidgetInfo`/`GuiGetScreenDimensions`; `GameGetCameraBounds()` for world → screen.
- **Randomness:** `SetRandomSeed(a, b)` then `Random(a, b)` / `Randomf(a, b)`.

**Death handling.** `DamageModelComponent.wait_for_kill_flag_on_death = true`, plus LuaComponent
`script_damage_received` → `damage_received(damage, message, entity_thats_responsible, is_fatal, projectile)` and
`script_damage_about_to_be_received` → `damage_about_to_be_received(damage, x, y, responsible, crit_chance)`, which
returns `damage, crit`.

**EW hooks** (module table): `on_late_init`, `on_local_player_spawn(my_player)`, `on_world_update`,
`on_world_update_host`, `on_world_update_client`, `on_new_player_seen(pd, count)`,
`on_client_spawned(peer, pd)`, `on_new_entity(ents)`, `on_draw_debug_window(imgui)`, `on_should_send_updates`;
undocumented: `on_projectile_fired`, `on_player_died`.

**EW sync tags:**

| Tag | Effect |
|---|---|
| `ew_synced` | force sync |
| `ew_no_enemy_sync` | opt out |
| `ew_unique` | one copy per chunk across peers |
| `ewext.notrack(ent)` | local only |

**EW PvP internals** (v1.6.2 = master):

- hook entries `{fn, system_name="pvp"}` in `ctx.hook[...]`;
- `dofile_once("mods/quant.ew/files/system/pvp/pvp.lua")` returns the module table;
- `local_health` calls `pvp.move_next_hm(true)` on death;
- kill credit is in `pvp.last_damage`.

**Paths.**

- Unpacked vanilla data: `vendor/noita-data/data/…`.
- EW: `C:\Program Files (x86)\Steam\steamapps\common\Noita\mods\quant.ew\` (read-only reference).
- Logs: `<Noita>\logger.txt`.
- Saves: `%USERPROFILE%\AppData\LocalLow\Nolla_Games_Noita\save00\` (`mod_config.xml` = enabled mods and order).
