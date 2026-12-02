-- The ONLY file allowed to touch Entangled Worlds internals (ctx, pvp module, hook tables).
-- EW promises stability only for ew_api.new_rpc_namespace / ew_api.rpc_player_data / force_update_inventory.
-- Everything else used here can change between EW releases -> re-test this file on every EW update.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")

local M = {
	rpc = nil,
	ew_api = nil,
	peer_versions = {}, -- peer_id -> { version, protocol }
	handlers = {},      -- message kind -> function(payload, sender_peer_id)
}

-- ------------------------------------------------------------------------------------------- message layer
-- All game messages travel through two fixed RPCs (msg = reliable, msg_fast = unreliable) carrying a string
-- `kind`, so adding message kinds never shifts EW's positional RPC ids. Catalog: scripts/net/protocol.lua.
function M.on(kind, fn)
	M.handlers[kind] = fn
end

local function dispatch(kind, target, payload)
	if target and target ~= M.my_peer_id() then return end -- targeted message for someone else
	local fn = M.handlers[kind]
	if not fn then
		log.debug("no handler for message '%s'", kind)
		return
	end
	local pd = M.ew_api and M.ew_api.rpc_player_data()
	fn(payload, (pd and pd.peer_id) or (ctx and ctx.rpc_peer_id))
end

-- send(kind, payload [, target_peer_id]) - reliable, ordered, also delivered locally.
function M.send(kind, payload, target)
	if M.rpc then M.rpc.msg(kind, target or false, payload or false) end
end

-- send_fast: unreliable (timer ticks, cosmetic updates). Also delivered locally.
function M.send_fast(kind, payload, target)
	if M.rpc then M.rpc.msg_fast(kind, target or false, payload or false) end
end

-- ------------------------------------------------------------------------------------------- RPC definitions
-- Called once from ew_module.lua at load time. APPEND ONLY (see protocol.lua).
function M.bind(rpc, ew_api)
	M.rpc, M.ew_api = rpc, ew_api

	rpc.opts_reliable()
	rpc.opts_everywhere()
	function rpc.hello(version, protocol)
		local pd = M.ew_api.rpc_player_data()                       -- stable API
		local sender = (pd and pd.peer_id) or (ctx and ctx.rpc_peer_id) or "?"
		M.peer_versions[sender] = { version = version, protocol = protocol }
		if protocol ~= config.PROTOCOL or version ~= config.MOD_VERSION then
			log.screen("Noita Kilpakentta version mismatch: %s has %s (protocol %s), you have %s (protocol %s)",
				sender, version, protocol, config.MOD_VERSION, config.PROTOCOL)
		else
			log.info("hello from %s (Noita Kilpakentta %s)", sender, version)
		end
	end

	rpc.opts_reliable()
	rpc.opts_everywhere()
	function rpc.msg(kind, target, payload)
		dispatch(kind, target, payload)
	end

	rpc.opts_everywhere()
	function rpc.msg_fast(kind, target, payload)
		dispatch(kind, target, payload)
	end

	-- APPEND new RPCs below this line only (and bump config.PROTOCOL). Prefer new message kinds instead.
end

function M.send_hello()
	if M.rpc then M.rpc.hello(config.MOD_VERSION, config.PROTOCOL) end
end

-- ------------------------------------------------------------------------------------------- EW state access
function M.is_host()
	return ctx ~= nil and ctx.is_host == true
end

function M.my_peer_id()
	return ctx and ctx.my_id
end

-- peer_id -> EW player_data. There is no "player left" hook: poll this every frame and diff.
function M.players()
	return (ctx and ctx.players) or {}
end

function M.proxy_option(name)
	return ctx and ctx.proxy_opt and ctx.proxy_opt[name]
end

-- ------------------------------------------------------------------------------------------- EW PvP takeover
-- EW's own PvP ("pvp" system) hard-wires a biome race. To run Noita Kilpakentta on top of EW's PvP mode we:
--   1. remove every hook entry registered under system_name "pvp" (in on_late_init, before the first update),
--   2. replace pvp.move_next_hm, which local_health calls (by name) when a PvP player "dies".
-- UNTESTED (IMPLEMENTATION_PLAN spike S2). Disabled unless the "take_over_ew_pvp" mod setting is on.
function M.take_over_ew_pvp(on_player_eliminated)
	if not (ctx and ctx.hook and ctx.proxy_opt and ctx.proxy_opt.pvp) then
		log.info("EW PvP not active - nothing to take over")
		return false
	end
	local removed = 0
	for hook_name, list in pairs(ctx.hook) do
		if type(list) == "table" then
			for i = #list, 1, -1 do
				if type(list[i]) == "table" and list[i].system_name == "pvp" then
					table.remove(list, i)
					removed = removed + 1
				end
			end
		end
	end
	local pvp = dofile_once("mods/quant.ew/files/system/pvp/pvp.lua")
	if type(pvp) == "table" then
		pvp.move_next_hm = function(died)
			if on_player_eliminated then on_player_eliminated(pvp.last_damage) end
		end
	end
	log.info("took over EW PvP: removed %s pvp hook entries", removed)
	return true
end

function M.on_late_init()
	if not ctx then
		log.warn("EW context not found - is Entangled Worlds connected to its proxy?")
		return
	end
	if ctx.proxy_opt and ctx.proxy_opt.pvp and not ctx.proxy_opt.friendly_fire then
		log.warn("EW PvP is on but 'friendly fire' is off - players may be unable to damage each other")
	end
	if ModSettingGet("noita_kilpakentta.take_over_ew_pvp") then
		M.take_over_ew_pvp(function(killer_peer)
			log.info("eliminated (killer: %s) - TODO(Phase 1): broadcast died RPC, move to spectator box", killer_peer)
		end)
	end
end

-- Call after any non-vanilla wand/spell edit so EW re-sends the inventory to other peers.
function M.force_update_inventory()
	local cross = dofile_once("mods/quant.ew/files/api/ew_crosscalls.lua")
	if cross and cross.force_update_inventory then cross.force_update_inventory() end
end

return M
