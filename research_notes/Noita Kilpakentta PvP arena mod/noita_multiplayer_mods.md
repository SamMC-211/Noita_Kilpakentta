# Noita multiplayer mods as a base for a ROUNDS-style PvP arena mode (Entangled Worlds, Noita Arena / Noita Online, Noita Together, NoitaMP)

Research date: 2026-12-01. "Local" sources = the user's installed EW v1.6.2 at `C:\Program Files (x86)\Steam\steamapps\common\Noita\mods\quant.ew\` (read-only; nothing modified or launched). GitHub facts come from the GitHub REST API and raw files fetched on 2026-12-01. Line numbers refer to the local 1.6.2 files unless stated.

## 1. Entangled Worlds (EW): architecture, public API for add-ons, load order, docs, latest version

### Takeaway
EW has two halves. The Rust `noita_proxy.exe` does the networking (Steam P2P or direct IP), the lobby and settings UI, and the world model. The Lua mod `quant.ew` uses a Rust extension (`ewext.dll`) and NoitaPatcher, and talks to the proxy over a local TCP socket (127.0.0.1:21251).

An add-on plugs in by appending a module file onto `mods/quant.ew/files/api/extra_modules.lua`. EW then loads that module in its own Lua context: any `on_*` functions it returns become hooks, and `ew_api.new_rpc_namespace(id)` gives broadcast RPCs that can be reliable or unreliable.

The officially "stable" API is tiny: two Lua functions plus one crosscall. Everything else an add-on needs (`ctx.players`, `ctx.is_host`, the hook names) is internal but usable.

The latest release is **v1.6.8 (2026-10-20)**; the installed copy is **v1.6.2 (2025-07-06)**. The API files and `pvp.lua` are unchanged between the two.

### Cited Findings

#### Components and transport
- Install layout: `mods/quant.ew` contains the following:
  - `mod.xml`, `compatibility.xml` (`version_built_with="12"`), `init.lua`, `settings.lua`, `translations.csv`
  - `ewext.dll` (~1 MB)
  - `NoitaPatcher/` (`noitapatcher.dll` plus the `nsew` Lua world-access helpers)
  - `files/`, plus a `data/` folder of vanilla-file overrides

  `noita_proxy.exe` (~40 MB) and `steam_api64.dll` sit in the game root. — [local install listing](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/)
