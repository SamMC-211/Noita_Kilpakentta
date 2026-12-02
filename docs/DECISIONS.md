# Decision log

Newest last. Each entry gives the date, the decision, why, and its status.

| # | Date | Decision | Why | Status |
|---|---|---|---|---|
| D1 | 2026-12-02 | Build as a **safe add-on to Noita Entangled Worlds** (`ModLuaFileAppend` into `quant.ew/files/api/extra_modules.lua`), not on Noita Arena / Noita Online. | User choice. Research: EW is MIT/Apache, actively released (v1.6.8), syncs wand fire, terrain and inventories, and supports Steam plus direct IP. Noita Arena is unlicensed and Steam-only. | decided |
| D2 | 2026-12-02 | **2–4 players, FFA; 1v1 playable first.** Teams later. | User choice. | decided |
| D3 | 2026-12-02 | **Progression = spell draft (5 categories, 2 shown each, pick 2, freeze 1 with a smaller next offer) → perk 1 of 3 → wand-stat card 1 of 5 → 30 s edit/test window.** Two starting wands: starter damage spell + basic digger. Vanilla spell damage. | User's own design (replaces the ROUNDS card list). | decided |
| D4 | 2026-12-02 | **Arenas 1–2 screens with a follow camera.** | User choice. | decided |
| D5 | 2026-12-02 | **Progression after each best-of-3 round**; match first to 5 (duel) / 3 (FFA). | User choice (cadence); the FFA count is a default. | decided |
| D6 | 2026-12-02 | **Everyone progresses every round; round losers get a bonus** (default +1 spell pick). | User choice (bonus type is a default). | decided |
| D7 | 2026-12-02 | **Friends-first release; Workshop later** under an original name. | User choice. | decided |
| D8 | 2026-12-02 | Repo layout mirrors the game's virtual FS: `mods/noita_kilpakentta/…` (junction-linked into `<Noita>/mods`). | `dofile_once("mods/noita_kilpakentta/…")` paths resolve in the editor and the game alike. | done |
| D9 | 2026-12-02 | **Standalone mode** when EW is disabled: the same app runs solo with a loopback net layer. | Solo development and arena preview without a second client. | done |
| D10 | 2026-12-02 | Network transport = 3 fixed RPCs (`hello`, `msg`, `msg_fast`) with string message kinds. | EW RPC ids are positional; this keeps the protocol stable as features grow. | done |
| D11 | 2026-12-02 | Cards only modify **wand stats** (synced by EW inventory sync); no local-only shot components. | The replication rule (`IMPLEMENTATION_PLAN.md` §1.2). | decided |
| D12 | 2026-12-02 | Starter spell variety = lobby setting `starter_spell_mode`, default `mirrored_random` over {Spark bolt, Spitter bolt, Bouncing burst, Energy sphere}. | The user's wording allows several readings. | **confirm with user** |
| D13 | 2026-12-02 | Unbreakable border material `nk_arena_wall` (durability 120000); arenas paint explicit air everywhere. | Vanilla max durability is 14; explicit air makes re-stamping reset the terrain. | done |
| D14 | 2026-12-02 | Exclude `slime` from the arena palette. | RGB-ambiguous with `honey` (`E8BD5A`) in vanilla `materials.xml`. | done |
| D15 | 2026-12-02 | Project name **Noita Kilpakenttä**: mod id/folder `noita_kilpakentta`, code prefix `nk_`, project folder `Noita_Kilpakentta`. | User choice. Original Finnish name ("competition ground / arena"), so no ROUNDS trademark issue. | done |

## Pending (from Phase 0 spikes)

| Spike | Question | Outcome | Decision |
|---|---|---|---|
| S1 | Is EW "Enable friendly fire" required for players to hurt each other in PvP mode? | — | — |
| S2 | Does removing EW `pvp` hooks + patching `pvp.move_next_hm` work on EW ≥1.6.8? | — | — |
| S3 | World strategy: normal world vs custom game mode; fresh copy vs re-stamp | — | — |
| S4 | Do Lua wand edits / added spells replicate after `force_update_inventory()`? | — | — |
| S5 | Death path: EW local_health vs own `wait_for_kill_flag_on_death`; `damage_received` ordering | — | — |
| S6 | Do perks (BOUNCE, GLASS_CANNON, PROJECTILE_REPULSION) behave identically on the remote replay? | — | — |
| S7 | Does a timed `EDIT_WANDS_EVERYWHERE` effect enable and disable wand editing cleanly? | — | — |
| S8 | Can two clients run on one PC (second install + second proxy)? | — | — |
