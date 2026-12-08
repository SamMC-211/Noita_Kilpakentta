-- The ONLY file allowed to touch Entangled Worlds internals (ctx, pvp module, hook tables).
-- EW promises stability only for ew_api.new_rpc_namespace / ew_api.rpc_player_data / force_update_inventory.
-- Everything else used here can change between EW releases -> re-test this file on every EW update.
-- Verified against EW 1.6.8 (2026-12-02): local_health calls pvp.move_next_hm(true) on death; pvp hooks are
-- registered with system_name "pvp"; remote players turn hostile (herd player_pvp) only with friendly fire on.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")

local M = {
	rpc = nil,
	ew_api = nil,
	peer_versions = {},  -- peer_id -> { version, protocol }
	handlers = {},       -- message kind -> function(payload, sender_peer_id)
	on_pvp_death = nil,  -- function(killer_peer_or_nil), set by the app
	takeover = { attempted = false, active = false, removed = 0 },
}

-- Tag for entities each client makes for itself and EW must never ship to the others (EW's own opt-out tag, used by
-- its orb and polymorph sync). First user: the heal fountains' bolts (arena/fountains.lua) - every game rains its own
-- and heals only its own player.
M.LOCAL_ONLY_TAG = "ew_no_enemy_sync"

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

-- Sorted list of peer ids currently in the session (always includes us).
function M.roster()
	local list, seen = {}, {}
	for peer, _ in pairs(M.players()) do
		if not seen[peer] then seen[peer] = true; table.insert(list, peer) end
	end
	local me = M.my_peer_id()
	if me and not seen[me] then table.insert(list, me) end
	table.sort(list, function(a, b) return tostring(a) < tostring(b) end)
	return list
end

function M.peer_entity(peer)
	if peer == M.my_peer_id() and ctx and ctx.my_player then return ctx.my_player.entity end
	local pd = M.players()[peer]
	return pd and pd.entity
end

function M.peer_name(peer)
	if not peer then return "-" end
	local pd = M.players()[peer]
	if pd and pd.name then return pd.name end
	if peer == M.my_peer_id() then return "you" end
	return tostring(peer)
end

-- local entity id (e.g. an attacker) -> peer id, or nil
function M.peer_of_entity(entity)
	if not (ctx and ctx.player_data_by_local_entity and entity) then return nil end
	local pd = ctx.player_data_by_local_entity[entity]
	return pd and pd.peer_id
end

function M.proxy_option(name)
	return ctx and ctx.proxy_opt and ctx.proxy_opt[name]
end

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
	log.guard("message " .. tostring(kind), fn, payload, (pd and pd.peer_id) or (ctx and ctx.rpc_peer_id))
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
		if protocol ~= config.PROTOCOL or version ~= config.VERSION_LABEL then
			log.screen("Kilpakentta version mismatch: %s has %s (protocol %s), you have %s (protocol %s)",
				M.peer_name(sender), version, protocol, config.VERSION_LABEL, config.PROTOCOL)
		else
			log.info("hello from %s (Kilpakentta %s)", M.peer_name(sender), version)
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
	if M.rpc then M.rpc.hello(config.VERSION_LABEL, config.PROTOCOL) end
end

-- ------------------------------------------------------------------------------------------- EW PvP takeover
-- EW's own PvP ("pvp" system) hard-wires a biome race. To run our fights on top of EW's PvP mode we:
--   1. remove every hook entry registered under system_name "pvp" (in on_late_init, before the first update),
--   2. replace pvp.move_next_hm, which local_health calls (by name) when a PvP player "dies".
-- Spike S2 verifies this in game. Controlled by the "Take over EW PvP" mod setting (default on).
function M.take_over_ew_pvp()
	M.takeover.attempted = true
	if not (ctx and ctx.hook and ctx.proxy_opt and ctx.proxy_opt.pvp) then
		log.info("EW PvP mode not active - nothing to take over")
		return false
	end
	local removed = 0
	for _, list in pairs(ctx.hook) do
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
			local killer = pvp.last_damage
			pvp.last_damage = nil
			if died and M.on_pvp_death then M.on_pvp_death(killer) end
		end
	end
	M.stop_shared_perks()
	M.takeover.active = true
	M.takeover.removed = removed
	log.info("took over EW PvP: removed %s pvp hook entries", removed)
	return true
