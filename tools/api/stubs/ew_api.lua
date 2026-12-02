---@meta
-- Hand-written LuaLS annotations for the parts of Noita Entangled Worlds (EW, mod id "quant.ew") that
-- Noita Kilpakentta uses. Editor help only - never loaded by the game.
-- Source: EW v1.6.2 files/api/*.lua, files/core/{net,ctx,player_fns}.lua, docs/hooks.md (see research notes).
-- STABLE (promised by EW): ew_api.new_rpc_namespace, ew_api.rpc_player_data, ew_crosscalls.force_update_inventory.
-- EVERYTHING ELSE here is EW-internal and may change between EW releases: access it only through
-- mods/noita_kilpakentta/files/scripts/net/ew_adapter.lua.

---@class EwPlayerData
---@field entity integer        player entity on this client (local player or remote avatar)
---@field peer_id string        64-bit peer id as a string
---@field name string           nickname
---@field fps number

---@class EwRpcNamespace
---Any function assigned into the namespace becomes an RPC; calling it broadcasts the call to all peers.
---RPC ids come from definition ORDER: every peer must run the identical add-on version.
local EwRpcNamespace = {}
---Next defined RPC is reliable: "called exactly once (unless a disconnection happens), and ordered".
function EwRpcNamespace.opts_reliable() end
---Next defined RPC also runs locally on the caller.
function EwRpcNamespace.opts_everywhere() end
---Reliable per-peer replicated variable, re-sent on on_should_send_updates.
---@param name string
---@param on_change fun(peer_id: string, value: any)?
---@return table var  # var.set(value) / var.values[peer_id]
function EwRpcNamespace:create_var(name, on_change) end

---@class EwApi
local EwApi = {}
---@param id string unique namespace id, e.g. "noita_kilpakentta"
---@return EwRpcNamespace
function EwApi.new_rpc_namespace(id) end
---Inside an RPC handler: player_data of the peer that sent it.
---@return EwPlayerData
function EwApi.rpc_player_data() end

---@class EwCrossCalls
local EwCrossCalls = {}
---Resend the local inventory (call after editing wands/spells in a non-vanilla way). Any Lua context.
function EwCrossCalls.force_update_inventory() end

---@class EwProxyOpt
---@field pvp boolean|nil
---@field friendly_fire boolean|nil
---@field game_mode string|nil       "shared_health" | "local_health"

---@class EwHookEntry
---@field fn function
---@field system_name string

---@class EwCtx  (EW-INTERNAL)
---@field my_id string
---@field host_id string
---@field is_host boolean
---@field ready boolean              false until the local player spawned (RPCs are dropped until then)
---@field my_player EwPlayerData
---@field players table<string, EwPlayerData>  peer_id -> player data (no "player left" hook: poll this)
---@field proxy_opt EwProxyOpt
---@field rpc_peer_id string         sender of the RPC currently being handled
---@field rpc_player_data EwPlayerData
---@field hook table<string, EwHookEntry[]>    hook name -> registered entries
---@field cap table                  capabilities (see EW docs/capabilities.md)
ctx = {}

--[[ Hooks an EW module can export (return them in the module table). Documented in EW docs/hooks.md:
  on_world_initialized(), on_new_entity(entities), on_world_update(), on_world_update_post(),
  on_world_update_client(), on_world_update_host(), on_new_player_seen(new_playerdata, player_count),
  on_local_player_spawn(my_player), on_client_spawned(peer_id, new_playerdata), on_should_send_updates(),
  on_draw_debug_window(imgui), on_local_player_polymorphed(), on_client_polymorphed(), on_late_init()
  Undocumented but dispatched: on_projectile_fired(...), on_player_died(entity)
]]
