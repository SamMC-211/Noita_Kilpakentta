-- Polymorph in fights (0.3.14, CR-046: Flooding Grounds' chaotic polymorphine; user choices 2026-12-05: "chaotic: a
-- random creature", "the game's full list"). Everywhere else players keep their permanent polymorph protection
-- (GAME_DESIGN 7.5) and the polymorph spells stay banned; an arena with `polymorph = true` lifts the protection for its
-- fights (match/fight_client.lua). The polymorph itself is the game's:
--   * touching the liquid turns the player into a random creature until 10 s after the last touch. The game keeps the
--     player inside the polymorph effect meanwhile and tags the creature polymorphed_player; Entangled Worlds shows
--     the creature to the others and sends its attacks (its own polymorph sync);
--   * while polymorphed, the creature is "you" for the fight: our lethal guard (player/damage_hook.lua) goes on it,
--     and so does the "never die at 0 HP" flag; the zone (out of bounds, sudden death) hurts it like a player;
--   * a killing blow on the creature: the polymorph is ended at once (the game restores the player), and the next frame
--     the normal elimination runs on the player, with the blow's kill credit (app.lua keeps the blow pending);
--   * at the fight's end - and whenever no fight on such an arena is live - a polymorph is ended at once: the player
--     must be back for the waiting room, the draft and the next fight.
-- Ending it uses the game's own way out: the effect's timer is set to its last frame, so the game restores the player
-- exactly as when it runs out (no entity is rebuilt by hand).
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")

-- 0.3.20: two more polymorphs may stay outside a polymorph arena -
--   * Monstrous Return (perks/custom_perks.lua): the creature a player came back as stays until it dies (comeback_n =
--     the fight it belongs to; it ends with that fight, like any other);
--   * the creature preview of the pool editor (waiting room, the normal polymorph time - preview_until).
local P = {
	creature = nil,       -- the local player's creature while polymorphed
	since = nil,          -- frame it appeared
	ending = nil,         -- frame we asked the game to end it (nil = not asked)
	count = 0,            -- polymorphs this session (dev panel)
	why = "",
	comeback_n = nil,     -- 0.3.20: the fight in which this game's player came back as a creature
	preview_until = nil,  -- 0.3.20: a creature preview may last until this frame (waiting room)
}
P.EFFECTS = { POLYMORPH = true, POLYMORPH_RANDOM = true, POLYMORPH_UNSTABLE = true }
P.RETRY = 20                  -- frames: asked to end but still a creature -> ask again (and log)
P.KEEP_FRAMES = 300           -- 0.3.26: a Monstrous Return creature's polymorph (Try's 600-frame file) is topped up to
                              -- 600 whenever it falls below this - it lasts until the creature dies

-- 0.3.23 (user: "if a creature should be able to fly then when a player is polymorphed into that creature they should
-- also be able to fly"; "Flyers couldn't fly, Too slow or too fast"): a creature moves with its own AI values - a
-- wizard runs at 18 px/s (the player 154), falls with gravity 600 (350), a robot turns on the spot (accel 4, the
-- player 0.15). So once per creature, every polymorph (the Try button, Monstrous Return, Flooding Grounds):
--   * it gets the player's own movement (P.MOVE_PLAIN / P.MOVE_META), read off the player's body while it was last
--     theirs - the speed upgrades come along; the game's player values if nothing was read yet;
--   * a creature that flies (P.flies) flies freely: no flight meter (topped up every frame);
--   * any other gets the player's levitation (its time, recharge in the air and on the ground; the user's choice
--     "Normal 3 s levitation").
-- The log line "polymorph: you are X - flies freely / walks (...)" reads the values back off the creature.
P.MOVE_PLAIN = { "pixel_gravity", "accel_x", "accel_x_air", "jump_velocity_x", "jump_velocity_y", "fly_speed_mult",
	"fly_speed_change_spd", "fly_smooth_y" }
-- LensValue<float> fields: the Meta Custom calls, as the game's own Leggy Feet perk does (progression/upgrades.lua)
P.MOVE_META = { "run_velocity", "velocity_min_x", "velocity_max_x", "velocity_min_y", "velocity_max_y",
	"fly_velocity_x", "fly_speed_max_up", "fly_speed_max_down" }
P.FLY_DATA = { "fly_time_max", "fly_recharge_spd", "fly_recharge_spd_ground", "flying_in_air_wait_frames",
	"flying_recharge_removal_frames" }
-- data/entities/player_base.xml (accel_x_air: the component's default, the player file doesn't set it)
P.PLAYER = { pixel_gravity = 350, accel_x = 0.15, accel_x_air = 0.1, jump_velocity_x = 56, jump_velocity_y = -95,
	fly_speed_mult = 20, fly_speed_change_spd = 0.25, fly_smooth_y = false, run_velocity = 154, velocity_min_x = -57,
	velocity_max_x = 57, velocity_min_y = -200, velocity_max_y = 350, fly_velocity_x = 52, fly_speed_max_up = 95,
	fly_speed_max_down = 85, fly_time_max = 3, fly_recharge_spd = 0.4, fly_recharge_spd_ground = 6,
	flying_in_air_wait_frames = 38, flying_recharge_removal_frames = 8 }
