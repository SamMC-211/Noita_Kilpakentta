-- The upgrade pick of the progression phase (0.3.17; it was the "wand-stat card"): wand upgrades, which change every
-- wand you carry, and player upgrades (user 2026-12-06: "Add the following additional options for the upgrade phase
-- ... health (75 per upgrade), movement speed, fly speed, flight capacity, lower shield cooldown (by .75 seconds),
-- raise shield duration (by .3 seconds) ... these should stack as well make sure they do").
--   * Every upgrade can be picked again in a later round and adds up (an offer never shows the same one twice).
--   * Wand upgrades live on the wands (loadout.apply_card): Entangled Worlds syncs the wands, so the shots are the same
--     in every game.
--   * Player upgrades change your own player: max HP, walking and levitation speed (CharacterPlatformingComponent),
--     levitation time (CharacterDataComponent) - each game runs its own player, EW shows the others where they are -
--     and the shield (player/shield.lua reads the counts; the shield message tells the others how long it is up).
--   * How many of each you have: Globals nk_up_<ID> in this game (kept for the whole match; a new game clears them,
--     player/reset.lua).
-- Sizes per pick (user's answer 2026-12-06: "Medium"): STEP below.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local loadout = dofile_once("mods/noita_kilpakentta/files/scripts/player/loadout.lua")

local M = {}

M.STEP = {
	HEALTH = 75,             -- displayed max HP per pick (user)
	MOVE_SPEED = 0.15,       -- +15% of the vanilla walking speed per pick
	FLY_SPEED = 0.20,        -- +20% of the vanilla levitation speed per pick
	FLIGHT = 1.0,            -- +1 s of levitation per pick (vanilla 3 s)
	SHIELD_COOLDOWN = 0.75,  -- s off the shield cooldown with the FIRST pick (user); later picks take off less (below)
	SHIELD_DURATION = 0.6,   -- s more shield per pick (user 0.3.18: 0.3 -> 0.6)
}
-- 0.3.18 (user: "the cooldown lowering upgrades presented when drafting should get weaker with each cooldown upgrade the
-- player already has"): pick k takes off 0.75 s * (2/3)^(k-1) - 0.75, 0.50, 0.33, 0.22 s ...
M.SHIELD_DECAY = 2 / 3
-- The shield always drops for at least this long between blocks (or for the host's own base gap, if that is shorter):
-- cooldown picks stop there, and Duration picks lengthen the cooldown instead of making the shield permanent
-- (0.3.18: with 0.75 s + 0.6 s per pick and a 3 s cooldown, 4 Duration picks would otherwise never let it drop).
-- 0.5 s keeps the shrinking cooldown picks worth taking: 3.00 -> 2.25 -> 1.75 -> 1.42 -> 1.25 s at the base up time.
M.SHIELD_GAP = 0.5
M.MIN_GAIN = 0.1             -- a cooldown pick that would take off less than this is not offered
-- 0.3.20 (user: "Tell me where I can manually adjust these values so I don't have to prompt you"): the four shield
-- numbers above are the defaults of host settings (Mod Settings > Shield (block)) that travel in the match tuning t:
-- t.shield_up_step (s per Duration pick), t.shield_cd_step (s off with the first Cooldown pick), t.shield_cd_decay
-- (each later pick takes off this share of the one before), t.shield_gap (the shortest drop between blocks).
local function steps(t)
	t = t or {}
	return t.shield_up_step or M.STEP.SHIELD_DURATION, t.shield_cd_step or M.STEP.SHIELD_COOLDOWN,
		t.shield_cd_decay or M.SHIELD_DECAY, t.shield_gap or M.SHIELD_GAP
end

-- the game's own values (data/entities/player_base.xml, Noita build of 2025-01-25): a new game puts them back
M.VANILLA_MOVE = { run_velocity = 154, velocity_min_x = -57, velocity_max_x = 57 }
M.VANILLA_FLY = { fly_velocity_x = 52, fly_speed_max_up = 95, fly_speed_mult = 20 }
-- LensValue<float> fields of CharacterPlatformingComponent (tools_modding/component_documentation.txt): read and
-- written with the Meta Custom calls, as the game's own Leggy Feet perk does. fly_speed_mult is a plain float.
local META = { run_velocity = true, velocity_min_x = true, velocity_max_x = true, fly_velocity_x = true,
	fly_speed_max_up = true }

local function get_field(comp, name)
	if META[name] then return tonumber(ComponentGetMetaCustom(comp, name)) end
	return ComponentGetValue2(comp, name)
end

local function set_field(comp, name, v)
	if META[name] then ComponentSetMetaCustom(comp, name, v) else ComponentSetValue2(comp, name, v) end
end

local STAT = "data/ui_gfx/inventory/icon_%s.png"   -- the game's wand-tooltip icons (7x7), drawn by path

M.LIST = {
	-- wand upgrades: every wand you carry (0.3.11)
	{ id = "CAPACITY", kind = "wand", name = "+1 capacity", desc = "All your wands: one more spell slot each.",
	  icon = string.format(STAT, "gun_capacity"), icon_scale = 4, default_on = true },
	{ id = "CAST_DELAY", kind = "wand", name = "-4 cast delay", desc = "All your wands: cast 4 frames faster.",
	  icon = string.format(STAT, "fire_rate_wait"), icon_scale = 4, default_on = true },
	{ id = "RECHARGE", kind = "wand", name = "-6 recharge", desc = "All your wands: recharge 6 frames faster.",
	  icon = string.format(STAT, "gun_reload_time"), icon_scale = 4, default_on = true },
	{ id = "MANA_MAX", kind = "wand", name = "+60 max mana", desc = "All your wands: 60 more mana each.",
	  icon = string.format(STAT, "mana_max"), icon_scale = 4, default_on = true },
	{ id = "MANA_CHARGE", kind = "wand", name = "+30 mana charge", desc = "All your wands: 30 more mana per second each.",
	  icon = string.format(STAT, "mana_charge_speed"), icon_scale = 4, default_on = true },
	{ id = "SPREAD", kind = "wand", name = "-4 spread", desc = "All your wands: 4 degrees more accurate.",
	  icon = string.format(STAT, "spread_degrees"), icon_scale = 4, default_on = false,
	  why = "out of the default pool (user 2026-12-06) - switch it on here" },
	{ id = "SPEED", kind = "wand", name = "+20% speed", desc = "All your wands: projectiles fly 20% faster.",
	  icon = string.format(STAT, "speed_multiplier"), icon_scale = 4, default_on = true },
	-- player upgrades (0.3.17): stack, kept for the whole match
	{ id = "HEALTH", kind = "player", name = "+75 max HP", desc = "75 more max HP (and 75 HP now).",
	  icon = "data/ui_gfx/hud/health.png", icon_scale = 4, default_on = true },
	{ id = "MOVE_SPEED", kind = "player", name = "+15% move speed", desc = "Walk and run 15% faster (of the normal speed).",
	  icon = "data/ui_gfx/perk_icons/movement_faster.png", icon_scale = 2, default_on = true },
	{ id = "FLY_SPEED", kind = "player", name = "+20% fly speed", desc = "Levitate 20% faster, up and sideways (of the normal speed).",
	  icon = "data/ui_gfx/perk_icons/faster_levitation.png", icon_scale = 2, default_on = true },
	{ id = "FLIGHT", kind = "player", name = "+1 s levitation", desc = "One more second of levitation before it runs out.",
	  icon = "data/ui_gfx/hud/jetpack.png", icon_scale = 4, default_on = true },
	{ id = "SHIELD_COOLDOWN", kind = "player", name = "Shorter shield cooldown",
	  desc = "Block again sooner; each later pick takes off less (Mod Settings > Shield (block)).",
	  icon = "data/ui_gfx/hud/reload.png", icon_scale = 4, default_on = true },
	{ id = "SHIELD_DURATION", kind = "player", name = "Longer shield", desc = "Your shield stays up longer per block (Mod Settings > Shield (block)).",
	  icon = "data/ui_gfx/perk_icons/shield.png", icon_scale = 2, default_on = true },
}
M.BY_ID = {}
for i, u in ipairs(M.LIST) do
	u.order = i
	M.BY_ID[u.id] = u
end

-- ------------------------------------------------------------------------------------------- counts (this game)
local function key(id) return "nk_up_" .. id end

function M.count(id)
	return tonumber(GlobalsGetValue(key(id), "0")) or 0
end

local function set_count(id, n)
	GlobalsSetValue(key(id), tostring(n))
end

-- "HEALTH x2, FLIGHT x1" (dev panel, logs)
function M.summary()
	local parts = {}
	for _, u in ipairs(M.LIST) do
		local n = u.kind == "player" and M.count(u.id) or 0
		if n > 0 then table.insert(parts, string.format("%s x%d", u.id, n)) end
	end
	return (#parts > 0) and table.concat(parts, ", ") or "none"
end

-- ------------------------------------------------------------------------------------------- derived values
function M.flight_bonus()
	return M.count("FLIGHT") * M.STEP.FLIGHT
end

-- seconds that n cooldown picks take off together (each one `decay` of the one before; t = the match tuning)
function M.cooldown_cut(n, t)
	if n <= 0 then return 0 end
	local _, first, d = steps(t)
	if d >= 0.9999 then return first * n end
	return first * (1 - d ^ n) / (1 - d)
end

-- The shield for this game's player: seconds up per block, seconds from one block to the next (the cooldown counts
-- from raising it). The host's settings are the base. The gap between blocks never drops below the shortest gap - or
-- below the host's own base gap, when the host's settings already make it shorter.
local function shield_for(window, cooldown, n_dur, n_cd, t)
	local up_step, _, _, min_gap = steps(t)
	local w = window + n_dur * up_step
	local gap = math.min(min_gap, cooldown - window)
	local cd = math.max(cooldown - M.cooldown_cut(n_cd, t), w + gap)
	return w, math.max(cd, w)
end

local function base_times(t)
	t = t or {}
	return t.shield_window or 0.5, t.shield_cooldown or 3
end

-- t (0.3.20): the match tuning, for the host's step sizes
function M.shield_times(window, cooldown, t)
	return shield_for(window or 0.5, cooldown or 3, M.count("SHIELD_DURATION"), M.count("SHIELD_COOLDOWN"), t)
end

-- the shield now and after one more pick of `id` (t = the match tuning): w1, c1, w2, c2
local function shield_before_after(id, t)
	local window, cooldown = base_times(t)
	local nd, nc = M.count("SHIELD_DURATION"), M.count("SHIELD_COOLDOWN")
	local w1, c1 = shield_for(window, cooldown, nd, nc, t)
	local w2, c2 = shield_for(window, cooldown, nd + (id == "SHIELD_DURATION" and 1 or 0),
		nc + (id == "SHIELD_COOLDOWN" and 1 or 0), t)
	return w1, c1, w2, c2
end

-- false when one more pick would hardly change anything for this game's player (the shield cooldown at its floor,
-- less than MIN_GAIN to take off): such an upgrade is not offered (progression/offers.lua)
function M.useful(id, t)
	if id ~= "SHIELD_COOLDOWN" then return true end
	local _, c1, _, c2 = shield_before_after(id, t)
	return c1 - c2 >= M.MIN_GAIN - 0.0001
end

-- the offer's title for this game's player: the cooldown pick says what it really takes off now
function M.title(id, t)
	local u = M.BY_ID[id]
	if not u then return id end
	if id == "SHIELD_COOLDOWN" then
		local _, c1, _, c2 = shield_before_after(id, t)
		return string.format("-%.2f s shield cooldown", math.max(0, c1 - c2))
	elseif id == "SHIELD_DURATION" then        -- 0.3.20: the host's step (Mod Settings > Shield (block))
		local w1, _, w2 = shield_before_after(id, t)
		local s = string.format("%.2f", w2 - w1):gsub("0+$", ""):gsub("%.$", "")
		return "+" .. s .. " s shield"
	end
	return u.name
end

-- ------------------------------------------------------------------------------------------- applying a pick
local function platforming(player)
	return putil.comp(player, "CharacterPlatformingComponent")
end

-- scale fields so the upgrade's share goes from (1 + step*n) to (1 + step*(n+1)) of the normal value; whatever else
-- multiplies them (a perk) stays as it is
local function rescale(comp, fields, step, n)
	local f = (1 + step * (n + 1)) / (1 + step * n)
	for name in pairs(fields) do
		local v = get_field(comp, name)
		if type(v) == "number" then set_field(comp, name, v * f) end
	end
end

-- one pick of upgrade `id` for this game's player. Returns true when it took.
function M.apply(app, player, id)
	local u = M.BY_ID[id]
	if not u or not putil.alive(player) then return false end
	if u.kind == "wand" then
		local n = loadout.apply_card(player, id)
		if app and app.net then app.net.force_update_inventory() end
		return n > 0
	end
	local n = M.count(id)
	if id == "HEALTH" then
		local dm = putil.comp(player, "DamageModelComponent")
		if not dm then return false end
		local add = M.STEP.HEALTH / 25
		local max_hp = ComponentGetValue2(dm, "max_hp") + add
		local cap = ComponentGetValue2(dm, "max_hp_cap")
		if cap > 0 and max_hp > cap then max_hp = cap end         -- Glass Cannon caps max HP, as in the game
		ComponentSetValue2(dm, "max_hp", max_hp)
		ComponentSetValue2(dm, "hp", math.min(max_hp, ComponentGetValue2(dm, "hp") + add))
	elseif id == "MOVE_SPEED" or id == "FLY_SPEED" then
		local pc = platforming(player)
		if not pc then return false end
		rescale(pc, id == "MOVE_SPEED" and M.VANILLA_MOVE or M.VANILLA_FLY, M.STEP[id], n)
	elseif id == "FLIGHT" then
		local cd = putil.comp(player, "CharacterDataComponent")
		if cd then
			ComponentSetValue2(cd, "fly_time_max", ComponentGetValue2(cd, "fly_time_max") + M.STEP.FLIGHT)
			ComponentSetValue2(cd, "mFlyingTimeLeft", ComponentGetValue2(cd, "mFlyingTimeLeft") + M.STEP.FLIGHT)
		end
	end
	-- SHIELD_*: only the count (player/shield.lua reads it at every block)
	set_count(id, n + 1)
	log.info("upgrade %s: now x%d", id, n + 1)
	return true
end

-- ------------------------------------------------------------------------------------------- offer text
-- The text of an offer: player upgrades show the real numbers before -> after for this player (GAME_DESIGN §6.3).
-- t = the match tuning (shield base values).
function M.describe(id, player, t)
	local u = M.BY_ID[id]
	if not u then return "" end
	if u.kind ~= "player" then return u.desc end
	local n = M.count(id)
	local s = M.STEP[id]
	local line
	if id == "HEALTH" then
		local _, max_hp = putil.get_hp(player)
		local now = math.floor(max_hp * 25 + 0.5)
		line = string.format("Max HP %d -> %d", now, now + s)
	elseif id == "MOVE_SPEED" or id == "FLY_SPEED" then
		line = string.format("%s +%d%% -> +%d%% (of normal)", id == "MOVE_SPEED" and "Speed" or "Levitation speed",
			math.floor(n * s * 100 + 0.5), math.floor((n + 1) * s * 100 + 0.5))
	elseif id == "FLIGHT" then
		local base = (t and t.levitation_seconds) or 3
		line = string.format("Levitation %.1f s -> %.1f s", base + n * s, base + (n + 1) * s)
	else
		local w1, c1, w2, c2 = shield_before_after(id, t)
		if id == "SHIELD_DURATION" then
			line = string.format("Shield up %.2f s -> %.2f s", w1, w2)
			-- the shield must still drop for a moment between blocks: past that point the cooldown grows with it
			if c2 > c1 + 0.005 then line = line .. string.format("\nCooldown %.2f s -> %.2f s (it always drops for a moment)", c1, c2) end
		else
			line = string.format("Shield cooldown %.2f s -> %.2f s", c1, c2)
			if c2 >= c1 - 0.005 then line = line .. " (already as low as it goes)" end
		end
	end
	return u.desc .. "\n" .. line .. ((n > 0) and string.format("\nYou have %d.", n) or "")
end

-- ------------------------------------------------------------------------------------------- new game
-- Every player upgrade gone: counts to 0, walking and levitation speed back to the game's own values. Max HP and the
-- levitation time are set by the match loadout right after (loadout.match_loadout).
function M.reset(player)
	for _, u in ipairs(M.LIST) do
		if u.kind == "player" then set_count(u.id, 0) end
	end
	local pc = platforming(player)
	if pc then
		for name, v in pairs(M.VANILLA_MOVE) do set_field(pc, name, v) end
		for name, v in pairs(M.VANILLA_FLY) do set_field(pc, name, v) end
	end
end

-- dev panel: the speed fields as they are now
function M.speed_line(player)
	local pc = platforming(player)
	if not pc then return "speeds: -" end
	return string.format("run %.0f  walk max %.0f  fly x %.0f  fly up %.0f  fly mult %.1f", get_field(pc, "run_velocity") or 0,
		get_field(pc, "velocity_max_x") or 0, get_field(pc, "fly_velocity_x") or 0, get_field(pc, "fly_speed_max_up") or 0,
		get_field(pc, "fly_speed_mult") or 0)
end

return M
