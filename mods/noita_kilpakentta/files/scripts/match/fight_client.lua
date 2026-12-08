-- CLIENT side of a fight (runs on every player, host included): stamps the arena, prepares and places the LOCAL
-- player, countdown pin, FIGHT!, out-of-bounds/sudden-death zone, elimination -> spectator, fight end, stop.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local registry = dofile_once("mods/noita_kilpakentta/files/scripts/arena/arena_registry.lua")
local loader = dofile_once("mods/noita_kilpakentta/files/scripts/arena/arena_loader.lua")
local zone = dofile_once("mods/noita_kilpakentta/files/scripts/arena/death_zone.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local death = dofile_once("mods/noita_kilpakentta/files/scripts/player/death.lua")
local loadout = dofile_once("mods/noita_kilpakentta/files/scripts/player/loadout.lua")
local world_mode = dofile_once("mods/noita_kilpakentta/files/scripts/world/world_mode.lua")
local lobby = dofile_once("mods/noita_kilpakentta/files/scripts/world/lobby.lua")
local orbs = dofile_once("mods/noita_kilpakentta/files/scripts/arena/orbs.lua")
local fountains = dofile_once("mods/noita_kilpakentta/files/scripts/arena/fountains.lua")
local transition = dofile_once("mods/noita_kilpakentta/files/scripts/ui/transition.lua")
local turrets = dofile_once("mods/noita_kilpakentta/files/scripts/match/turrets.lua")
local saws = dofile_once("mods/noita_kilpakentta/files/scripts/arena/saws.lua")
local anchors = dofile_once("mods/noita_kilpakentta/files/scripts/arena/anchors.lua")
local streams = dofile_once("mods/noita_kilpakentta/files/scripts/arena/streams.lua")
local seamines = dofile_once("mods/noita_kilpakentta/files/scripts/arena/seamines.lua")
local polymorph = dofile_once("mods/noita_kilpakentta/files/scripts/player/polymorph.lua")
local upgrades = dofile_once("mods/noita_kilpakentta/files/scripts/progression/upgrades.lua")
local kit = dofile_once("mods/noita_kilpakentta/files/scripts/player/kit.lua")   -- 0.3.20: flasks + drafted items
local divine = dofile_once("mods/noita_kilpakentta/files/scripts/perks/divine.lua")   -- 0.3.24: Divine Intervention
local grace = dofile_once("mods/noita_kilpakentta/files/scripts/player/grace.lua")

local C = {
	RESTAMPS = 3,         -- 0.3.10: clean-up stamps once the arena has loaded, before FIGHT! (see C.update)
	RESTAMP_EVERY = 20,   -- frames between them
	READY_TIMEOUT = 300,  -- frames: after this, FIGHT! as soon as there is floor under your spawn
	HARD_TIMEOUT = 1200,  -- frames: never hang a match - FIGHT! anyway (logged; should not happen)
	PLACE_TIMEOUT = 900,  -- frames: place the remaining decor/props anyway
	REPAIRS = 2,          -- 0.3.31: more stamps when the floor under your spawn is gone after the clean-up (C.update)
	RESCUE_FRAMES = 300,  -- 0.3.31: frames after FIGHT! in which a player stuck inside rock is freed (rescue)
	RESCUES = 3,          -- 0.3.31: at most this many per fight
	CLEAR_FILE = "mods/noita_kilpakentta/files/entities/nk_spawn_clear.xml",
	fight = nil,          -- { n, arena, ox, oy, spawn, t, solo, phase, start_frame, countdown_end, live_frame, sd_start, sd_end }
	dead = {},            -- peer -> true for this fight (from 'died' messages)
	result = nil, scores = nil,
	protect_ent = nil, spectating = false, flags_set = false,
	feed = {},            -- recent kill-feed lines { text, frame }
	-- 0.3.14 (CR-046): what has to wait until a polymorphed player is back in their own body (C.on_restored)
	pending_lobby = false, pending_start = nil,
}

-- 0.3.14: the local player is a creature right now (player/polymorph.lua): end it and run `what` when they are back
local function wait_for_body(what, why)
	local creature = putil.get_polymorphed()
	if not creature then return false end
	polymorph.end_now(creature, why)
	what()
	return true
end

function C.is_live(n)
	return C.fight ~= nil and C.fight.n == n and C.fight.phase == "live"
end

-- 0.3.12: no more clean-up stamps will paint over this arena (see C.update): they are all done and the last one has
-- had RESTAMP_EVERY frames to go in - or none were due (watching, arriving late, past the countdown)
function C.stamps_done(f, now)
	if f.watching or f.late or f.phase ~= "countdown" then return true end
	return (f.restamps or 0) >= C.RESTAMPS and now >= (f.next_restamp or 0)
end

-- 0.3.31 (user, 2026-12-07 playtest: "2 of us spawned inside terrain" - Mossy Grotto; one game's log: the floor under
-- its spawn was gone after the clean-up stamps, FIGHT! held 20 s, then "starting anyway"): a body at x, y overlaps solid
-- ground (rock, sand...) - two of three short rays through it (left, middle, right; the player's collision box spans
-- y -4.5..+2.1 around its origin) hit something
function C.embedded(x, y)
	local hits = 0
	for _, dx in ipairs({ -2, 0, 2 }) do
		if RaytraceSurfaces(x + dx, y - 4, x + dx, y + 1) then hits = hits + 1 end
	end
	return hits >= 2
end

-- why FIGHT! is still held - the log says which check fails
local function wait_report(f, now)
	local sx, sy = f.spawn[1], f.spawn[2]
	return string.format("ground loaded %s, floor under the spawn %s, spawn inside rock %s, fade %s, stamps %d + %d repair(s)",
		tostring(loader.is_ready(f.arena, f.ox, f.oy, sx, sy)), tostring(loader.ground_under(sx, sy)),
		tostring(C.embedded(sx, sy)), transition.can_go_live(now) and "done" or "running", f.restamps or 0, f.repairs or 0)
end

-- the first seconds after FIGHT!: a player inside rock is put back on their spawn (when it is clear) or freed where
-- they stand (a small pocket is eaten out around them; Entangled Worlds passes the hole on to the others)
local function rescue(player, f, now)
	if f.watching or death.eliminated or C.spectating or not putil.alive(player) or not f.live_frame then return end
	local since = now - f.live_frame
	if since > C.RESCUE_FRAMES or (f.rescues or 0) >= C.RESCUES or since % 10 ~= 0 then return end
	local x, y = EntityGetTransform(player)
	if not C.embedded(x, y) then return end
	f.rescues = (f.rescues or 0) + 1
	local sx, sy = f.spawn[1], f.spawn[2]
	local how
	if (math.abs(x - sx) > 3 or math.abs(y - sy) > 3) and not C.embedded(sx, sy) then
		putil.teleport(player, sx, sy)
		how = "put back on your spawn"
	else
		EntityLoad(C.CLEAR_FILE, x, y - 1)
		how = "the rock around you was cleared"
	end
	log.warn("fight %s: you were inside rock at %d,%d %.1f s after FIGHT! - %s (spawn %d,%d; %s)", f.n, x, y, since / 60,
		how, sx, sy, wait_report(f, now))
	GamePrint("You were stuck inside the rock - freed")
end

local function feed(text)
	table.insert(C.feed, { text = text, frame = GameGetFrameNum() })
	if #C.feed > 4 then table.remove(C.feed, 1) end
end
C.feed_line = feed   -- 0.3.31: other modules' lines (perks/custom_perks.lua: the creatures' clocks)