P.FREE_FLIGHT = 1000          -- seconds of flight a flying creature has (kept full)
P.REMEMBER_EVERY = 15         -- frames between reads of the player's own movement
P.move = nil                  -- the player's movement as last read (P.remember)
P.flying = nil                -- the local creature flies freely
P.move_line = ""              -- for the dev panel

local function poly_effects(creature)
	local out = {}
	for _, child in ipairs(EntityGetAllChildren(creature) or {}) do
		for _, c in ipairs(EntityGetComponentIncludingDisabled(child, "GameEffectComponent") or {}) do
			if P.EFFECTS[ComponentGetValue2(c, "effect")] then table.insert(out, { comp = c, entity = child }) end
		end
	end
	return out
end

-- ------------------------------------------------------------------------------------------ movement (0.3.23)
local function read_field(comp, name, meta)
	if meta then return tonumber(ComponentGetMetaCustom(comp, name)) end
	return ComponentGetValue2(comp, name)
end

local function write_field(comp, name, v, meta)
	if v == nil then return end
	if meta then ComponentSetMetaCustom(comp, name, v) else ComponentSetValue2(comp, name, v) end
end

-- the player's own movement, read off their body (app.lua: every P.REMEMBER_EVERY frames while it is theirs)
function P.remember(player, now)
	if now and P.move and now % P.REMEMBER_EVERY ~= 0 then return end
	local cp = putil.comp(player, "CharacterPlatformingComponent")
	local cd = putil.comp(player, "CharacterDataComponent")
	if not cp or not cd then return end
	local m = {}
	for _, k in ipairs(P.MOVE_PLAIN) do m[k] = read_field(cp, k, false) end
	for _, k in ipairs(P.MOVE_META) do m[k] = read_field(cp, k, true) end
	for _, k in ipairs(P.FLY_DATA) do m[k] = ComponentGetValue2(cd, k) end
	P.move = m
end

-- the creature catalog's word on flying (tools/data/build_catalogs.py: its AnimalAIComponent can_fly), by entity file
local catalog_fl = nil
local function catalog_flies(file)
	if not catalog_fl then
		catalog_fl = {}
		local cat = dofile_once("mods/noita_kilpakentta/files/data/creature_catalog.lua")
		for _, c in pairs((cat and cat.creatures) or {}) do
			if c.f then catalog_fl[c.f] = c.fl end
		end
	end
	return catalog_fl[file or ""]
end

-- does this creature fly? Its own AnimalAIComponent can_fly as the game built it ("If 1, we can fly"); a creature
-- without one: the catalog, then the "flying" tag. Returns flies, where the answer came from.
function P.flies(creature)
	local ai = EntityGetFirstComponentIncludingDisabled(creature, "AnimalAIComponent")
	local by_ai = nil
	if ai then by_ai = ComponentGetValue2(ai, "can_fly") == true end
	local by_catalog = catalog_flies(EntityGetFilename(creature))
	if by_ai ~= nil and by_catalog ~= nil and by_ai ~= by_catalog then
		log.warn("polymorph: %s - its AI says %s, the creature catalog %s (rebuild the catalogs?)",
			EntityGetFilename(creature), by_ai and "flies" or "walks", by_catalog and "flies" or "walks")
	end
	if by_ai ~= nil then return by_ai, "its AI" end
	if by_catalog ~= nil then return by_catalog, "catalog" end
	return EntityHasTag(creature, "flying"), "tag"
end

-- once per creature: the player's movement, and free flight or the player's levitation
function P.setup_movement(creature)
	local m = P.move or P.PLAYER
	local cp = putil.comp(creature, "CharacterPlatformingComponent")
	local cd = putil.comp(creature, "CharacterDataComponent")
	local flies, source = P.flies(creature)
	P.flying = flies and cd ~= nil
	if cp then
		for _, k in ipairs(P.MOVE_PLAIN) do write_field(cp, k, m[k], false) end
		for _, k in ipairs(P.MOVE_META) do write_field(cp, k, m[k], true) end
	end
	if cd then
		for _, k in ipairs(P.FLY_DATA) do
			if m[k] ~= nil then ComponentSetValue2(cd, k, m[k]) end
		end
		if flies then
			ComponentSetValue2(cd, "flying_needs_recharge", false)
			ComponentSetValue2(cd, "fly_time_max", P.FREE_FLIGHT)
			ComponentSetValue2(cd, "mFlyingTimeLeft", P.FREE_FLIGHT)
		else
			ComponentSetValue2(cd, "flying_needs_recharge", true)
			ComponentSetValue2(cd, "mFlyingTimeLeft", m.fly_time_max or P.PLAYER.fly_time_max)
		end
	end
	-- read back what the creature has now
	local name = EntityGetName(creature) ~= "" and EntityGetName(creature) or EntityGetFilename(creature)
	if not cp or not cd then
		P.move_line = string.format("%s: moves its own way (no %s)", name, cp and "CharacterDataComponent" or "CharacterPlatformingComponent")
		log.warn("polymorph: you are %s - it has no %s, so it moves its own way", name,
			cp and "CharacterDataComponent" or "CharacterPlatformingComponent")
		return
	end
	P.move_line = string.format("%s (%s): run %.0f, max x %.0f, gravity %.0f, %s %.1f s",
		flies and "flies" or "walks", source, read_field(cp, "run_velocity", true) or -1,
		read_field(cp, "velocity_max_x", true) or -1, ComponentGetValue2(cp, "pixel_gravity") or -1,
		ComponentGetValue2(cd, "flying_needs_recharge") and "levitation" or "flight",
		ComponentGetValue2(cd, "fly_time_max") or -1)
	log.info("polymorph: you are %s - %s%s", name, P.move_line, P.move and "" or " (the game's player values)")
