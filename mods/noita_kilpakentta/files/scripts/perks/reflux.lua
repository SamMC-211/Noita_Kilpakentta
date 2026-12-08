-- "Acid Reflux" (0.3.29, custom perk NK_REFLUX - perks/custom_perk_defs.lua). User 2026-12-07: "every 10 seconds you
-- throw up a stream acid for 3 seconds (throwing up is a thing that already happens in this game so utilize that feature
-- but change the liquid to be acid". Answers: a stream starts every 10 s, counted from FIGHT! (3 s of acid, 7 s rest);
-- it goes where you aim; the perk holder is immune to acid; a strong jet (about 5 drops a frame, host setting); you keep
-- full control; also inside the grace bubble; not while you are a creature, not in the waiting room.
--
-- The game's own throwing up: its FOOD_POISONING effect makes the engine load data/entities/particles/vomit.xml now and
-- then - a "vomit" liquid emitter at the mouth with the food-poisoning sound, for half a second. When it happens can't be
-- set, and its liquid can't be changed for one player (changing that file would turn every vomit in the game into acid).
-- So this does the same on a clock: our entities/nk_reflux.xml (that sound, following the player) for the stream's
-- length, and the liquid - acid - poured from the mouth along the aim with GameCreateParticle (real liquid pixels, as the
-- arena's streams pour theirs, arena/streams.lua).
--
-- Multiplayer: as with the arena's streams, every game pours its own from its copy of the player - liquids are world
-- pixels, and Entangled Worlds' world sync keeps them in step (the game in charge of a chunk has the say). The owner's
-- game keeps the clock and says when a stream starts (protocol "reflux" { n, on, d, r }); the aim is each copy's own
-- (Entangled Worlds sends every player's aim to the others' copies of them). Hits are decided as always: acid on a
-- player hurts them in their own game.
-- Immunity: the perk itself sets the holder's acid damage to 0 (perks/perk_list_append.lua, EntitySetDamageFromMaterial).
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local custom_perks = dofile_once("mods/noita_kilpakentta/files/scripts/perks/custom_perks.lua")

local R = {
	pours = {},            -- peer -> { n, until_frame, rate, fx } - the streams flowing in this game
	cycle_n = nil,         -- this game's player: the fight whose clock is running
	last_cycle = 0,        -- ... and the last stream of it that has been started (1 = the one at 10 s)
	fight = nil,           -- fight_client's fight as of the last frame
	streams = 0, last = "",   -- dev panel
}
R.ID = "NK_REFLUX"
R.FX = "mods/noita_kilpakentta/files/entities/nk_reflux.xml"
R.MATERIAL = "acid"
R.MOUTH_DY = -8               -- px above the player's feet
R.MOUTH_OUT = 4               -- px out along the aim
R.SPEED = 170                 -- px/s: a jet reaching about 60 px before it falls (user: "A strong jet")
R.SPEED_JITTER = 0.15         -- share of the speed each drop may differ by
R.SPREAD = 0.08               -- rad either side of the aim

local function tuning(fight)
	local p = fight and fight.t and fight.t.perks
	if type(p) == "table" then return p end
	return config.read_perk_tuning()
end

local function alive(e)
	return e ~= nil and e ~= 0 and EntityGetIsAlive(e)
end

-- the body's aim as a unit vector: where its mouse points (copies: Entangled Worlds keeps it), else where it last aimed
local function aim(body)
	local c = EntityGetFirstComponentIncludingDisabled(body, "ControlsComponent")
	if c then
		for _, field in ipairs({ "mAimingVectorNormalized", "mAimingVectorNonZeroLatest" }) do
			local ax, ay = ComponentGetValue2(c, field)
			local len = math.sqrt((ax or 0) ^ 2 + (ay or 0) ^ 2)
			if len > 0.01 then return ax / len, ay / len end
		end
	end
	return 1, 0
end

-- ------------------------------------------------------------------------------------------- every game: the streams
local function stop(peer, why)
	local p = R.pours[peer]
	if not p then return end
	if p.fx and EntityGetIsAlive(p.fx) then EntityKill(p.fx) end
	R.pours[peer] = nil
	log.debug("Acid Reflux: %s's stream ended (%s)", tostring(peer), why or "?")
end

local function body_of(app, peer)
	if peer == app.net.my_peer_id() then return putil.get_local_player() end   -- a creature pours nothing
	return app.net.peer_entity(peer)
end

local function start(app, peer, p, now)
	stop(peer, "a new one")
	local frames = math.max(1, math.floor(tonumber(p.d) or 180))
	local pour = { n = p.n, until_frame = now + frames, rate = math.max(1, math.floor(tonumber(p.r) or 5)) }
	local body = body_of(app, peer)
	if alive(body) then
		local x, y = EntityGetTransform(body)
		local fx = EntityLoad(R.FX, x, y)
		if fx and fx ~= 0 then
			if app.net.LOCAL_ONLY_TAG then EntityAddTag(fx, app.net.LOCAL_ONLY_TAG) end
			local lc = EntityGetFirstComponentIncludingDisabled(fx, "LifetimeComponent")
			if lc then ComponentSetValue2(lc, "lifetime", frames) end
			EntityAddChild(body, fx)
			pour.fx = fx
		end
	end
	R.pours[peer] = pour
end

function R.on_message(app, p, sender)
	if type(p) ~= "table" then return end
	if not p.on then
		stop(sender, "its player stopped")
		return
	end
	local f = R.fight
	if not f or p.n ~= f.n or f.phase ~= "live" then return end
	start(app, sender, p, GameGetFrameNum())
end

local function pour_frame(app, peer, p, now)
	local body = body_of(app, peer)
	if not alive(body) or EntityHasTag(body, "polymorphed_player") then return end
	local x, y = EntityGetTransform(body)
	local ax, ay = aim(body)
	local mx, my = x + ax * R.MOUTH_OUT, y + R.MOUTH_DY + ay * R.MOUTH_OUT
	local base = math.atan2(ay, ax)
	SetRandomSeed(now + x, y + p.rate)
	for _ = 1, p.rate do
		local a = base + (Random() * 2 - 1) * R.SPREAD
		local sp = R.SPEED * (1 + (Random() * 2 - 1) * R.SPEED_JITTER)
		GameCreateParticle(R.MATERIAL, mx, my, 1, math.cos(a) * sp, math.sin(a) * sp, false, false, false)
	end
end

-- ------------------------------------------------------------------------------------------- every frame
-- ctx = { fight, eliminated, spectating }
function R.update(app, now, ctx)
	local f = ctx.fight
	R.fight = f
	local me = app.net.my_peer_id()
	-- this game's player: the clock. Streams start at 10 s, 20 s, ... after FIGHT! (host settings), only in their own body.
	if f and f.phase == "live" and f.live_frame and not f.watching and custom_perks.has(R.ID) then
		if R.cycle_n ~= f.n then R.cycle_n, R.last_cycle = f.n, 0 end
		local t = tuning(f)
		local every = math.max(60, t.reflux_every or 600)
		local cycle = math.floor((now - f.live_frame) / every)
		if cycle > R.last_cycle then
			R.last_cycle = cycle
			local body = putil.get_local_player()
			if ctx.eliminated or ctx.spectating then
				-- out of the fight: nothing
			elseif not alive(body) then
				R.last = "skipped a stream (you are a creature)"
				log.info("Acid Reflux: %s", R.last)
			else
				local frames = math.min(t.reflux_frames or 180, every - 1)
				R.streams = R.streams + 1
				R.last = string.format("stream %d at %.0f s", R.streams, (now - f.live_frame) / 60)
				log.info("Acid Reflux: %s - %.1f s, %d drops a frame", R.last, frames / 60, t.reflux_rate or 5)
				app.net.send(protocol.REFLUX, { n = f.n, on = true, d = frames, r = t.reflux_rate or 5 })
			end
		end
	end
	-- this game's own stream ends early when the player can't pour any more (out of the fight, or a creature)
	local own = R.pours[me]
	if own and (ctx.eliminated or ctx.spectating or not alive(putil.get_local_player())) then
		app.net.send(protocol.REFLUX, { n = own.n, on = false })
		stop(me, "you can't pour now")
	end
	-- every stream in this game
	for peer, p in pairs(R.pours) do
		if not f or f.n ~= p.n or f.phase ~= "live" or now > p.until_frame then
			stop(peer, (now > p.until_frame) and "time" or "the fight is over")
		else
			pour_frame(app, peer, p, now)
		end
	end
end

-- dev panel
function R.status(now)
	local has = custom_perks.has(R.ID)
	local flowing = 0
	for _ in pairs(R.pours) do flowing = flowing + 1 end
	if not has and flowing == 0 then return nil end
	local f = R.fight
	local next_in = ""
	if has and f and f.phase == "live" and f.live_frame then
		local every = math.max(60, tuning(f).reflux_every or 600)
		next_in = string.format("; next in %.1f s", (every - (now - f.live_frame) % every) / 60)
	end
	return string.format("Acid Reflux: %s; streams flowing here %d; yours %d%s%s", has and "on" or "-", flowing, R.streams,
		next_in, R.last ~= "" and ("; " .. R.last) or "")
end

return R