function C.leave_spectator(player)
	if C.spectating then GameSetCameraFree(false) end
	C.spectating = false
	putil.lock(player, false)
	putil.end_effect(C.protect_ent)
	C.protect_ent = nil
end

function C.enter_spectator(player)
	local f = C.fight
	putil.end_effect(C.protect_ent)
	C.protect_ent = putil.protect(player, 60 * 60 * 10)
	putil.lock(player, true)
	local x, y = loader.spectator_pos(f.arena, f.ox, f.oy)
	putil.teleport(player, x, y)
	C.spectating = true
	GameSetCameraFree(true)
end

-- opts (0.3.9, match/sync.lua): { late = true } - the host's fight is already live (or over): this game arrives to
-- watch. A player without a spawn in p.slots (not in the match yet) watches too, from the spectator gallery.
function C.on_fight_start(app, p, opts)
	if type(p) ~= "table" then return end
	if not world_mode.ok() then
		-- still checking: the host's state message brings us in once the check is done (match/sync.lua)
		if world_mode.state == "other" then
			log.screen("This game is not the arena world - it can't join fights (quit and start a NEW GAME)")
		end
		return
	end
	local arena = registry.get(p.arena)
	if not arena then
		log.screen("Arena '%s' is missing on this client - are all players on the same mod version?", p.arena)
		return
	end
	local player = putil.get_local_player()
	if not putil.alive(player) then
		wait_for_body(function() C.pending_start = { p = p, opts = opts } end, "a new fight starts")
		return
	end
	C.pending_start = nil
	local t = p.t or config.read_tuning()
	local now = GameGetFrameNum()
	local late = opts and opts.late
	local my_slot = p.slots and p.slots[app.net.my_peer_id()]
	transition.before_teleport("fight")              -- black from here until the arena has loaded (ui/transition.lua)
	anchors.sweep(p.n)                                -- stream anchors of earlier fights (a game quit mid-fight saves them)

	-- world: clear the slot, stamp a fresh copy (wild: the frame around generated terrain), lamps.
	-- Decor (vines) is placed once the area has streamed in - see C.update.
	-- Arriving late: the others are fighting in it already - no fresh copy over their dug terrain (Entangled Worlds
	-- brings this game the arena as it is now).
	if not late then
		loader.cleanup(arena, p.ox, p.oy)
		loader.stamp(arena, p.ox, p.oy)
	end
	orbs.start(arena, p.ox, p.oy) -- acid/lava orbs (if the arena has any) shatter when shot
	fountains.prepare(arena, p.ox, p.oy, t, app.net.LOCAL_ONLY_TAG, p.n)  -- heal fountains (if any) flow from FIGHT!
	turrets.prepare(arena, p.ox, p.oy, p.n, app.net.LOCAL_ONLY_TAG)  -- 0.3.12: this game's own copy of each turret
	saws.prepare(arena, p.ox, p.oy, p.n, app.net.LOCAL_ONLY_TAG)     -- 0.3.13: saw spawners (the host launches the discs)
	streams.prepare(arena, p.ox, p.oy, p.n)                          -- 0.3.14: liquid inflows (every game pours its own)
	seamines.prepare(arena, p.ox, p.oy, p.n, app.net.LOCAL_ONLY_TAG) -- 0.3.14: hanging sea mines (every game its own)
	if late then fountains.open(now + (t.fight_time_limit or 180) * 60, true) end
	-- arriving late: the others' games have been pouring since their FIGHT! and Entangled Worlds brings their liquid
	-- here - pouring our own from now on would only add a second flood
	if late then streams.stop() end
	-- the host's Arena lighting (0.3.17: it travels with the fight; a guest's own setting doesn't count)
	if (t.arena_lighting or config.setting("arena_lighting", "no_fog")) == "no_fog" then loader.place_lights(arena, p.ox, p.oy) end

	-- player: back from spectating, armed against real death, tuned, cleaned, placed, frozen for the countdown
	if death.eliminated or C.spectating then
		C.leave_spectator(player)
		death.revive(player)
	end
	-- no spawn in this fight (not in the match yet), or it is already over: watch it from the spectator gallery
	if my_slot == nil or (opts and opts.over) then
		local sx, sy = loader.spawn_world_pos(arena, p.ox, p.oy, 1)
		C.fight = {
			n = p.n, arena = arena, ox = p.ox, oy = p.oy, spawn = { sx, sy }, t = t, solo = p.solo, watching = true,
			phase = "countdown", start_frame = now, countdown_end = now + (t.countdown or 3) * 60,
			music = (type(p.music) == "table") and p.music or nil,                   -- 0.3.18: the host's songs
		}
		C.dead, C.result = {}, nil
		C.enter_spectator(player)
		-- 0.3.18: said on the HUD's second line (ui/hud.lua) - the game's big banner sat on top of the orb rows
		log.info("fight %s: %s - watching (no spawn for us)", p.n, arena.id)
		return
	end
	if app.mode ~= "ew" then death.arm(player) end
	GlobalsSetValue("nk_damage_mult", tostring(t.damage_multiplier or 1))
	putil.ensure_damage_hook(player)
	if arena.polymorph then
		-- 0.3.14 (CR-046): this arena's liquids polymorph (Flooding Grounds); everywhere else the protection stays
		putil.remove_polymorph_protection(player)
	else
		putil.ensure_polymorph_protection(player)
	end
	putil.cleanse(player)
	-- 0.3.17 (user: "a friend had an increase health perk ... it only lasted for one round"): full HP, but the max HP
	-- stays what it is - it used to be set back to the starting HP here, every fight, wiping Extra Health's bonus.
	-- Max HP is set at the match start (loadout.match_loadout); perks and Health upgrades add to it for the match.
	putil.heal_full(player)
	putil.set_levitation(player, (t.levitation_seconds or 3) + upgrades.flight_bonus())
	if t.refill_limited_uses ~= "never" then
		local n = loadout.refill_charges(player)
		if n > 0 then
			log.info("fight %s: %d limited-use spell(s) refilled", tostring(p.n), n)
			app.net.force_update_inventory()
		end
	end
	loadout.refill_mana(player)                         -- 0.3.11: every fight starts with full wands (the Reservoir)
	-- 0.3.20 (user: "you always get your water potion and a new random potion", and drafted items "back at the start of
	-- each round"): the item slots become the kit - a water flask, a random starting-list flask, the drafted items
	kit.give(app, player, t.fight_potions or "water_random", p.n)
	local idx = my_slot
	local sx, sy = loader.spawn_world_pos(arena, p.ox, p.oy, idx)
	putil.teleport(player, sx, sy)
	putil.lock(player, true)
	putil.end_effect(C.protect_ent)
	C.protect_ent = putil.protect(player, ((t.countdown or 3) + 20) * 60) -- removed at FIGHT

	C.fight = {
		n = p.n, arena = arena, ox = p.ox, oy = p.oy, spawn = { sx, sy }, t = t, solo = p.solo, late = late,
		phase = "countdown", start_frame = now, countdown_end = now + (t.countdown or 3) * 60,
		music = (type(p.music) == "table") and p.music or nil,                       -- 0.3.18: the host's songs
	}
	C.dead, C.result = {}, nil
	if not C.flags_set then
		-- keep PvP picks out of the player's permanent unlock progress (like Noita Arena)
		GameAddFlagRun("no_progress_flags_perk")
		GameAddFlagRun("no_progress_flags_action")
		GameAddFlagRun("no_progress_flags_animal")
		C.flags_set = true
	end
	-- 0.3.18 (user: "make sure UI pieces aren't overlapping"): no big "Fight N" banner - the HUD's top line already
	-- names the fight and the arena during the countdown, and the banner covered the orb rows under it
	log.info("fight %s: %s at %s,%s, spawn %s", p.n, arena.id, p.ox, p.oy, idx)
end

local function go_live(player)
	local f = C.fight
	local now = GameGetFrameNum()
	f.phase, f.live_frame = "live", now
	f.sd_start = now + (f.t.fight_time_limit or 180) * 60
	f.sd_end = f.sd_start + (f.t.sudden_death_close_time or 30) * 60
	loader.cleanup_loose(f.arena, f.ox, f.oy) -- creatures/loot that appeared during the countdown (keeps lamps + decor)
	if not f.watching then                    -- a watcher stays in the gallery, frozen and protected
		putil.lock(player, false)
		putil.end_effect(C.protect_ent)
		C.protect_ent = nil
	end
	fountains.open(f.sd_start, true)          -- runs dry when sudden death starts
	streams.open(now)                         -- inflows count their start from FIGHT! (in this game)
	-- 0.3.18: "FIGHT!" is the HUD's own banner (ui/hud.lua, from live_frame) under the orb rows, not the game's
	-- GamePrintImportant, which landed on top of them
end

function C.on_died_message(app, p, sender)
	if not C.fight or type(p) ~= "table" or p.n ~= C.fight.n then return end
	C.dead[sender] = true
	local who = app.net.peer_name(sender)
	feed(who .. ": " .. (p.desc or "eliminated"))
end

function C.on_fight_end(app, p)
	if not C.fight or type(p) ~= "table" or p.n ~= C.fight.n then return end
	C.fight.phase = "over"
	C.result, C.scores = p.desc, p.scores
	fountains.stop()
	turrets.kill_all()
	saws.stop()
	streams.stop()                        -- what has flowed stays; nothing more pours
	seamines.kill_all()                   -- quietly: no blast after the fight
	local player = putil.get_local_player()
	if not death.eliminated and putil.alive(player) then
		putil.end_effect(C.protect_ent)
		C.protect_ent = putil.protect(player, 60 * 60) -- safe until the next fight
		putil.ensure_polymorph_protection(player)
	end
	-- a creature at the end: back into your body (C.on_restored protects you then)
	if not putil.alive(player) then polymorph.end_now(nil, "the fight is over") end
	-- match fights: the orb board tells the result (ui/transition.lua); the HUD's top line shows it meanwhile
	if p.match then GamePrint(p.desc or "Fight over") else GamePrintImportant(p.desc or "Fight over", "") end
end

-- After a round / the match / a stopped session: out of the arena, healed and unlocked, into the waiting room.
-- (Arena world: the waiting room is the only floor there is. Normal world: it is built high in the sky on demand.)
function C.return_to_lobby(app)
	local player = putil.get_local_player()
	if not putil.alive(player) then
		-- 0.3.14: still a creature - back into the body first, then to the waiting room (C.on_restored)
		wait_for_body(function() C.pending_lobby = true end, "back to the waiting room")
		return
	end
	C.pending_lobby = false
	transition.before_teleport("lobby")              -- black until the waiting room has loaded
	if death.eliminated or C.spectating then
		C.leave_spectator(player)
		death.revive(player)
	end
	putil.lock(player, false)
	putil.end_effect(C.protect_ent)
	C.protect_ent = nil
	putil.heal_full(player)
	putil.ensure_polymorph_protection(player)
	-- 0.3.17 (user: "limited use spells refresh everytime you visit the lobby between rounds"): full again for the draft
	-- and the test window (they still refill at every fight start too)
	local refilled = loadout.refill_charges(player)
	if refilled > 0 then
		log.info("waiting room: %d limited-use spell(s) refilled", refilled)
		app.net.force_update_inventory()
	end
	C.fight, C.result = nil, nil
	orbs.stop()
	fountains.stop()
	turrets.kill_all()
	saws.stop()
	streams.stop()
	seamines.kill_all()
	lobby.stamp()                                     -- repair the room for the break
	lobby.send_player(player, app.my_slot and app.my_slot() or 1)
end

function C.on_stopped(app)
	local player = putil.get_local_player()
	if not putil.alive(player) and wait_for_body(function() C.pending_lobby = true end, "test fights stopped") then
		-- 0.3.14: a creature - the fight's things go now, the trip to the waiting room once they are back
		C.fight, C.result = nil, nil
		orbs.stop()
		fountains.stop()
		turrets.kill_all()
		saws.stop()
		streams.stop()
		seamines.kill_all()
		GamePrintImportant("Test fights stopped", "")
		return
	end
	if putil.alive(player) then
		putil.ensure_polymorph_protection(player)
		if death.eliminated or C.spectating then
			C.leave_spectator(player)
			death.revive(player)
		end
		putil.lock(player, false)
		putil.end_effect(C.protect_ent)
		C.protect_ent = nil
		-- standalone stays armed for the whole run (a death outside a fight is healed, never a Game Over)
		if app.mode == "ew" then death.disarm(player, true) end
	end
	C.fight, C.result = nil, nil
	orbs.stop()
	fountains.stop()
	turrets.kill_all()
	saws.stop()
	streams.stop()
	seamines.kill_all()
	-- arena world: back to the waiting room (it is the only floor there)
	if world_mode.is_arena() and putil.alive(player) then
		transition.before_teleport("lobby")
		lobby.send_player(player, app.my_slot and app.my_slot() or 1)
	end
	GamePrintImportant("Test fights stopped", "")
end

-- 0.3.14 (CR-046): the game gave the player back after a polymorph (app.lua, the frame they are back). Whatever waited
-- for their body runs now; otherwise put back what belongs to the moment.
function C.on_restored(app, player)
	putil.ensure_damage_hook(player)
	if app.mode ~= "ew" then death.arm(player) end
	if C.pending_start then
		local s = C.pending_start
		C.pending_start = nil
		C.on_fight_start(app, s.p, s.opts)
		return
	end
	if C.pending_lobby then
		C.return_to_lobby(app)
		return
	end
	local f = C.fight
	-- back after a killing blow (app.lua eliminates them right after this): they may stand in the liquid that turned them -
	-- they must not turn again on their way to the spectators
	local blow_pending = (tonumber(GlobalsGetValue("nk_lethal_n", "0")) or 0) > (app.lethal_seen or 0)
	if blow_pending or not (f and f.phase == "live" and f.arena and f.arena.polymorph) then
		putil.ensure_polymorph_protection(player)
	end
	if f and f.phase == "over" and not death.eliminated then
		putil.end_effect(C.protect_ent)
		C.protect_ent = putil.protect(player, 60 * 60)   -- safe until the next fight, as at the fight's end
	end
end

-- death.on_eliminated callback
function C.on_eliminated(app, killer, desc)
	local player = putil.get_local_player()
	if not C.fight or C.fight.phase == "over" or C.fight.watching then
		death.revive(player)
		log.info("death outside a live fight intercepted (%s) - healed", desc)
		GamePrint("Death intercepted (no fight running) - healed")
		return
	end
	-- spectator box FIRST: solo (standalone) the host handles the message inside send() - it can end the fight, the
	-- round (draft -> waiting room) or the match right there, which clears C.fight; sending first crashed
	-- enter_spectator with "attempt to index local 'f' (a nil value)" (0.3.4 log). Whatever comes back out of send()
	-- takes us out of the box again (return_to_lobby / the next fight_start leave the spectator mode).
	local n = C.fight.n
	-- 0.3.24: Divine Intervention - the holy bomb goes down where the player fell: before the trip to the spectators (the
	-- spot) and before "died" (the host must hold the fight's end for it before it hears of the death)
	log.guard("Divine Intervention", divine.drop, app, C.fight, player)
	C.enter_spectator(player)
	app.net.send(protocol.DIED, { n = n, killer = killer or false, desc = desc })
end

-- 0.3.24 Divine Intervention (protocol "divine" k="revive", from the host): a holy bomb took a life - its owner is back
-- in the fight. Their own game brings them back where they fell, with the host's share of their max HP (user: "50%
-- health") and the grace bubble; every other game takes them off its list of the fallen.
function C.on_revive(app, p)
	local f = C.fight
	if not f or type(p) ~= "table" or p.n ~= f.n or f.phase ~= "live" then return end
	C.dead[p.peer] = nil
	local me = app.net.my_peer_id()
	if p.peer ~= me then
		feed(app.net.peer_name(p.peer) .. ": rises again (Divine Intervention)")
		return
	end
	local player = putil.get_local_player()
	if not death.eliminated or not putil.alive(player) then
		log.warn("Divine Intervention: revive for a player who is not out of the fight (eliminated %s)", tostring(death.eliminated))
		return
	end
	C.leave_spectator(player)
	death.revive_partial(player, tonumber(p.hp) or 0.5)
	putil.cleanse(player)                               -- no fire or stains from before the fall
	putil.ensure_damage_hook(player)
	if app.mode ~= "ew" then death.arm(player) end
	if f.arena and f.arena.polymorph then putil.remove_polymorph_protection(player) else putil.ensure_polymorph_protection(player) end
	putil.set_levitation(player, (f.t.levitation_seconds or 3) + upgrades.flight_bonus())
	local x, y = tonumber(p.x), tonumber(p.y)
	if x and y then putil.teleport(player, x, y) end
	local now = GameGetFrameNum()
	grace.revive(app, f, now)                           -- 3 s without damage (shooting ends it)
	local hp, max_hp = putil.get_hp(player)
	log.info("Divine Intervention: back in fight %s at %s,%s with %.0f / %.0f HP", tostring(f.n), tostring(x), tostring(y),
		hp * 25, max_hp * 25)
	feed("You rise again (Divine Intervention)")
	GamePrintImportant("Divine Intervention", "Your holy bomb took a life - you rise again")
end

-- 0.3.20 (user, 2026-12-06 playtest: "If you were polymorphed and died then the camera will flicker like crazy"): the
-- free camera is claimed again EVERY frame while spectating. Dying as a creature runs through Entangled Worlds' own
-- polymorph-death code too (local_health end_poly_effect: GameSetCameraFree(true), then false one frame later) - that
-- late "false" landed after ours, the game's player camera came back, and it pulled the view to the spectator gallery
-- every frame while we set it on the fighter we watch: two positions, alternating. A second player body left behind
-- by that path would do the same; it is logged (once per fight) so a log shows it.
local function claim_camera(f)
	GameSetCameraFree(true)
	if not f.dup_checked then
		f.dup_checked = true
		local own = 0
		for _, e in ipairs(EntityGetWithTag("player_unit") or {}) do
			if not EntityHasTag(e, "ew_client") and not EntityHasTag(e, "ew_peer") then own = own + 1 end
		end
		if own > 1 then log.warn("spectating: %d player bodies of our own in the world (after a polymorph?)", own) end
	end
end

local function update_camera(app, f)
	claim_camera(f)
	local target = nil
	for _, peer in ipairs(app.net.roster()) do
		if peer ~= app.net.my_peer_id() and not C.dead[peer] then
			local e = app.net.peer_entity(peer)
			if e and EntityGetIsAlive(e) then target = e; break end
		end
	end
	if not target then
		for _, e in ipairs(EntityGetWithTag("nk_sparring") or {}) do target = e; break end
	end
	local x, y
	if target then
		x, y = EntityGetTransform(target)
	else
		x, y = f.ox + f.arena.width / 2, f.oy + f.arena.height / 2
	end
	GameSetCameraPos(x, y)
end

function C.update(app, player)
	local f = C.fight
	if not f or not putil.alive(player) then return end
	local now = GameGetFrameNum()
	-- decor and (host) props, each once the ground at its spot has streamed in (EW syncs the props to the others) -
	-- and only after the clean-up stamps (0.3.12, CR-044): a stamp paints every pixel of the arena again, the pixels
	-- of a prop's physics body included, and an explosive prop whose body is damaged like that goes off (propane
	-- tanks, crates, sea mines, acid mushrooms "exploding as soon as the map loads").
	if f.pending and #f.pending > 0 and C.stamps_done(f, now) then
		f.pending = loader.place_loaded(f.pending, f.ox, f.oy, now - f.start_frame > C.PLACE_TIMEOUT)
	end
	turrets.update(now, C.stamps_done(f, now) and f.decorated == true)   -- this game's copy, once its platform is in
	saws.update(now, app.net.is_host())                                   -- discs bounce at their own speed
	seamines.update(app, now, C.stamps_done(f, now) and f.decorated == true)   -- hung once the arena is in
	streams.update(now)                                                   -- pours from its start time after FIGHT!
	if f.phase == "countdown" then
		if not f.watching then putil.pin(player, f.spawn[1], f.spawn[2]) end
		-- ready = the ground around your spawn has loaded AND the floor under you is really there (never release a
		-- player over unloaded space: you would fall out of the arena)
		local ready = loader.is_ready(f.arena, f.ox, f.oy, f.spawn[1], f.spawn[2])
			and loader.ground_under(f.spawn[1], f.spawn[2])
		if ready and not f.decorated then
			f.decorated = true
			f.ready_frame = now
			loader.cleanup_loose(f.arena, f.ox, f.oy)    -- what the biome spawned while the area generated
			f.pending = loader.pending_placements(f.arena, app.net.is_host())
			log.info("fight %s: arena ready after %.1f s", f.n, (now - f.start_frame) / 60)
		end
		-- 0.3.10 clean-up stamps (user: "make sure arenas get cleaned up upon loading into them"): once the arena has
		-- loaded it is stamped again RESTAMPS times before FIGHT! - whatever was written over it meanwhile (Entangled
		-- Worlds relaying an older copy of these chunks) is put right before anyone can move. Not when arriving late
		-- or to watch: the others may be fighting in it already.
		local cleaned = f.watching or f.late or (f.restamps or 0) >= C.RESTAMPS
		if f.decorated and not cleaned and now >= (f.next_restamp or 0) then
			loader.restamp_terrain(f.arena, f.ox, f.oy)
			f.restamps = (f.restamps or 0) + 1
			f.next_restamp = now + C.RESTAMP_EVERY
			if f.restamps >= C.RESTAMPS then log.info("fight %s: arena cleaned up (%d stamps)", f.n, f.restamps) end
		end
		-- 0.3.31: the clean-up is done, the ground around the spawn is loaded - and yet no floor under it, or rock in it.
		-- Something was written over the arena after its stamps (Entangled Worlds relaying an older copy of these chunks):
		-- stamp it again, a couple of times at most, before anyone can move.
		local sx, sy = f.spawn[1], f.spawn[2]
		if f.decorated and cleaned and not f.watching and not f.late and (f.repairs or 0) < C.REPAIRS
			and now >= (f.next_restamp or 0) and loader.is_ready(f.arena, f.ox, f.oy, sx, sy)
			and (not loader.ground_under(sx, sy) or C.embedded(sx, sy)) then
			log.warn("fight %s: the arena changed under your spawn after it was cleaned up - stamping it again (%s)", f.n,
				wait_report(f, now))
			loader.restamp_terrain(f.arena, f.ox, f.oy)
			f.repairs = (f.repairs or 0) + 1
			f.next_restamp = now + C.RESTAMP_EVERY
		end
		if now >= f.countdown_end then
			if ready and cleaned and transition.can_go_live(now) then  -- shown for a moment after the fade-in
				go_live(player)
			elseif now - f.start_frame > C.HARD_TIMEOUT then
				log.warn("fight %s: FIGHT! held %d s - starting anyway (%s)", f.n, C.HARD_TIMEOUT / 60, wait_report(f, now))
				go_live(player)
			elseif now - f.start_frame > C.READY_TIMEOUT and not f.waiting_note then
				f.waiting_note = true
				GamePrint("Waiting for the arena to load...")
				log.warn("fight %s: FIGHT! still held after %d s (%s)", f.n, C.READY_TIMEOUT / 60, wait_report(f, now))
			end
		end
	elseif f.phase == "live" then
		if not death.eliminated and not f.watching then
			zone.update(player, f, now, f.t.zone_dps)
			rescue(player, f, now)                         -- 0.3.31: stuck inside rock in the first seconds
		end
	end
	if C.spectating then
		local x, y = loader.spectator_pos(f.arena, f.ox, f.oy)
		putil.pin(player, x, y)
		update_camera(app, f)
	end
end

return C
