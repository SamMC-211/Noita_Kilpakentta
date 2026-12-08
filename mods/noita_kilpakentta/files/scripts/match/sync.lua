-- Host authority (0.3.9; user, first multiplayer session 2026-12-03: "my commands should be truth and bring along any
-- friends when they're ran"). Messages alone weren't enough: a player who missed one (still loading, joined late,
-- restarted their game, or EW's ghost had their body) simply stayed where they were.
--   * The HOST says every 2 s where everyone must be (protocol "state"): in the running fight (its fight_start payload)
--     or in the waiting room - or "free" when nothing runs (no rule then: dev previews etc.).
--   * EVERY game - the host's own included - follows it: a game in the wrong place is brought there. A player with no
--     spawn in the fight, or arriving after FIGHT!, watches from the spectator gallery (user choice: "watch, then join
--     next round" - match_controller lets them in at the next draft).
--   * Every game reports itself every 2 s (protocol "status"): world check, where it is, version, EW takeover, ghost.
--     The host's setup checklist (core/app.lua) and the match's newcomer check read these.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local scoring = dofile_once("mods/noita_kilpakentta/files/scripts/match/scoring.lua")
local world_mode = dofile_once("mods/noita_kilpakentta/files/scripts/world/world_mode.lua")
local lobby = dofile_once("mods/noita_kilpakentta/files/scripts/world/lobby.lua")
local environment = dofile_once("mods/noita_kilpakentta/files/scripts/world/environment.lua")

local S = {
	EVERY = 120,           -- frames between state / status messages
	STATUS_STALE = 600,    -- frames without a status: "no word from their Kilpakentta"
	OUT_GRACE = 90,        -- frames outside the waiting room (while the host wants everyone there) before the trip back
	STALE_OVER = 900,      -- frames a finished fight may linger here after the host stopped everything
	RETRY = 600,           -- frames before another attempt to join the same fight (e.g. its arena is missing here)
	statuses = {},         -- peer -> { p = status payload, frame = when it arrived (our clock) }
	out_since = nil, free_since = nil,
	last = nil,            -- the last state message (dev panel)
}

-- ------------------------------------------------------------------------------------------------ host
-- deps = { fights = fight_controller, mcontrol = match_controller }
function S.host_tick(app, now, deps)
	if now % S.EVERY ~= 0 or not app.net.is_host() then return end
	local where, fight, phase = "free", false, false
	local m = deps.mcontrol.where()
	local cur, cphase = deps.fights.current()
	if m == "lobby" then
		where = "lobby"
	elseif cur and (m == "fight" or m == nil) then
		where, fight, phase = "fight", cur, cphase
	elseif m == "fight" then
		where = "lobby"                                  -- (a match between fights with no fight on: shouldn't happen)
	end
	local match = false
	if deps.mcontrol.active and deps.mcontrol.state then
		match = { seed = deps.mcontrol.seed, snapshot = scoring.snapshot(deps.mcontrol.state) }
	end
	-- 0.3.17 (core/access.lua): the host's look - All sight, brightness, time of day, sky - is everyone's
	-- 0.3.18: + the host's fight wins per orb, for the waiting room's line on the other games
	-- 0.3.19: + the host's wand-editing rule (player/wand_editing.lua; fights carry it in their tuning too)
	app.net.send(protocol.STATE, { where = where, fight = fight, fight_phase = phase, match = match,
		look = environment.look(), points = deps.mcontrol.points_setting and deps.mcontrol.points_setting() or nil,
		wand_editing = config.setting("wand_editing", config.defaults.wand_editing) })
end

-- 0.3.17: the Arena lighting a game's shader was started with (init.lua; it can't change without a restart) has to be
-- the host's - "Fully bright" takes the darkness away. The text for a game whose lighting differs, or nil.
function S.lighting_problem(mine, host)
	if not mine or not host or mine == host then return nil end
	return string.format("Arena lighting '%s' (the host's is '%s') - quit to the main menu, Mod Settings > Developer > "
		.. "Arena lighting, then start again", tostring(mine), tostring(host))
end

function S.on_status(app, p, sender)
	if type(p) ~= "table" or sender == nil then return end
	S.statuses[sender] = { p = p, frame = GameGetFrameNum() }
end

-- a peer's game is ready to play: reported in recently, arena world, same version, not an EW ghost
function S.peer_ready(app, peer)
	local st = S.statuses[peer]
	if not st or GameGetFrameNum() - st.frame > S.STATUS_STALE then return false end
	local p = st.p
	return p.world == "arena" and p.version == config.VERSION_LABEL and not p.ghost
end

-- the host's checklist lines about the OTHER players (empty = all fine)
function S.peer_problems(app)
	local out, me, now = {}, app.net.my_peer_id(), GameGetFrameNum()
	for _, peer in ipairs(app.net.roster()) do
		if peer ~= me then
			local name = app.net.peer_name(peer)
			local st = S.statuses[peer]
			if not st or now - st.frame > S.STATUS_STALE then
				table.insert(out, name .. ": no word from their Kilpakentta (mod missing or off, or still loading)")
			else
				local p = st.p
				if p.version ~= config.VERSION_LABEL then
					table.insert(out, string.format("%s has Kilpakentta %s, you have %s - same zip for everyone",
						name, tostring(p.version), config.VERSION_LABEL))
				end
				if p.world == "other" then
					table.insert(out, name .. "'s game is not the arena world (an old save?) - they must quit and start a NEW GAME")
				elseif p.world ~= "arena" then
					table.insert(out, name .. "'s game is still checking its world")
				end
				if p.ghost then
					table.insert(out, name .. " became an Entangled Worlds ghost - they must restart their game")
				end
				if p.takeover == false and app.net.proxy_option("pvp") then
					table.insert(out, name .. ": the PvP takeover isn't active in their game (Mod Settings > Developer)")
				end
				local light = S.lighting_problem(p.lighting, environment.shader_lighting)
				if light then table.insert(out, name .. ": " .. light) end
			end
		end
	end
	return out
end

-- ------------------------------------------------------------------------------------------------ every game
-- deps = { client = fight_client, mclient = match_client, transition = ui/transition }
function S.send_status(app, now, deps)
	if now % S.EVERY ~= S.EVERY / 2 then return end
	local player = putil.get_local_player()
	local where = "elsewhere"
	if deps.client.fight then
		where = "fight " .. tostring(deps.client.fight.n)
	elseif putil.alive(player) then
		local x, y = EntityGetTransform(player)
		if lobby.contains(x, y) then where = "lobby" end
	end
	app.net.send(protocol.STATUS, {
		world = world_mode.label(), where = where, version = config.VERSION_LABEL,
		takeover = (app.net.takeover and app.net.takeover.active) == true, ghost = app.net.is_ghost(),
		lighting = environment.shader_lighting or false,
	})
end

-- the host's state message, in every game (the host's own copy included: its own client can drift too)
function S.on_state(app, p, deps)
	if type(p) ~= "table" then return end
	S.last = p
	environment.set_host_look(p.look)                          -- 0.3.17: a guest's looks are the host's
	if p.where ~= "free" then S.free_since = nil end
	if not world_mode.ok() then return end                     -- checking, or an old save: nothing to follow
	local player = putil.get_local_player()
	if not putil.alive(player) then return end
	local client, mclient = deps.client, deps.mclient
	-- a running match this game doesn't know about (joined late / restarted): the orb rows, the match phase
	if type(p.match) == "table" and (mclient.phase == "idle" or mclient.phase == "match_over" or mclient.seed ~= p.match.seed) then
		mclient.join_running(app, p.match)
	end
	if p.where == "fight" and type(p.fight) == "table" then
		S.out_since = nil
		local now = GameGetFrameNum()
		local retry_ok = S.tried_n ~= p.fight.n or now - (S.tried_frame or 0) > S.RETRY
		if (not client.fight or client.fight.n ~= p.fight.n) and retry_ok then
			-- missed this fight's start: in now - watching if it is already live (or we have no spawn in it)
			S.tried_n, S.tried_frame = p.fight.n, now
			log.info("sync: joining fight %s (%s) the host is running", tostring(p.fight.n), tostring(p.fight_phase))
			client.on_fight_start(app, p.fight, { late = p.fight_phase ~= "countdown", over = p.fight_phase == "over" })
		end
	elseif p.where == "lobby" then
		if client.fight then
			log.info("sync: the host is in the waiting room - leaving fight %s", tostring(client.fight.n))
			client.return_to_lobby(app)
			S.out_since = nil
			return
		end
		if deps.transition.await then S.out_since = nil return end    -- on the way somewhere already
		local x, y = EntityGetTransform(player)
		if lobby.contains(x, y) then
			S.out_since = nil
		else
			local now = GameGetFrameNum()
			S.out_since = S.out_since or now
			if now - S.out_since >= S.OUT_GRACE then
				log.info("sync: outside the waiting room while the host wants everyone there - back in")
				lobby.send_player(player, app.my_slot and app.my_slot() or 1)
				S.out_since = nil
			end
		end
	else -- "free": nothing runs on the host
		S.out_since = nil
		local f = client.fight
		if not f then
			S.free_since = nil
			return
		end
		-- a fight that is over is still showing its result / the final orb board, which takes us back itself; only a
		-- fight still running here, or a finished one nobody came to collect, ends now
		local now = GameGetFrameNum()
		S.free_since = S.free_since or now
		if f.phase ~= "over" or now - S.free_since > S.STALE_OVER then
			log.info("sync: the host has no fight running - leaving fight %s", tostring(f.n))
			client.return_to_lobby(app)
			S.free_since = nil
		end
	end
end

return S