end

-- end the polymorph now (the game restores the player on its next frame). why = for the log.
function P.end_now(creature, why, now)
	creature = creature or putil.get_polymorphed()
	if not creature then return false end
	now = now or GameGetFrameNum()
	if P.ending and now - P.ending < P.RETRY then return true end
	local list = poly_effects(creature)
	for _, e in ipairs(list) do ComponentSetValue2(e.comp, "frames", 1) end
	if P.ending then
		log.warn("polymorph: still a creature %d frames after ending it (%s) - asking again", now - P.ending, why or "?")
	else
		log.info("polymorph: ending it (%s)", why or "?")
	end
	P.ending, P.why = now, why or ""
	return #list > 0
end

-- every frame while the local player is a creature. fight = match/fight_client's fight (or nil); lethal = a killing
-- blow is waiting to be handled (Globals nk_lethal_n ahead of what app.lua has seen); eliminated = death.eliminated
function P.update(creature, now, fight, lethal, eliminated)
	if creature ~= P.creature then
		P.creature, P.since, P.ending = creature, now, nil
		P.count = P.count + 1
		log.guard("polymorph movement", P.setup_movement, creature)   -- 0.3.23 (logs "you are X - flies / walks")
	end
	if P.flying then   -- 0.3.23: a flying creature's flight never runs out
		local cd = putil.comp(creature, "CharacterDataComponent")
		if cd and ComponentGetValue2(cd, "mFlyingTimeLeft") < P.FREE_FLIGHT / 2 then
			ComponentSetValue2(cd, "mFlyingTimeLeft", P.FREE_FLIGHT)
		end
	end
	-- the creature is "you": our lethal guard, never dying at 0 HP (Entangled Worlds sets that too)
	putil.ensure_damage_hook(creature)
	local dm = putil.comp(creature, "DamageModelComponent")
	if dm and not ComponentGetValue2(dm, "wait_for_kill_flag_on_death") then
		ComponentSetValue2(dm, "wait_for_kill_flag_on_death", true)
	end
	local live = fight ~= nil and fight.phase == "live" and fight.arena ~= nil
		and (fight.arena.polymorph == true or P.comeback_n == fight.n)
	if not fight and P.preview_until and now < P.preview_until then live = true end   -- 0.3.20: the preview
	if lethal then
		P.end_now(creature, "killing blow", now)
	elseif eliminated then
		P.end_now(creature, "eliminated", now)
	elseif not live then
		P.end_now(creature, "no polymorph fight running", now)
	elseif fight and P.comeback_n == fight.n and not P.ending and now % 30 == 0 then
		-- 0.3.26 (custom_perks.lua try_comeback): Monstrous Return uses the Try button's 600-frame polymorph file now -
		-- kept topped up, so the creature still lasts until it dies (or the fight ends)
		for _, e in ipairs(poly_effects(creature)) do
			if (ComponentGetValue2(e.comp, "frames") or 0) < P.KEEP_FRAMES then
				ComponentSetValue2(e.comp, "frames", 2 * P.KEEP_FRAMES)
			end
		end
	end
end

-- the player is back (the frame after being a creature)
function P.restored(now)
	if P.creature then
		log.info("polymorph: back in your own body after %.1f s%s", (now - (P.since or now)) / 60,
			P.ending and (" (" .. P.why .. ")") or "")
	end
	P.creature, P.since, P.ending = nil, nil, nil
	P.preview_until = nil
	P.flying = nil
end

-- for the dev panel
function P.status()
	if P.creature then
		return string.format("polymorph: %s%s", P.move_line ~= "" and P.move_line or EntityGetName(P.creature),
			P.ending and " (ending)" or "")
	end
	if P.count > 0 then return string.format("polymorph: %d time(s) this session", P.count) end
	return nil
end

return P
