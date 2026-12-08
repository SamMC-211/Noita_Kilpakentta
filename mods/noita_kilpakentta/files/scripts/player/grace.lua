-- Grace periods (0.3.23; user 2026-12-07: "upon spawning into an arena there should be a 3 second grace period before
-- you are able to take damage (A shield should be active surrounding the player while loading and until the grace
-- period is up) Also when you come back as an enemy you should have a 3 second grace period as well so other players
-- cant instantly kill you when you come back"; answer: "Move and shoot; shooting ends it").
--   * arena: a shield bubble (the Shield perk's look, as the block - player/shield.lua) is around the player from the
--     fight start - the trip in, the loading, the countdown, which the game's own protection already covers - until
--     the host's grace_seconds (default 3) after FIGHT!. From FIGHT! on our damage hook takes no damage at all
--     (Globals nk_grace_until, player/damage_hook.lua). The player can move and shoot; their first shot ends it.
--   * Monstrous Return (perks/custom_perks.lua): the same for the creature, from the moment it appears.
--   * Divine Intervention (0.3.24, perks/divine.lua): the same for a player its holy bomb brought back.
--   * the others see the bubble on their copy of this player (message "grace"). Nothing else has to travel: Entangled
--     Worlds decides every hit on a player in that player's own game, where the hook stops it.
-- Not for a player watching the fight, eliminated or spectating.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local shield = dofile_once("mods/noita_kilpakentta/files/scripts/player/shield.lua")

local G = {
	kind = nil,            -- "arena" | "comeback" | nil (no grace)
	hold = false,          -- bubble up, damage window not started yet (the countdown: the game's protection is on)
	since = nil,           -- frame the damage window started (a shot pressed after it ends the grace)
	until_frame = -1,      -- damage blocked through this frame
	fight_n = nil,         -- the fight whose arena grace has been handled
	visual = nil, body = nil,
	remote = {},           -- peer -> { visual, until_frame, body }
	count = 0, last = "",  -- dev panel
}
G.HOLD_FRAMES = 60 * 60       -- the others' bubble while this player waits for FIGHT! (refreshed at FIGHT!)
G.MAX_FRAMES = 60 * 60        -- no remote bubble lasts longer than this, whatever a message says
G.DEFAULT_SECONDS = 3

local function seconds_of(fight)
	local s = fight and fight.t and tonumber(fight.t.grace_seconds)
	if s == nil then s = G.DEFAULT_SECONDS end
	return math.max(0, s)
end

local function kill(e)
	if e and e ~= 0 and EntityGetIsAlive(e) then EntityKill(e) end
end

local function local_only(app, e)
	if e and e ~= 0 and app.net.LOCAL_ONLY_TAG then EntityAddTag(e, app.net.LOCAL_ONLY_TAG) end
end

-- the bubble follows `body` (a new body - a polymorph - gets a new bubble)
local function follow(app, st, body)
	if not body or body == 0 or not EntityGetIsAlive(body) then
		kill(st.visual)
		st.visual, st.body = nil, nil
		return
	end
	local x, y = EntityGetTransform(body)
	y = y + shield.CENTER_DY
	if st.body ~= body or not (st.visual and EntityGetIsAlive(st.visual)) then
		kill(st.visual)
		st.visual, st.body = shield.spawn_visual(x, y), body
		local_only(app, st.visual)
	else
		EntitySetTransform(st.visual, x, y)
	end
end

local function send(app, on, frames)
	app.net.send(protocol.GRACE, { on = on, d = frames })
end

-- ------------------------------------------------------------------------------------------- this game's player
-- bubble up, no damage window yet (the fight's countdown)
function G.hold_for(app, kind)
	if G.kind == kind and G.hold then return end
	G.kind, G.hold, G.since, G.until_frame = kind, true, nil, -1
	GlobalsSetValue("nk_grace_until", "-1")
	send(app, true, G.HOLD_FRAMES)
	log.info("grace: shield bubble up (%s) until %s", kind, kind == "arena" and "after FIGHT!" or "it starts")
end

-- the damage window: no damage for `seconds` from now (0: no grace at all)
function G.start(app, kind, seconds, now)
	now = now or GameGetFrameNum()
	if not seconds or seconds <= 0 then
		G.stop(app, "grace is 0 s")
		return
	end
	local frames = math.floor(seconds * 60 + 0.5)
	G.kind, G.hold, G.since, G.until_frame = kind, false, now, now + frames
	G.count = G.count + 1
	GlobalsSetValue("nk_grace_until", tostring(G.until_frame))
	send(app, true, frames)
	log.info("grace: %s - no damage for %.1f s (shooting ends it)", kind, seconds)
end

function G.stop(app, why)
	if not G.kind then return end
	local now = GameGetFrameNum()
	G.last = string.format("%s ended: %s%s", G.kind, why or "?",
		G.since and string.format(" after %.1f s", (now - G.since) / 60) or "")
	log.info("grace: %s", G.last)
	G.kind, G.hold, G.since, G.until_frame = nil, false, nil, -1
	GlobalsSetValue("nk_grace_until", "-1")
	kill(G.visual)
	G.visual, G.body = nil, nil
	send(app, false, 0)
end

-- a shot pressed since the window started. Only Fire: throwing isn't shooting, and neither is raising the shield (Q by
-- default since 0.3.28; a player may still put it on the right mouse button).
local function fired(body)
	local c = putil.comp(body, "ControlsComponent")
	if not c then return false end
	return ComponentGetValue2(c, "mButtonDownFire") == true
		and (ComponentGetValue2(c, "mButtonFrameFire") or 0) >= (G.since or 0)
end

-- every frame. body = the entity this game's player is now (their own or a creature); ctx = { fight, eliminated,
-- spectating }
function G.update(app, now, body, ctx)
	local f = ctx.fight
	local in_fight = f ~= nil and not f.watching and not ctx.eliminated and not ctx.spectating
	-- the arena's grace: bubble from the fight start, the damage window from FIGHT!
	if in_fight then
		if G.fight_n ~= f.n then
			G.fight_n = f.n
			if G.kind then G.stop(app, "a new fight") end
			if f.phase == "countdown" then
				G.hold_for(app, "arena")
			elseif f.phase == "live" and f.live_frame then      -- first seen after FIGHT!: what is left of it
				local left = seconds_of(f) - (now - f.live_frame) / 60
				if left > 0 then G.start(app, "arena", left, now) end
			end
		end
		if G.kind == "arena" and G.hold and f.phase == "live" then
			G.start(app, "arena", seconds_of(f), f.live_frame or now)
		end
	elseif G.kind then
		G.stop(app, (not f) and "the fight is over" or "out of the fight")
	end
	if G.kind and not G.hold then
		if now > G.until_frame then
			G.stop(app, "time")
		elseif body and fired(body) then
			G.stop(app, "you shot")
		end
	end
	if G.kind then
		follow(app, G, body)
	end
	-- the others' bubbles on their copies here
	for peer, st in pairs(G.remote) do
		if now > st.until_frame then
			kill(st.visual)
			G.remote[peer] = nil
		else
			follow(app, st, app.net.peer_entity(peer))
		end
	end
end

-- Monstrous Return's creature has appeared (perks/custom_perks.lua)
function G.comeback(app, fight, now)
	G.start(app, "comeback", seconds_of(fight), now)
end

-- 0.3.24: Divine Intervention brought the player back (match/fight_client.lua on_revive) - the same grace
function G.revive(app, fight, now)
	G.start(app, "revive", seconds_of(fight), now)
end

-- ------------------------------------------------------------------------------------------- the others
function G.on_message(app, p, sender)
	if type(p) ~= "table" or sender == nil or sender == app.net.my_peer_id() then return end
	local st = G.remote[sender]
	if not p.on then
		if st then kill(st.visual) end
		G.remote[sender] = nil
		return
	end
	local frames = math.min(G.MAX_FRAMES, math.max(1, tonumber(p.d) or 180))
	st = st or {}
	st.until_frame = GameGetFrameNum() + frames
	G.remote[sender] = st
end

-- for the dev panel
function G.status(now)
	if G.kind then
		if G.hold then return string.format("grace: %s, bubble up (waiting for FIGHT!)", G.kind) end
		return string.format("grace: %s, %.1f s left", G.kind, math.max(0, G.until_frame - now) / 60)
	end
	return G.last ~= "" and ("grace: " .. G.last) or nil
end

return G