end

-- 0.3.17: Entangled Worlds treats some perks as the whole world's (its co-op "global perks": Unlimited Spells, No More
-- Shuffle, ...): when one player has one, every other game gives it to its own player too - the 2026-12-06 log shows
-- "spawn_perk UNLIMITED_SPELLS" in the host's game after another player picked it. In PvP a pick is the picker's own.
-- EW's lobby option disabled_globals switches that sharing off per perk; EW reads it at its first world update, which
-- comes after on_late_init (where the takeover normally runs).
M.SHARED_PERKS = { "NO_MORE_SHUFFLE", "UNLIMITED_SPELLS", "TRICK_BLOOD_MONEY", "GOLD_IS_FOREVER", "EXTRA_MONEY_TRICK_KILL",
	"EXTRA_MONEY", "PEACE_WITH_GODS", "EXTRA_SHOP_ITEM", "GENOME_MORE_LOVE", "GENOME_MORE_HATRED", "GLOBAL_GORE" }
function M.stop_shared_perks()
	if not (ctx and ctx.proxy_opt) then return false end
	local cur = ctx.proxy_opt.disabled_globals
	local list = {}
	if type(cur) == "string" and cur ~= "" then list[1] = cur end
	for _, id in ipairs(M.SHARED_PERKS) do table.insert(list, id) end
	ctx.proxy_opt.disabled_globals = table.concat(list, ",")
	M.takeover.shared_perks_off = true
	log.info("EW's shared perks are off for PvP (%d perks)", #M.SHARED_PERKS)
	return true
end

-- 0.3.17 (new game, player/reset.lua): EW only ever ADDS perks to its copy of another player - a perk that leaves his
-- list stays on the copy (perk_fns.update_perks walks the new list only). EW itself kills a copy to rebuild it (when a
-- perk count goes down); so do we: EW makes a fresh one at once (player_fns.respawn_if_necessary) and gives it the
-- perks the player has now with the next perk message (every 2 s). Delayed, so that message is from after their reset.
M.rebuilds = {}   -- peer -> frame at which to rebuild EW's copy of that player
function M.rebuild_peer_later(peer, frames)
	if not peer or peer == M.my_peer_id() then return end
	M.rebuilds[peer] = GameGetFrameNum() + (frames or 240)
end

local function rebuild_due(now)
	for peer, at in pairs(M.rebuilds) do
		if now >= at then
			M.rebuilds[peer] = nil
			local pd = M.players()[peer]
			local e = pd and pd.entity
			if e and EntityGetIsAlive(e) and not EntityHasTag(e, "player_unit") then   -- never our own player
				EntityKill(e)
				log.info("rebuilt Entangled Worlds' copy of %s (their perks were reset)", M.peer_name(peer))
			end
		end
	end
end

function M.on_late_init()
	if not ctx then
		log.warn("EW context not found - is Entangled Worlds connected to its proxy?")
		return
	end
	if ctx.proxy_opt and ctx.proxy_opt.pvp and not ctx.proxy_opt.friendly_fire then
		log.warn("EW PvP is on but 'Enable friendly fire' is off - players can't damage each other")
	end
	if ModSettingGet("noita_kilpakentta.take_over_ew_pvp") ~= false then
		M.take_over_ew_pvp()
	end
end

local function takeover_wanted()
	return ModSettingGet("noita_kilpakentta.take_over_ew_pvp") ~= false
end

-- every frame (0.3.9): a game that learned about PvP mode only after start-up takes it over then (each attempt is
-- cheap; it stops as soon as it worked)
function M.update(now)
	if next(M.rebuilds) then rebuild_due(now) end
	if now % 60 ~= 30 or M.takeover.active or not takeover_wanted() then return end
	if ctx and ctx.hook and ctx.proxy_opt and ctx.proxy_opt.pvp then M.take_over_ew_pvp() end
end

-- the host's "tether range" (EW Mod Settings; 0 = off): EW pulls clients that wander further than this from the host
-- back to the host - it fights our teleports between the waiting room and the arenas
function M.tether_range()
	return tonumber(ModSettingGet("quant.ew.tetherrange") or 0) or 0
end

-- this game's player died the EW way and EW's AI ("notplayer") drives the body now - it can't take part until the
-- player restarts (since 0.3.9 our damage hook keeps deaths away from EW, so this should never be true)
function M.is_ghost()
	return GameHasFlagRun("ew_flag_notplayer_active") == true
end

-- this game's EW-side setup in plain words, for the host's checklist (empty = fine). Host-wide options (game mode,
-- friendly fire, tether) are the host's; every game reports its own takeover in its status message.
function M.setup_problems()
	local out = {}
	if not ctx then
		table.insert(out, "Entangled Worlds isn't connected (start Noita from the Entangled Worlds app)")
		return out
	end
	if not M.proxy_option("pvp") then
		-- EW hands its lobby settings to the game when Noita connects at start-up, and loads its PvP system only then:
		-- a mode picked in the EW app while this game already runs doesn't reach it
		table.insert(out, string.format("Entangled Worlds: this game started in game mode '%s', not PvP - pick PvP in the "
			.. "EW app, then quit Noita and start it again from the app (EW reads the mode only at start-up)",
			tostring(M.proxy_option("game_mode") or "?")))
	elseif not M.proxy_option("friendly_fire") then
		table.insert(out, "Entangled Worlds lobby: tick 'Enable friendly fire'")
	end
	if M.is_host() and M.tether_range() > 0 then
		table.insert(out, "Entangled Worlds Mod Settings: set 'tether range' to 0 (it pulls players back to you)")
	end
	if not takeover_wanted() then
		table.insert(out, "Mod Settings > Developer > Take over EW PvP is off (turn it on, restart)")
	elseif M.proxy_option("pvp") and not M.takeover.active then
		table.insert(out, "the PvP takeover hasn't worked yet in your game")
	end
	return out
end

-- Call after any non-vanilla wand/spell edit so EW re-sends the inventory to other peers.
function M.force_update_inventory()
	local ok, cross = pcall(dofile_once, "mods/quant.ew/files/api/ew_crosscalls.lua")
	if ok and cross and cross.force_update_inventory then cross.force_update_inventory() end
end

-- short status lines for the dev panel
function M.status_lines()
	local lines = {}
	table.insert(lines, string.format("EW: host=%s  pvp=%s  friendly fire=%s", tostring(M.is_host()),
		tostring(M.proxy_option("pvp") == true), tostring(M.proxy_option("friendly_fire") == true)))
	local t = M.takeover
	table.insert(lines, string.format("PvP takeover: %s   EW shared perks: %s", t.active and ("active (" .. t.removed .. " hooks removed)")
		or (t.attempted and "not active (EW PvP mode off?)" or "off"), t.shared_perks_off and "off (PvP)" or "EW default"))
	table.insert(lines, string.format("EW options this game got at start-up: game_mode=%s pvp=%s friendly_fire=%s",
		tostring(M.proxy_option("game_mode")), tostring(M.proxy_option("pvp")), tostring(M.proxy_option("friendly_fire"))))
	table.insert(lines, string.format("EW tether range: %d (must be 0)   EW ghost: %s", M.tether_range(), tostring(M.is_ghost())))
	for _, p in ipairs(M.setup_problems()) do table.insert(lines, "PROBLEM: " .. p) end
	return lines
end

return M