- `mod.xml`: name "Quant's Entangled worlds", `request_no_api_restrictions="1"`, `is_game_mode="0"`. — [local mod.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/mod.xml)
- The README tells players to enable unsafe mods ("In the 'Mods' menu, enable unsafe mods… enable the 'Quant's Entangled Worlds' mod"). It also says the proxy "is able to download and install the mod automatically". — [EW README](https://github.com/IntQuant/noita_entangled_worlds/blob/master/README.md)
- `init.lua` startup sequence:
  - Loads NoitaPatcher (`np = require("noitapatcher")`).
  - Calls `np.InstallShootProjectileFiredCallbacks()`, `np.EnableGameSimulatePausing(false)` and `np.InstallDamageDetailsPatch()`.
  - Then runs `ewext = require("ewext")`, with `./mods/quant.ew/?.dll` added to `package.cpath`.

  — [local init.lua L1-15](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua)
- `ewext` connects to the proxy at `127.0.0.1:21251` by default; the `NP_NOITA_ADDR` environment variable overrides this. — [ewext/src/net.rs](https://github.com/IntQuant/noita_entangled_worlds/blob/master/ewext/src/net.rs)
- Socket framing: a 4-byte little-endian length followed by a `bitcode`-encoded body, with `MAX_MESSAGE_LEN` = 64 MiB and TCP_NODELAY set. — [shared/src/message_socket.rs](https://github.com/IntQuant/noita_entangled_worlds/blob/master/shared/src/message_socket.rs)
- If the proxy connection fails, the mod does nothing else. Every 180 frames it prints "Entangled Worlds mod is enabled, but it couldn't connect to proxy! … If you want to play singleplayer, disable the mod and start a new game." — [local init.lua L596-604](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua)
- The proxy has two network backends: `PeerVariant::Tangled` (direct IP, the `tangled` crate) and `PeerVariant::Steam` (steamworks). Peer ids are 64-bit (SteamId-sized). — [noita_proxy/src/net/omni.rs](https://github.com/IntQuant/noita_entangled_worlds/blob/master/noita_proxy/src/net/omni.rs)
- Ways to connect, per the README:
  - Steam: "Create Lobby", then "Save lobby ID to clipboard" and share the ID.
  - CLI: `noita_proxy --host steam|<port>` to host, `noita_proxy --lobby <steam_code|ip:port>` to join.
  - A checkbox allows Steam networking without owning the game on Steam.

  — [EW README](https://github.com/IntQuant/noita_entangled_worlds/blob/master/README.md)
- Settings travel from proxy to mod as text lines `proxy_opt` / `proxy_opt_num` / `proxy_opt_bool <key> <value>`. The game mode is sent only as `shared_health` or `local_health`; PvP is a LocalHealth sub-mode signalled by a separate `pvp` option. — [noita_proxy/src/net/proxy_opt.rs](https://github.com/IntQuant/noita_entangled_worlds/blob/master/noita_proxy/src/net/proxy_opt.rs)
- The Lua side stores these settings in `ctx.proxy_opt`. — [local net_handling.lua L91-103](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/net_handling.lua)
- Proxy-to-mod control messages handled in `net_handling.proxy`:
  - `seed` calls `SetWorldSeed`.
  - `peer_id` and `host_id` set `ctx.is_host = ctx.my_id == ctx.host_id`.
  - `proxy_opt*` store settings.
  - `dc` marks a peer disconnected.
  - `leave` kills the peer's entity and sets `ctx.players[peer]=nil`.
  - `end_run` ends the run.
  - Flag messages: `normal_flag`, `slow_flag`, `moon_flag`, `stevari_flag`.

  — [local net_handling.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/net_handling.lua)
- Per-frame loop:
  - `OnWorldPreUpdate` runs `net.update()` (drains `ewext.netmanager_recv()`, then flushes).
  - It then scans new entity ids up to `EntitiesGetMaxID()` and calls `on_new_entity(arr)`.
  - It then calls `on_world_update_host` or `on_world_update_client`, followed by `on_world_update`.
  - `OnWorldPostUpdate` calls `on_world_update_post`, detects local wand fire, and sends `flush`.

  — [local init.lua L482-655](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua)

#### Message / RPC layer (Lua)
- Incoming wire kinds are set by the first byte:
  - 1 = mod message from a peer (8-byte peer id, then a bitser-serialized `{key, value}`)
  - 2 = proxy text message
  - 3 = proxy binary message

  Outgoing destination bytes are `DEST_FLAGS=0`, `DEST_PROXY=1`, `DEST_BROADCAST=2` and `DEST_PROXY_BIN=3`, with `+4` meaning reliable. — [local net.lua L110-205](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/net.lua)
- `net.send` always broadcasts. `net.send_to_host` is marked "TODO actually only send to host" and also broadcasts. — [local net.lua L207-225](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/net.lua)
- The Rust proxy does support `Destination::Peers` / `Peer` / `Host` / `Broadcast` internally; Lua just doesn't use them. — [noita_proxy/src/net.rs ~L987-998](https://github.com/IntQuant/noita_entangled_worlds/blob/master/noita_proxy/src/net.rs)
- How RPCs work:
  - Assigning a function to a namespace table registers an RPC. Calling it sends the args to all peers.
  - `rpc.opts_reliable()` and `rpc.opts_everywhere()` apply only to the *next* function defined; the opts are reset after each definition. "Everywhere" also runs the handler locally.
  - Inside a handler, `ctx.rpc_peer_id` and `ctx.rpc_player_data` identify the sender.
  - `rpc:create_var(name, cb)` makes a reliable, per-peer replicated variable that is re-sent on `on_should_send_updates`.

  — [local net.lua L20-108](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/net.lua)
- RPCs in API namespaces are keyed by the namespace id concatenated with a per-definition counter (`index = t._ew_id .. t._ew_index`, which then increments). — [local net.lua L57-65](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/net.lua)
- When incoming mod messages are dropped:
  - Until the local player has spawned (`ctx.ready`).
  - After the run ended (except `join_notify`).
  - When the sender has no player_data yet.

  — [local net.lua L78-90, L150-163](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/net.lua)
- Reliability semantics, per the EW example mod: a reliable RPC "will be called exactly once (unless a disconnection happens), and will be ordered the same way". — [ew_api_example/module.lua](https://github.com/IntQuant/noita_entangled_worlds/blob/master/ew_api_example/module.lua)

#### Player and host model
- `ctx` fields set on init: `host_id`, `my_id`, `players` (peer_id → player_data), `player_data_by_local_entity`, `run_ended`, `rpc_peer_id`, `rpc_player_data`, `is_paused`, `host_frame_num`, and others. `ctx` also holds `hook`, `proxy_opt` and `cap` (capabilities). — [local ctx.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/ctx.lua)
- player_data (from `make_playerdata_for`) includes `entity`, `peer_id`, `name`, `projectile_seed_chain` and `fps`. — [local player_fns.lua L373-386](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/player_fns.lua)
- Player helpers in `player_fns`:
  - `peer_has_player(peer)`
  - `peer_get_player_data(peer)`, which spawns a remote player if missing
  - `nickname_of_peer(peer)`
  - `get_player_data_by_local_entity_id(entity)`

  — [local player_fns.lua L464-487](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/player_fns.lua)
- On the host, `OnWorldInitialized` sets the run flag `ew_flag_this_is_host`, so any Lua context can test `GameHasFlagRun("ew_flag_this_is_host")`. — [local init.lua L386-393](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua)
- Player tags:
  - `player_unit` is on the local player only. It is also briefly added to a remote player while a remote shot is replayed.
  - `ew_peer` is on all players who are not polymorphed.
  - `ew_client` is on every player except your own.

  — [ew_api_example/module.lua](https://github.com/IntQuant/noita_entangled_worlds/blob/master/ew_api_example/module.lua); [local net_handling.lua L233-235](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/net_handling.lua)
- Each client sends its own player's inputs, position, physics, slot and (optionally) team via `rpc.player_update(...)`. Receivers spawn or update the remote avatar. — [local player_sync.lua L72-114, L188-197](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/player_sync.lua)
- Inventory and perk sync:
  - Inventory is resent when a hash check (every 5 frames) detects a change, on new connections, or on request via the API.
  - Perks are sent every 120 frames.

  — [local init.lua L519-539](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua)

#### Projectile and damage sync
- Wand fire is replicated, not position-streamed:
  - The shooter detects a fire (via the `ew_wand_fired` global or `mCastDelayStartFrame`).
  - It sends `net.send_fire(...)` reliably, carrying RNG, mana, wand x/y/r, `special_seed` and `player_action_rng`.
  - Receivers set the per-peer RNG globals and replay the shot with `np.UseItem(entity, mActiveItem, …)` on the remote player's entity.

  — [local init.lua L168-182, L625-639](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua); [local net_handling.lua L176-246](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/net_handling.lua)
- `OnProjectileFired` keeps the replayed shot consistent:
  - It keeps a per-shooter `projectile_seed_chain` and calls `np.SetProjectileSpreadRNG(rng)`.
  - It tags player projectiles `ew_no_enemy_sync`.
  - It scales remote projectiles' lifetime and velocity by the fps ratio between the two players.
  - Projectiles tagged `ew_projectile_position_sync` additionally get positional sync via `ewext.sync_projectile`.

  — [local init.lua L184-347](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua)
- Which systems load per game mode:
  - `shared_health` loads `damage`, `heart_pickups`, `patch_meat_biome` and `kivi_patch`. Its damage callbacks are host-mediated (`send_damage_to_host.lua`, `host_adjust_received_damage.lua`, `send_damage_to_client.lua`).
  - `local_health` loads `local_health`, `notplayer_ai`, `spectator_helps` and `end_fight`.

  — [local init.lua L71-82](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua); [local damage cbs](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/damage/cbs/)
- Capabilities (`ctx.cap`) let one system provide a service in different ways. The `health` capability is fully provided by shared-health `damage`. `local_health` provides only `do_game_over` and `on_poly_death`. — [docs/capabilities.md](https://github.com/IntQuant/noita_entangled_worlds/blob/master/docs/capabilities.md)
- Enemy, entity and item sync lives in Rust: `ewext/src/modules/entity_sync.rs` with `diff_model.rs` and `interest.rs`, plus "DES" (`shared/src/des.rs`, `noita_proxy/src/net/des.rs`). The Lua side calls `ewext.module_on_world_update`, `module_on_new_entity` and `module_on_projectile_fired`. — [repo tree](https://github.com/IntQuant/noita_entangled_worlds/tree/master/ewext/src/modules); [local ewext_init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/ewext_init/ewext_init.lua)

#### Public API and how an add-on integrates
- Stable API usable from EW's Lua context only (`files/api/ew_api.lua`):
  - `ew_api.new_rpc_namespace = net.new_rpc_namespace_with_id`
  - `ew_api.rpc_player_data()`

  — [local ew_api.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/api/ew_api.lua)
- Stable API usable from any Lua context (`ew_crosscalls.lua`): `api.force_update_inventory()`, which wraps `CrossCall("ew_api_force_send_inventory")`. It is meant for mods that change items "in a non-vanilla way". — [local ew_crosscalls.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/api/ew_crosscalls.lua)
- `files/api/global_perks.lua` contains only an example (`--return {"PEACE_WITH_GODS"}`). — [local global_perks.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/api/global_perks.lua)
- Registering an add-on module. The official example's `init.lua` is the whole recipe:

  ```lua
  if ModIsEnabled("quant.ew") then
      ModLuaFileAppend("mods/quant.ew/files/api/extra_modules.lua", "mods/ew_api_example/module.lua")
  end
  ```

  The module itself calls `dofile_once("mods/quant.ew/files/api/ew_api.lua")` and `ew_api.new_rpc_namespace("api_example")`, then returns a table with `on_world_update`. The example's `mod.xml` uses `request_no_api_restrictions="0"`, so the add-on itself does not need to be unsafe. — [ew_api_example](https://github.com/IntQuant/noita_entangled_worlds/tree/master/ew_api_example)
- `extra_modules.lua` documents the contract: "All files that get LuaAppended here before OnModInit happens get run as modules. Every module should return a table of functions (can be empty). Functions starting with `on_` are called hooks." — [local extra_modules.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/api/extra_modules.lua)
- Load order inside EW:
  - EW's own systems load in `OnModPreInit`, and only if the proxy connection succeeded.
  - `OnModInit` runs `load_extra_modules()`, which iterates `ModLuaFileGetAppends(".../extra_modules.lua")` and calls `ctx.dofile_and_add_hooks(file)` on each.
  - `OnModPostInit` fires `on_late_init`.

  — [local init.lua L159-164, L690-707](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua)
- Hooks are stored per hook name as an array of `{fn, system_name}`. Each is invoked through `util.tpcall`, which catches errors. — [local ctx.lua L46-92](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/ctx.lua)
- Documented hooks:
  - `on_world_initialized`, `on_new_entity(ent)`
  - `on_world_update`, `on_world_update_post`, `on_world_update_client`, `on_world_update_host`
  - `on_new_player_seen(new_playerdata, player_count)`
  - `on_local_player_spawn(my_player)`, `on_client_spawned(peer_id, new_playerdata)`
  - `on_should_send_updates`
  - `on_draw_debug_window(imgui)`
  - `on_local_player_polymorphed`, `on_client_polymorphed`
  - `on_late_init`

  — [docs/hooks.md](https://github.com/IntQuant/noita_entangled_worlds/blob/master/docs/hooks.md)
- Two more hooks are dispatched but undocumented: `on_projectile_fired(...)` and `on_player_died(entity)`. — [local init.lua L197, L709-712](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua)
- There is **no hook for a player leaving or disconnecting**: the proxy's `leave` and `dc` handlers only edit the entity and `ctx.players`. — [local net_handling.lua L105-138](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/net_handling.lua)
- EW registers these crosscalls (via NoitaPatcher's `np.CrossCallAdd`):
  - `ew_per_peer_seed`, `ew_spectator`, `ew_is_wand_pickup`, `ew_pvp`
  - `ew_do_i_own`, `ew_api_force_send_inventory`, `ew_host_frame_num`
  - `ew_damage_message` (local health)

  — [local init.lua L44-54, L349-363](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua); [local util.lua L374-390](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/util.lua); [local local_health.lua L24-32](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/local_health/local_health.lua)
- EW ships `files/lib/EZWand.lua`, `bitser.lua` and `nxml.lua`. — [local files/lib](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/lib/)

#### Docs, releases, repo status
- Repo `docs/` contains `capabilities.md`, `hooks.md`, `distributed_world_sync.drawio`, `perks_that_dont_work_properly.md` and `testing_wands.md`. The repo root has `ew_api_example/`, `ewext/`, `noita_proxy/`, `shared/` and `quant.ew/`. — [GitHub contents API](https://api.github.com/repos/IntQuant/noita_entangled_worlds/contents/docs)
- The README's list of what is synced: players (positions, health, perks, inventories), wand usage, item usage, items in the world, enemies and their attacks, pixels of the grid world, fungal shifts, and polymorphing.
- The README's thanks section credits "@EvaisaDev for allowing to use code from Noita Arena mod" and "@dextercd for NoitaPatcher".
- Mod compatibility is tracked in a community-editable Google Sheet linked from the README.

  — [EW README](https://github.com/IntQuant/noita_entangled_worlds/blob/master/README.md)
- Release history:

  | Version | Date | Notes |
  |---|---|---|
  | **v1.6.8** (latest) | 2026-10-20 | "Supposedly fixes crash-on-start introduced in v1.6.7"; "Turn the Rust game decode on by default" (#527); "Drop explosion budget" (#529) |
  | v1.6.7 (pre-release) | 2026-10-20 | |
  | v1.6.6 | 2026-09-13 | |
  | v1.6.5 | 2026-09-11 | 8-part world/entity sync rewrite by rdeaton: "[08/08] Rust world decode", "[04/08] Entity Cache and syncing changes", "Add queueing to the steam reliable network channel and kick clients who are not catching up" |
  | v1.6.4 | 2026-09-09 | `revive_on_drop`; domain names in direct connect |
  | v1.6.3 | 2026-06-10 | "1.7 changes were stashed away for now" |
  | **v1.6.2** (installed) | 2025-07-06 | "remove the ton of debug prints" |

  — [EW releases](https://github.com/IntQuant/noita_entangled_worlds/releases)
- Repo metadata on 2026-12-01: 1,376 stars, 77 open issues, last push 2026-10-20, not archived. — [GitHub repo API](https://api.github.com/repos/IntQuant/noita_entangled_worlds)
- The proxy auto-installs the mod and has a self-update button. — [last_release_notes.md](https://github.com/IntQuant/noita_entangled_worlds/blob/master/last_release_notes.md)
- I compared master with the installed 1.6.2: `quant.ew/files/api/{ew_api,ew_crosscalls,extra_modules}.lua` and `files/system/pvp/pvp.lua` have identical content (`pvp.lua` diff is empty). — [master api dir](https://github.com/IntQuant/noita_entangled_worlds/tree/master/quant.ew/files/api); [master pvp.lua](https://github.com/IntQuant/noita_entangled_worlds/blob/master/quant.ew/files/system/pvp/pvp.lua)

### Inferences
- **Add-on packaging.** Make the add-on a separate mod that is not unsafe. Its `init.lua` should do the `extra_modules.lua` append at file scope, guarded by `ModIsEnabled("quant.ew")`. EW only requires the append to exist before its `OnModInit` runs. In Noita, every mod's `init.lua` normally executes before the `OnModInit` callbacks, so mod-list order relative to `quant.ew` shouldn't matter (not verified here).
- **Reliance on internals.** Only two functions are promised stable, so a ROUNDS add-on will inevitably use internals: `ctx.players`, `ctx.my_id`, `ctx.host_id`, `ctx.is_host`, `ctx.my_player`, `ctx.proxy_opt`, `player_fns` and hook names. These were unchanged from 1.6.2 to 1.6.8 for the files checked, but EW explicitly does not guarantee them.
- **Version lock.** RPC keys come from the order functions are defined, so every peer must run exactly the same add-on version; a mismatch would misroute RPCs silently. Add a version-handshake RPC.
- **Targeted sends.** Lua cannot send to a single peer, so broadcast with a target-peer argument and filter on receipt. `pvp.lua` already does this (`rpc.give_gold(peer, gold)`, `rpc.recv_player_num(num, peer)`).
- **No pre-spawn lobby.** Mod messages are dropped until the local player has spawned, so any in-game "lobby/ready" phase must run in-world after `on_local_player_spawn`. The proxy's lobby screen serves as the pre-game lobby.
- **Own-player authority.** Each client owns its avatar's position, so a "teleport all players" step must be a host RPC that each client executes on its own `ctx.my_player.entity`. This is what `pvp.lua`'s `tp()` does.

### Gaps
- The Rust entity-sync and DES authority rules (`ewext/src/modules/entity_sync*.rs`, `des.rs`) were not read in depth, so ownership-transfer rules for physics props and items are unverified.
- Whether every mod's `init.lua` runs before all `OnModInit` callbacks was not confirmed against official Noita docs in this session.
- The exact license expression (for example `MIT OR Apache-2.0` in `Cargo.toml`) was not checked; see section 6.
- No EW wiki and no Discord-only API notes were accessible. The only API docs found are `docs/` and `ew_api_example/`.
- The intended use of `global_perks.lua` (presumably an append point for declaring global perks) is not documented.

## 2. EW's built-in PvP mode: what it does, limitations, hooks for custom modes

### Takeaway
EW's PvP is a "round based pvp mode" sub-mode of local health that the host picks in the proxy. It reuses the vanilla world rather than arenas:
- Each round teleports everyone into random chunks of the next vanilla biome. The cycle is 22 floors, or 30 with Apotheosis.
- The last survivor declares the win themselves.
- Players go back to a private Holy Mountain (in their own parallel world) with perks and a shop between rounds.
- Kills transfer gold, the round winner gets a chest, and timers are host-driven.

It is monolithic and hard-wired to vanilla coordinates. It has no card or upgrade system, no custom arenas, and no hooks for alternative modes.

### Cited Findings
- The proxy enum `GameMode::LocalHealth(LocalHealthMode::PvP)` displays as "PvP" (red), and its UI label is "round based pvp mode". — [noita_proxy/src/game_settings.rs](https://github.com/IntQuant/noita_entangled_worlds/blob/master/noita_proxy/src/game_settings.rs)
- PvP settings and defaults:

  | Option | UI label | Default |
  |---|---|---|
  | `pvp_kill_steal` | "% money stolen on kill" (0–100) | 50 |
  | `dont_steal` | "just gain money instead of stealing" | true |
  | `chest_on_win` | "spawns chest on win" | true |
  | `timed` | "timed rounds/hm" | true |
  | `wait_for_time` | "wait on time to finish round" | false |
  | `time_in_hm` | "time in hm" (30–1200) | 300 |
  | `time_out_hm` | "time in round" (30–1200) | 600 |
  | `wait_on_players` | (shown only when untimed) | true |

  — [game_settings.rs L39-118, L314-380](https://github.com/IntQuant/noita_entangled_worlds/blob/master/noita_proxy/src/game_settings.rs)
- For PvP the proxy writes `pvp=true` plus the PvP options. `friendly_fire` is a separate global option (default false, labelled "Enable-friendly-fire") that the proxy writes for every mode; PvP mode does not set it. — [noita_proxy/src/net.rs ~L1016-1100](https://github.com/IntQuant/noita_entangled_worlds/blob/master/noita_proxy/src/net.rs); [game_settings.rs L94, L501-503](https://github.com/IntQuant/noita_entangled_worlds/blob/master/noita_proxy/src/game_settings.rs)
- Friendly fire and teams:
  - Only when `friendly_fire` is on does each client send its team every 10 frames. The team comes from mod setting `quant.ew.team`, described as "0 no team, -1 friendly".
  - The receiver puts the remote player in herd `player_pvp` if the teams differ or either team is 0; otherwise in `player`.
  - The `player_pvp` genome is defined with relation -1000.

  — [local player_sync.lua L86-96, L188-197](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/player_sync.lua); [local settings.lua L357-363](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/settings.lua); [local extra_genomes.lua L45-48](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/extra_genomes/extra_genomes.lua)
- `pvp` is the last system loaded, and only if `ctx.proxy_opt.pvp` is set. It always runs on top of `local_health`. — [local init.lua L77-82, L154-156](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua)
- Player slots:
  - A joining client asks the host (`rpc.get_player_num`). The host answers `recv_player_num(count, peer)` and increments `player_count`.
  - Each slot maps to an alternating ± parallel-world index `my_pw`, and `hm_x = my_pw * BiomeMapGetSize() * 512`. So each player's Holy Mountain is a copy in a different parallel world.

  — [local pvp.lua L211-236](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua)
- Round start (`pvp.teleport_into_biome`):
  1. Broadcasts `rpc.add_floor`.
  2. Picks a random 512-px chunk from `chunks_by_floor[floor]`, seeded by the player's peer id.
  3. Calls `tp(x,y)`: set transform and camera, re-set after 4 frames, then float.
  4. Applies `safe_effect.xml` (`PROTECTION_ALL`, 300 frames).
  5. Adds `tp.xml` (`UNSTABLE_TELEPORTATION`) and carves `tp.png` pixel scenes so players aren't stuck in terrain.

  — [local pvp.lua L313-322, L503-549](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua); [local safe_effect.xml / tp.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/)
- Arenas are hard-coded vanilla chunk ranges: 22 floors from "(Collapsed) Mines" to "The Tower". When `ModIsEnabled("Apotheosis")` there is a separate 30-floor list. Floors cycle modulo the list length. Some biomes ("Wizards Den", "Ant Nest", …) grant a temporary `REMOVE_FOG_OF_WAR`. — [local pvp.lua L4-127, L462-495](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua)
- Death handling:
  - In PvP, `local_health`'s `player_died()` spawns a ragdoll (`rpc.spawn_ragdoll`), runs `remove_stuff`, and calls `pvp.move_next_hm(true)`. The player entity is not killed; it is moved to its Holy Mountain.
  - Kill credit comes from the `ew_damage_message` crosscall, which sets `pvp.last_damage` to the attacking peer.

  — [local local_health.lua L24-32, L336-356](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/local_health/local_health.lua)
- In `move_next_hm(died)`:
  - `rpc.died(floor)` is broadcast.
  - `rpc.give_gold(last_damage, gold*pvp_kill_steal/100)` pays the killer. The victim keeps their gold when `dont_steal` is set.
  - The Holy Mountain y-positions are {1336, 2872, 4920, 6456, 8504, 10552}.
  - Past floor 6 the last Holy Mountain is reused, and EW spawns its contents by hand: a full-HP heart, spell refresh, `perk_spawn_many`, and a shop that is wands or items with 50% odds each.

  — [local pvp.lua L150-157, L346-415, L419-501](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua)
- Winning:
  - Every 60 frames each client checks `#player_died[floor] == player_count-1` and that it isn't among the dead. If so it goes to the next Holy Mountain, increments `ew_wins`, and broadcasts `rpc.win(my_wins)`.
  - Everyone then prints "<name> wins, score: N" and the next biome, and a leaderboard of player icons (up to 16) is drawn in the Holy Mountain.
  - The winner gets `chest_random.xml` (made `ewext.notrack`) if `chest_on_win` is set.
  - This check is skipped when `wait_for_time` is set.

  — [local pvp.lua L171-260, L666-685](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua)
- Timer:
  - The host's `on_world_update_host` counts down `60*time_in` or `60*time_out` frames and broadcasts `rpc.update_timer` every 20 frames. At zero it sends `rpc.timer_ended(is_hm)`, which moves players into the biome or into the Holy Mountain.
  - The timer resets once everyone is in a Holy Mountain, or once nobody is left in a floor.
  - Clients draw the timer with `GuiText`.

  — [local pvp.lua L551-613, L643-645](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua)
- Leaving the Holy Mountain area starts the next round for that player. If `wait_on_players` or `timed` is on and the previous floor still has live players, they are put back in the Holy Mountain instead. — [local pvp.lua L646-665](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua)
- Cleanup:
  - While players are out of their Holy Mountain, EW kills the vanilla Holy Mountain perks, priced wands and spells, and `workshop` entities.
  - It kills any `data/entities/buildings/*` entity with a TeleportComponent, which blocks portals.
  - The Steve guardian (Stevari) spawn is suppressed in PvP.
  - EW's `workshop_exit.lua` override checks `CrossCall("ew_pvp")`.

  — [local pvp.lua L686-741](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua); [local net_handling.lua L50-53](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/net_handling.lua); [local data/scripts/buildings/workshop_exit.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/data/scripts/buildings/workshop_exit.lua)
- Spectating: in PvP, `cant_spectate` refuses peers who are currently in the fight floor (`pvp.players_by_floor[pvp.floor][peer_id]`). Player arrows use the same test. — [local spectate.lua L25-53](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/spectate/spectate.lua); [local player_arrows.lua L24-61](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/player_arrows/player_arrows.lua)
- **Likely bug:** `pvp.lua` keeps Holy Mountain state in a *local* `hm_y` and never assigns `pvp.hm_y`. `spectate.lua` (L48) and `player_arrows.lua` (L59) read `pvp.hm_y`, which is therefore always nil. — [local pvp.lua L144](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua); [local spectate.lua L48](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/spectate/spectate.lua)
- A separate post-ending "Fight for the spoils" exists in local-health modes:
  - After the Sampo ending, players are teleported to fixed spots around (6400, 15128) and healed.
  - Remote players are set to herd `player_pvp`.
  - The last survivor triggers `rpc.try_kill`, then `GameTriggerGameOver`.

  — [local end_fight.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/end_fight/end_fight.lua)
- Release notes for v1.6.3 through v1.6.8 mention no PvP changes, and master `pvp.lua` equals 1.6.2. — [EW releases](https://github.com/IntQuant/noita_entangled_worlds/releases)

### Inferences
- **Friendly fire probably required.** The only runtime switch to the hostile `player_pvp` herd outside the ending fight is gated on `friendly_fire`. So the host very likely has to tick "Enable friendly fire" as well as choosing PvP for players to damage each other. Verify in-game.
- **Leavers can stall rounds.** `player_count` only ever increases and leavers are never subtracted, so untimed rounds can hang. The default `timed=true` masks this.
- **Trust-based wins.** If the last two players die in the same window, nobody wins. Wins are self-declared by the surviving client, so a modified client could cheat.
- **ROUNDS fit is poor.** Gameplay is closer to "biome-hopping deathmatch plus Holy Mountain shopping" than ROUNDS-style small arenas with loser card picks.
- **No custom-mode hooks.** `pvp`'s hooks are registered by function value at load time, so overwriting `pvp.on_world_update` later has no effect. An add-on would have to:
  - remove entries with `system_name == "pvp"` from `ctx.hook.on_world_update`, `on_world_update_host` and `on_new_entity` (in `on_late_init`, before the first world update);
  - monkey-patch functions that are looked up by name at call time. `pvp.move_next_hm` is called that way from `local_health`, so it can be patched.

  The module table is reachable with `dofile_once("mods/quant.ew/files/system/pvp/pvp.lua")` from the same Lua state. This is fragile and unsupported. A cleaner long-term route is an upstream PR making the PvP round controller pluggable, for example via `ctx.cap`.

### Gaps
- Not tested in-game (launching was forbidden). Whether friendly fire is required in PvP, and how stable PvP is with more than 2 players, are unverified.
- No official EW documentation, wiki page or changelog entry describing the PvP mode was found beyond the code and proxy UI strings.

## 3. Custom worlds, mod-spawned entities and known incompatibilities under EW

### Takeaway
EW doesn't care which biome map you use. It works with Apotheosis and similar mods as long as every peer generates the same world: same seed, mods and game mode. On top of that it syncs pixels in 128-px chunks and syncs entities in Rust.

EW never calls `BiomeMapLoad*`, and I found no evidence it supports swapping maps mid-run the way Noita Arena does with `BiomeMapLoad_KeepPlayer`. Entities spawned by other mods follow EW's default sync rules, which can be overridden with tags (`ew_synced`, `ew_no_enemy_sync`, `ew_unique`, …) or kept local with `ewext.notrack` / `util.make_ephemerial`.

### Cited Findings
- The proxy's `seed` message sets `SetWorldSeed`. — [local net_handling.lua L9-18](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/net_handling.lua)
- Every ~300 frames, peers compare game-mode *name* (`np.GetGameModeName`), world seed and `world_num`. A mismatch only prints a warning, except a `world_num` mismatch, which prints "world sync stops from this". `save_slots_enabler` is treated as "new run". — [local player_sync.lua L116-152, L197-200](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/player_sync.lua)
- How world sync is built:
  - `world_sync.lua` reads the grid world through NoitaPatcher's `world_ffi` using `CHUNK_SIZE = 128`.
  - `ewext_init` hands the grid_world, chunk_map and material-list pointers to Rust (`ewext.init_particle_world_state`).
  - The proxy keeps a world model in `noita_proxy/src/net/world/world_model/*`.

  — [local world_sync.lua L1-16](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/world_sync/world_sync.lua); [local ewext_init.lua L26-40](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/ewext_init/ewext_init.lua); [repo tree noita_proxy/src/net/world](https://github.com/IntQuant/noita_entangled_worlds/tree/master/noita_proxy/src/net/world)
- v1.6.5 moved world decode to Rust ("[08/08] Rust world decode"), and v1.6.8 made it the default (#527). — [EW releases](https://github.com/IntQuant/noita_entangled_worlds/releases)
- EW replaces the global `LoadPixelScene` with a wrapper (`wang_hooks/synced_pixel_scenes.lua`), and the string `ew_sync_pixel_scene` appears in the mod. — [local synced_pixel_scenes.lua L1-25](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/wang_hooks/synced_pixel_scenes.lua)
- A grep of `quant.ew/files` finds no `BiomeMapLoad` calls. `BiomeMapGetSize()` is used only for parallel-world arithmetic, in `pvp.lua` and `notplayer_ai.lua`. — [local notplayer_ai.lua L1128-1129](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/notplayer_ai/notplayer_ai.lua)
- By contrast, Noita Arena changes maps at runtime with `BiomeMapLoad_KeepPlayer(arena.biome_map, arena.pixel_scenes)` and with lobby maps (`map_lobby.lua`, `map_lobby_spectator.lua`). — [noita-arena gameplay.lua L2384-2404, L2656-2658](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/gameplay.lua)
- Sync tags documented by EW developers in the example module:

  | Tag | Meaning |
  |---|---|
  | `ew_synced` | "syncs an entity that isn't synced otherwise, needed before next preupdate loop after entity is spawned" |
  | `ew_synced_var` | syncs a VariableStorageComponent by name, on a synced entity |
  | `ew_no_enemy_sync` | don't sync an entity that would be synced otherwise |
  | `ew_des` / `ew_des_lua` | entity is synced by DES / Lua components related to DES |
  | `ew_projectile_position_sync` | sync a projectile through DES |
  | `ew_unique` | "kills an entity if another one was spawned within the same chunk on any peer, by filename" |
  | `ew_sync_child` | sync in DES whether or not it is a child |
  | `ew_immortal` | fixes damage numbers on entities you don't own |
  | `ew_notplayer` | dead-player entity |
  | `ew_ghost_rnd` | perk-ghost RNG sync |

  Var components: `ew_peer_id` (peer id string); `ew_gid_lid` (gid constant across reloads, lid constant across clients, `value_bool` true iff you have authority); `ew_frame_num`; `ew_rng`; `ew_transmutation`. — [ew_api_example/module.lua](https://github.com/IntQuant/noita_entangled_worlds/blob/master/ew_api_example/module.lua)
- New entities are found every frame (by walking `EntitiesGetMaxID()`) and passed to Lua hooks and `ewext.module_on_new_entity`. — [local init.lua L541-571](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua); [local ewext_init.lua L108-110](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/ewext_init/ewext_init.lua)
- Keeping spawns local:
  - PvP marks the win chest with `ewext.notrack(ent)` and Holy Mountain perks with `util.make_ephemerial(ent)`.
  - Remote player avatars are also ephemeral.

  — [local pvp.lua L250-256, L430-433](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua); [local player_fns.lua L489-500](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/player_fns.lua)
- Known incompatibilities:
  - The README links a community-maintained spreadsheet of tested mods. — [EW README](https://github.com/IntQuant/noita_entangled_worlds/blob/master/README.md)
  - The repo has `docs/perks_that_dont_work_properly.md`. — [docs listing](https://github.com/IntQuant/noita_entangled_worlds/tree/master/docs)
  - Issue #302 "Automatically Disable Noita Arena Mod on launch" (closed 2025-01-04; title only, not read). — [issue #302](https://github.com/IntQuant/noita_entangled_worlds/issues/302)
  - Issue #314 "Issue with mods that modify properties of items, out of sync" (closed 2025-01-22). The inventory-resend API addresses this case. — [issue #314](https://github.com/IntQuant/noita_entangled_worlds/issues/314)
- PvP has a special Apotheosis floor table, so content mods that change the map need explicit support in PvP. — [local pvp.lua L54-119](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua)
- If EW detects a second World State entity, it warns "Do a 'mods > restart with enabled mods' to avoid a crash". — [local ewext_init.lua L42-47](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/ewext_init/ewext_init.lua)

### Inferences
- **Arenas without map swaps.** A ROUNDS add-on on EW should build arenas as pixel scenes loaded at fixed, out-of-the-way coordinates, the same on all peers (for example in a parallel-world offset or high above the map), rather than swapping biome maps. EW's world sync then reconciles destruction.
- **Avoid `BiomeMapLoad_KeepPlayer` mid-run.** The proxy keeps a persistent per-run world model and save state (`world_num`), so swapping maps would likely stream stale chunks back or desync terrain. This risk is unverified.
- **Custom game mode is possible.** A custom `is_game_mode="1"` mode or biome map chosen at new-game time should work with EW if every peer selects it. EW only warns on a mismatch, but terrain would diverge.
- **Tagging arena entities.** Use `ewext.notrack` or `ew_no_enemy_sync` for purely cosmetic or local arena entities, `ew_synced` for shared physics props, and `ew_unique` for one-per-arena pickups.

### Gaps
- I found no EW issue, doc or release note about custom biome maps or `BiomeMapLoad_KeepPlayer`, so the behaviour is unverified.
- The default rules for which untagged entities the Rust entity sync picks up (enemies vs. items vs. physics) live in `entity_sync.rs`, which was not read.

## 4. Evaisa's Noita Arena and the Noita Online (evaisa.mp) framework

### Takeaway
Noita Arena is a mature, ROUNDS-style PvP mode. It has a Holy-Mountain lobby with shops, ready-up, map vote, arenas with spawn points, an optional loser-picks-card upgrade system, a shrinking death zone, win conditions, teams and spectators.

It is built as a game-mode plugin on Evaisa's **Noita Online** (`evaisa.mp`), a Steam lobby and networking framework (luasteam, pollnet, NoitaPatcher DLLs).

- **Status:** on the Workshop (14,250 subscribers, updated Oct 7, 2026) and maintained in bursts.
- **License:** neither repo has a license file.
- **Extensibility:** arenas and cards are plain Lua data tables that another mod could append to, but there is no documented API.
- **Trust model:** deaths are reported by the dying client, and scores are written by the Steam lobby owner.

### Cited Findings
- Repo `EvaisaDev/noita-arena`: "Noita PvP arena mod using my Noita Online framework"; 31 stars; last push 2026-10-07; GitHub license: none. — [noita-arena](https://github.com/EvaisaDev/noita-arena)
- README feature list:
  - "Rounds style online PvP"
  - Configurable lobbies, a death zone ("Can be made to move over time")
  - "A card system which can be enabled where players get to pick a card whenever the round ends"
  - Different shop types, lobby presets, configurable blacklists
  - In-game scoreboard, ready indicator
  - "Custom map support"
  - Skin editor, cosmetics

  — [noita-arena README](https://github.com/EvaisaDev/noita-arena/blob/main/README.md)
- Steam Workshop item 3035468502 "Noita Arena", fetched 2026-12-01:
  - 49,149 unique visitors, 14,250 current subscribers, 1,083 favourites
  - Posted Sep 14, 2023; updated "Oct 7 @ 7:03am" (Steam omits the current year; this matches the 2026-10-07 GitHub commits)
  - 17.564 MB
  - No "required items" block in the page HTML

  — [Workshop page](https://steamcommunity.com/sharedfiles/filedetails/?id=3035468502)
- Changelog highlights, from a search-engine summary (direct fetch returned HTTP 429): v1.3.0 added an "Ordered Random" map mode; terrain sync to spectators in the Holy Mountain; fuller wand serialization so mods that store data on spell cards work; June 2024 added a Hills map and a popup warning about outdated Noita Online. — [Workshop changelog](https://steamcommunity.com/sharedfiles/filedetails/changelog/3035468502)
- The repo's `mod.xml` (dev build) has `name="Noita Arena [Dev Build]"`, `is_game_mode="1"`, `request_no_api_restrictions="0"`. — [noita-arena mod.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/mod.xml)
- Arena plugs into Noita Online with `ModLuaFileAppend("mods/evaisa.mp/data/gamemodes.lua", "mods/evaisa.arena/files/scripts/gamemode/main.lua")` when `evaisa.mp` is enabled. Otherwise it shows an "mp missing" popup. — [noita-arena init.lua L168-170, L214-222](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/init.lua)
- The `evaisa.mp` README (titled "noita-online") describes itself as "A multiplayer gamemode framework for Noita using SteamAPI… implement[s] several of Steam's networking / matchmaking APIs and provides a user interface for lobbies, chat, etc… makes it easy for mod developers to create online multiplayer gamemodes for Noita, which can even be uploaded to [the Workshop] since they do not need to be unsafe". It lists Noita Arena and Bomberminä as users and credits Dextercd. — [evaisa.mp README](https://github.com/EvaisaDev/evaisa.mp/blob/main/README.md)
- `evaisa.mp` itself is unsafe and GitHub-distributed:
  - `mod.xml`: name "Noita Online", `request_no_api_restrictions="1"`, `download_link="https://github.com/EvaisaDev/noita-online/releases"`.
  - `version.lua`: `MP_VERSION = 390`.

  — [evaisa.mp mod.xml](https://github.com/EvaisaDev/evaisa.mp/blob/main/mod.xml); [version.lua](https://github.com/EvaisaDev/evaisa.mp/blob/main/version.lua)
- `evaisa.mp` contents:
  - `bin/`: NoitaPatcher, `luasteam.dll`, `pollnet.dll`, `luajit_minhook.dll`, `lfs.dll`, `libzstd.dll`, `spng.dll`
  - `lib/`: `steamutils.lua`, `voicechat.lua`, `bitser`, `zstd`
  - `files/scripts/`: `lobby_handler.lua`, `lobby_ui.lua`, `hub_handler.lua`, `chat_ui.lua`, `voice_hud.lua`

  — [evaisa.mp tree](https://github.com/EvaisaDev/evaisa.mp)
- The game-mode plugin interface, from the template in `data/gamemodes.lua`:
  - Data fields: `id`, `name`, `version`, `settings`, `default_data`.
  - Lifecycle callbacks: `refresh(lobby)`, `enter(lobby)`, `start(lobby)`, `spectate(lobby)`, `update(lobby)`, `late_update(lobby)`, `leave(lobby)`.
  - Network and event callbacks: `disconnected(lobby, user)`, `received(lobby, event, message, user)`, `on_projectile_fired(...)`, `on_projectile_fired_post(...)`.

  — [evaisa.mp data/gamemodes.lua](https://github.com/EvaisaDev/evaisa.mp/blob/main/data/gamemodes.lua)
- Maintenance:
  - Noita Online releases: 1.21.1 (build 390) on 2026-10-07, 1.21.0 (build 389) on 2026-04-03, 1.20.1 on 2026-03-22, 1.20.0 on 2026-03-21. — [evaisa.mp releases](https://github.com/EvaisaDev/evaisa.mp/releases)
  - Arena commits on 2026-05-22/23 ("solve creepy liquid problem", "fixes") and 2026-10-07 ("Update main.lua", "Update world_sync.lua"). — [noita-arena commits](https://github.com/EvaisaDev/noita-arena/commits/main)
- How an arena is defined:
  - `content/data.lua` defines `arena_list` entries with `id`, `name`, `description`, `credits`, `thumbnail`, `frame`, `biome_map` (a Lua map script), `pixel_scenes` (xml), and `custom_biomes` (`{biome_filename, height_index, color}`).
  - `init.lua` also collects optional `custom_materials` into a generated materials file.
  - Spawn points are a pixel-scene colour (`RegisterSpawnFunction(0xffff54e3, "spawn_point")`) that loads `spawn_point.xml`.
  - About 14 arena folders exist: original, remnant, skylands, stadium, coalpit, foundry, hills, kasuron, lava_bowl, mimic_temple, spoop, bureon, biomes, and others.

  — [data.lua L66-80](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/data.lua); [init.lua L60-105](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/init.lua); [arenas/original/arena.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/original/arena.lua)
- Both content tables are loaded with plain `dofile`:
  - `content/data.lua` (from `ensure_arena_data_loaded`)
  - `files/scripts/gamemode/misc/upgrades.lua` (the card/upgrade definitions, from `upgrade_system.lua` and `main.lua`)

  — [init.lua L6-10](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/init.lua); [upgrade_system.lua L2](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/misc/upgrade_system.lua)
- Lobby setting ids:
  - Mode and winning: `arena_gamemode` (default "ffa"; "continuous" also exists), `win_condition` (unlimited / first_to / best_of / winstreak), `win_condition_value` (default 5), `win_condition_end_match` (default true), `teams_mode`, `min_players`, `disconnect_gives_win`.
  - Cards and economy: `upgrades_system`, `upgrades_catchup`, `card_blacklist`, `shop_type`, `shop_*` scaling, `gold_scaling_type`, `perk_sync`, `perk_catchup`.
  - Maps and arena hazards: `map_picker`, `map_pool`, `map_vote_timer`, `zone_shrink`, `zone_steps`, `zone_time`.
  - Combat and loadout: `hm_timer_*`, `health_scaling_*`, `damage_cap`, `smash_mode`, `starting_loadout`, `wand_removal`.
  - Blacklists: item, perk, spell, material.

  Settings are stored as Steam lobby data keys `setting_*`. — [main.lua L1104-1132, L2506-2523](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/main.lua)
- Gameplay state functions in `ArenaGameplay`: `LoadLobby`, `ReadyCheck`, `SetReady`, `ReadyCounter`, `ForceReady`, `StartMapVote`, `LoadArena`, `GetSpawnPoints`, `FightCountdown`, `DamageZoneHandler`, `KillCheck`, `WinnerCheck`, `WinnerCheckTeams`, `CheckWinCondition`, `AddRound`, `GetRoundGold`, `ClearWorld`, `SpawnClientPlayer`, `GetAlivePlayers`. — [gameplay.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/gameplay.lua)
- About 90 network message types, including `ready`, `start_countdown`, `enter_arena`, `arena_loaded`, `death`, `round_end`, `card_list`, `request_card_list`, `fire_wand`, `character_position`, `health_update`, `sync_world`, `zone_update`, `set_map`, `start_map_vote`. — [networking.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/networking.lua)
- Authority:
  - The dying client's `KillCheck` sees the `player_died` flag and sends `networking.send.death(lobby, killer)`, i.e. `steamutils.send("death", {killer, damage_details}, steamutils.messageTypes.OtherPlayers, lobby, …)`.
  - The Steam lobby owner (`steam_utils.IsOwner()`) increments `<user>_kills` in lobby data.

  — [gameplay.lua L1749-1841](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/gameplay.lua); [networking.lua L3617-3621](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/networking.lua)
- The Noita wiki's mods page (via search summary) says Arena pits players against each other and "only synchronizes player movements and spells cast". — [noita.wiki.gg Mods](https://noita.wiki.gg/wiki/Mods)
- Per a search summary of the Workshop comments, someone asked whether Arena could run on Entangled Worlds instead of Noita Online; no answer was visible. — [Workshop comments](https://steamcommunity.com/sharedfiles/filedetails/comments/3035468502)
- Bomberminä (`EvaisaDev/noita-bombergame`) is a second Noita Online game mode, "Online PvP arena gamemode… using my Noita Online framework", last pushed 2024-06-20. — [noita-bombergame](https://github.com/EvaisaDev/noita-bombergame)

### Inferences
- **Arena already has the ROUNDS loop.** It covers lobby, ready, map vote, fight, death zone, round end, cards for losers, shop and first-to-N.
- **Content add-on is possible but undocumented.** New arenas could go in via `ModLuaFileAppend("mods/evaisa.arena/content/data.lua", …)` doing `table.insert(arena_list, …)`, and new cards via an append to `upgrades.lua`. Both are undocumented and could break on Arena updates.
- **A new Noita Online game mode means writing your own sync.** Appending to `mods/evaisa.mp/data/gamemodes.lua` (as Arena and Bomberminä do) gives lobby, chat and Steam messaging. Player, projectile and world sync would still have to be written, or copied with permission. Arena's `gameplay.lua` plus `networking.lua` total about 430 KB.
- **Cheating is possible.** Deaths are self-reported and the lobby owner writes scores; no anti-cheat logic was seen.
- **Install friction.** Steam-only (luasteam and Steam lobbies). Players need Noita Online from GitHub releases (unsafe) plus Arena from the Workshop.

### Gaps
- The Workshop description was essentially empty in the fetched HTML, and the Steam changelog and comment pages returned HTTP 429. Whether Noita Online is on the Workshop, and Arena's documented install steps, were not confirmed.
- No primary source documenting Arena desync or cheating problems was accessible (Discord-only).
- Arena's projectile replication method (deterministic replay vs. positional) was not examined in detail.

## 5. Noita Together and NoitaMP (brief)

### Takeaway
- **Noita Together** is "play alone together": separate worlds per player, ghost players and limited interaction, through an Electron app, Twitch auth, a lobby server and a Lua mod over websockets. It is archived and its servers are shut down. A community rewrite (Noita Together 2) is active but keeps the separate-worlds model, so neither does real-time PvP.
- **NoitaMP** is archived, GPL-3.0, and never reached a working state.

### Cited Findings
- The `Noita-Together/noita-together` README:
  - "Noita Together hasn't had an active maintainer for a long time, so we've decided to shut off the servers and retire the project."
  - The concept: "everyone is in different dimensions yet you can still see other players and somewhat interact with each other you can not directly affect other player's worlds".
  - Architecture: an Electron app ("for the twitch authentication and making/joining rooms") plus a Lua mod that talks to the app using pollws (websockets).
  - Components: the mod, `nt-app`, `nt-web-app` (auth), `lobby-server`, and `nt-message` (protobuf).

  — [Noita-Together README](https://github.com/Noita-Together/noita-together)
- GitHub metadata: `Noita-Together/noita-together` is archived and MIT. The original `soler91/noita-together` is archived (240 stars, last push 2023-04-02). — [GitHub search API](https://api.github.com/search/repositories?q=noita+together)
- Noita Together 2 (`flyingkiwisnet/noita-together2`):
  - "A community rewrite… separate Noita worlds with shared Core gameplay or Race goals."
  - Windows beta; "the current native mod does not support Workshop installation".
  - MIT notice preserved; last push 2026-11-05.

  — [noita-together2](https://github.com/flyingkiwisnet/noita-together2)
- NoitaMP (`Ismoh/NoitaMP`): archived, GPL-3.0, description "WIP! Not working, atm! … First synchronous multiplayer mod for Noita!", last push 2024-05-11. The README says "Currently work in progress and not working unless there is a GitHub release available!" — [NoitaMP](https://github.com/Ismoh/NoitaMP)

### Inferences
- Neither project is a viable base for real-time PvP. NoitaMP's GPL-3.0 would also make derivatives copyleft.

### Gaps
- NoitaMP's release history and NT2's detailed feature set were not checked.

## 6. Licensing: what is allowed for an add-on vs. a fork

### Takeaway
- **EW** is permissively licensed: both MIT and Apache-2.0 license files are present. Add-ons, and even copying EW code (such as `pvp.lua` patterns) with attribution, are fine.
- **Noita Arena, Noita Online (evaisa.mp) and NoitaPatcher** have no license file in their repositories, so default copyright applies.
  - Depending on them as separately installed mods (appending to their files at runtime) does not redistribute their code.
  - Forking them or redistributing their code or DLLs needs explicit permission. EW itself credits Evaisa for "allowing" use of Arena code.
- **Noita Together** is MIT; **NoitaMP** is GPL-3.0.

### Cited Findings
- The EW repo root contains `LICENSE-APACHE` and `LICENSE-MIT`; GitHub's API reports `Apache-2.0`. — [GitHub contents API](https://api.github.com/repos/IntQuant/noita_entangled_worlds/contents/); [repo API](https://api.github.com/repos/IntQuant/noita_entangled_worlds)
- The EW README thanks "@EvaisaDev for allowing to use code from Noita Arena mod". — [EW README](https://github.com/IntQuant/noita_entangled_worlds/blob/master/README.md)
- `noita-arena` and `evaisa.mp` both have GitHub license = none, and the full repo trees (fetched 2026-12-01) have no root LICENSE file. Only vendored third-party pieces carry licenses: `evaisa.arena/files/scripts/parallax/LICENSE` and `evaisa.mp/lib/bitser-test/LICENSE.txt`. — [noita-arena](https://github.com/EvaisaDev/noita-arena); [evaisa.mp](https://github.com/EvaisaDev/evaisa.mp)
- NoitaPatcher (`dextercd/NoitaPatcher`) has GitHub license = none and no LICENSE file in its tree. Its README points to releases and a docs site. — [NoitaPatcher](https://github.com/dextercd/NoitaPatcher)
- EW and `evaisa.mp` both redistribute `noitapatcher.dll`. — [local NoitaPatcher dir](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/NoitaPatcher/); [evaisa.mp tree](https://github.com/EvaisaDev/evaisa.mp)
- Noita Together is MIT. NT2 preserves the MIT notice and notes that Noita game-derived material "remains subject to its applicable non-commercial modding terms". — [noita-together2 README](https://github.com/flyingkiwisnet/noita-together2)
- NoitaMP is GPL-3.0. — [NoitaMP](https://github.com/Ismoh/NoitaMP)

### Inferences
- **EW add-on:** no licensing obstacle. Copying EW code into the add-on is allowed with the MIT/Apache notice.
- **Arena or Noita Online:** an append-only add-on or new game mode is the legally safe route. A fork needs Evaisa's permission.
- **Standalone mod:** shipping NoitaPatcher yourself has unclear terms. Ask dextercd, or rely on EW or Noita Online already shipping it.

### Gaps
- NoitaPatcher's release zip or docs site may state a license; not checked.
- Nolla Games' official modding terms were not reviewed.
- The exact EW license expression in `Cargo.toml` was not checked.

## 7. Recommendation: integration strategies compared, and concrete EW integration points for the ROUNDS loop

### Takeaway
**Primary recommendation:** build the ROUNDS mode as an **EW add-on**.
- It is a separate, non-unsafe mod with a module appended to `extra_modules.lua` and its own `ew_api.new_rpc_namespace`.
- A host-driven state machine runs the rounds. Arenas are pixel scenes at fixed coordinates.
- The host runs EW in **PvP** mode (plus "Enable friendly fire") so that deaths go through PvP's keep-alive path. The add-on then disables EW's biome-hopping PvP hooks and redirects `pvp.move_next_hm`.

**Fallbacks:**
- An append-only content add-on for Noita Arena gets ROUNDS-like play fastest, but doesn't produce a new mode.
- A new Noita Online game mode means building your own sync.
- Standalone networking is the highest effort and risk.

### Cited Findings
These are the decision-relevant facts behind the comparison; each is cited in sections 1–6.
- EW: actively released (v1.6.3 through v1.6.8 in Jun–Oct 2026), 1,376 stars, Steam or direct IP, MIT/Apache, auto-installing proxy. — [EW releases](https://github.com/IntQuant/noita_entangled_worlds/releases); [EW README](https://github.com/IntQuant/noita_entangled_worlds/blob/master/README.md)
- EW wand fire is replayed deterministically with synced RNG; local health keeps a dead PvP player alive and moves them away. — [local init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua); [local local_health.lua L336-356](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/local_health/local_health.lua)
- Arena: 14,250 Workshop subscribers, ROUNDS-style card system, Steam-only, unlicensed, client-reported deaths. — [Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3035468502); [noita-arena README](https://github.com/EvaisaDev/noita-arena/blob/main/README.md); [gameplay.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/gameplay.lua)
- Noita Online is designed for third-party game modes (the `gamemodes.lua` plugin table), but the framework itself is unsafe and distributed from GitHub. — [evaisa.mp README](https://github.com/EvaisaDev/evaisa.mp/blob/main/README.md); [evaisa.mp mod.xml](https://github.com/EvaisaDev/evaisa.mp/blob/main/mod.xml)
- NoitaMP, an attempt at standalone synchronous multiplayer, was archived without ever working. — [NoitaMP](https://github.com/Ismoh/NoitaMP)

### Inferences

#### Strategy comparison

| Strategy | Effort | Robustness / desync risk | Install friction | Maintenance risk | License |
|---|---|---|---|---|---|
| **A. EW add-on** (recommended) | Medium. You write the game loop, cards and arenas; player, wand, projectile, entity and world sync come free. | Good. EW's deterministic fire replay and Rust sync are battle-tested in co-op. PvP fairness is trust-based (client-reported state), and world sync adds bandwidth. | Every player installs the EW proxy, enables unsafe mods, and launches through the proxy. The add-on can be a normal Workshop mod. | Medium. Relies on undocumented internals (`ctx.*`, PvP module, hooks), but EW is active and those files didn't change from 1.6.2 to 1.6.8. | MIT/Apache; clean. |
| **B. Arena content add-on** (new arenas/cards via appends) | Low | Same as Arena: client-reported deaths. | Arena from the Workshop plus Noita Online from GitHub (unsafe). | Medium-high: undocumented data files. | OK if append-only. |
| **C. New Noita Online game mode** | High. Lobby and messaging come free; all game sync must be built. | Only as good as your own sync. | Noita Online plus your mod. | Framework updates (1.21.x). | Framework unlicensed; use as a dependency only. |
| **D. Fork Noita Arena** | Low–medium | Same as Arena. | Fork plus Noita Online. | You own it. | Needs Evaisa's permission. |
| **E. Standalone** (own luasteam/pollnet + NoitaPatcher) | Very high: re-implement player, projectile, RNG and world sync. | Unknown (NoitaMP is the cautionary tale). | Own unsafe DLLs. | All on you. | NoitaPatcher terms unclear. |

#### Concrete EW integration plan

All file paths are inside `mods/quant.ew/`.

1. **Packaging.**
   - `mods/<rounds>/mod.xml` with `request_no_api_restrictions="0"`.
   - `init.lua`:
     ```lua
     if ModIsEnabled("quant.ew") then
         ModLuaFileAppend("mods/quant.ew/files/api/extra_modules.lua", "mods/<rounds>/files/ew_rounds.lua")
     end
     ```
   - `ew_rounds.lua`:
     ```lua
     local ew_api = dofile_once("mods/quant.ew/files/api/ew_api.lua")
     local rpc = ew_api.new_rpc_namespace("rnd")
     ```
     It returns `{ on_late_init, on_local_player_spawn, on_world_update, on_world_update_host, on_new_entity, … }`.
   - Contract: `files/api/extra_modules.lua`; loader: `init.lua` `load_extra_modules()`.

2. **Proxy lobby.** The host creates a Steam or IP lobby in `noita_proxy` and selects game mode "PvP" and "Enable friendly fire". Everyone starts a New Game. The add-on can read `ctx.proxy_opt.pvp` and `ctx.proxy_opt.friendly_fire`, and warn if either is off.

3. **Neutralise EW's PvP flow.**
   - In `on_late_init` (which runs after EW's `load_modules`), remove entries with `system_name=="pvp"` from `ctx.hook.on_world_update`, `ctx.hook.on_world_update_host` and `ctx.hook.on_new_entity`. This stops the first-frame `teleport_into_biome`, the Holy Mountain cleanup and the timers.
   - Replace `pvp.move_next_hm` with your own death handler. `local_health.player_died()` calls it after `rpc.spawn_ragdoll` and `remove_stuff`.
   - Get the table via `dofile_once("mods/quant.ew/files/system/pvp/pvp.lua")`.
   - Keep `pvp.players_by_floor[...]` consistent if you want `spectate.lua` and `player_arrows.lua` to hide in-fight players.
   - Fragile: re-test on every EW update, and consider an upstream PR that adds a "round controller" capability.

4. **In-world lobby and ready-up.**
   - After `on_local_player_spawn` (messages are dropped before `ctx.ready`), clients send `rpc.hello(ADDON_VERSION)` (reliable).
   - The host tracks players with `ctx.players` / `ctx.host_id` / `ctx.is_host`, or `GameHasFlagRun("ew_flag_this_is_host")` from other contexts.
   - Players wait in a lobby pixel scene. `rpc.ready(bool)` uses `opts_reliable` and `opts_everywhere`, or a `rpc:create_var("ready")`.

5. **Card-pick phase.**
   - The host sends `rpc.phase_cards(round, card_seed, pickers)` (reliable, everywhere).
   - Each picker draws a GUI (`GuiCreate` / `GuiStartFrame` in `on_world_update`), seeded per peer (`CrossCall("ew_per_peer_seed")` or `ctx.my_id` plus round).
   - The picker applies effects **to its own player only**: perks or game effects via `LoadGameEffectEntityTo`, wand edits via EW's bundled `files/lib/EZWand.lua`.
   - EW propagates the results: inventory via the 5-frame hash check, perks every 120 frames.
   - After non-vanilla item edits call `dofile_once("mods/quant.ew/files/api/ew_crosscalls.lua").force_update_inventory()`.
   - The client then sends `rpc.card_done(card_id)`.

6. **Round start.**
   - The host assigns spawn slots from the sorted `ctx.players` keys (as in `end_fight.lua`'s `teleport_random`) and sends `rpc.round_start(round, arena_id, slots)` (reliable, everywhere).
   - Each client then:
     - (a) ensures the arena's pixel scene is loaded at fixed coordinates (deterministic `LoadPixelScene`, which EW wraps in `wang_hooks/synced_pixel_scenes.lua`);
     - (b) teleports `ctx.my_player.entity` with the `pvp.lua` `tp()` pattern (`EntitySetTransform`, `PlatformShooterPlayerComponent.mDesiredCameraPos`, re-set after 4 frames);
     - (c) heals and cleanses, like `end_fight.lua`'s `remove_game_effects` plus `EntityInflictDamage(..., -1e8, "DAMAGE_HEALING", ...)`;
     - (d) adds `PROTECTION_ALL` (`pvp/safe_effect.xml`) and uses `util.set_ent_firing_blocked` for a countdown.

7. **Fight.** EW replicates wand fire and projectiles (`OnProjectileFired`, `net_handling.mod.fire`). `local_health` maintains kill credit in `pvp.last_damage` through the `ew_damage_message` crosscall.

8. **Death detection.** Your replacement for `pvp.move_next_hm(true)`:
   - broadcasts `rpc.died(round, pvp.last_damage)` (reliable, everywhere);
   - moves the local player to a spectator box;
   - lets `spectate.lua` handle the camera.

   `on_player_died` / `OnPlayerDied` is not the PvP path: in PvP the entity is kept alive.

9. **Round end and scoring.**
   - In `on_world_update_host`, the host keeps `alive = round_participants - died`.
   - Each frame it drops peers missing from `ctx.players`, because there is no leave hook.
   - When `#alive <= 1` (or a host timer expires, mirroring `pvp.lua`'s `update_timer` / `timer_ended`), it broadcasts `rpc.round_end(round, winner, scores)` (reliable, everywhere).
   - The host owns the scores. Losers enter the next card phase.
   - At first-to-N, send `rpc.match_end(winner)`.

10. **Hardening.**
    - Add a version handshake, since RPC ids depend on definition order.
    - Let the host also validate deaths, for example by checking the victim's reported HP over time, because clients own their own state.
    - Keep arena props tagged correctly: `ew_synced`, `ew_unique`, or `ewext.notrack` for local-only.
    - Avoid `BiomeMapLoad_KeepPlayer` mid-run.
    - Expect projectile desync at high latency or with differing frame rates: EW scales lifetimes and velocities by the fps ratio but replays shots locally.

#### Overall
EW wins on licensing, active maintenance, both Steam and IP play, and having a working sync layer. Noita Arena wins on ready-made ROUNDS content and Workshop reach. If the goal is a *new* mode quickly, the EW add-on above is the best fit. If the goal is ROUNDS-like gameplay with minimal code, an append-only content pack for Arena is cheaper but stays inside Arena's design and trust model.

### Gaps
- Nothing was play-tested (launching was forbidden). Monkey-patching `pvp`, removing its hooks, and whether friendly fire is required all need in-game verification on EW 1.6.8.
- EW's bandwidth and latency in a small-arena PvP setting, and Arena's real-world desync and cheating rates, have no published measurements that I could find.
- No EW maintainer statement was found on supporting third-party game modes or a pluggable PvP controller. Asking on the EW Discord or opening a GitHub discussion would close this gap.
