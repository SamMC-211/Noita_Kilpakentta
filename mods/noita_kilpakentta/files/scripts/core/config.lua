-- Lobby settings: schema + defaults. SOURCE OF TRUTH for tunables; keep in sync with docs/GAME_DESIGN.md §9 and
-- with the Mod Settings defaults in settings.lua (that file cannot load this one, so defaults are duplicated there).
-- All times are in seconds unless the name says frames. HP values are *displayed* HP (internal = /25).
local M = {}

M.MOD_ID = "noita_kilpakentta"
M.MOD_VERSION = "0.3.31-dev"  -- bump on every build you hand to other players
-- When the zip for other players was made (tools/setup/package_mod.ps1 writes build.lua; "dev" = not packaged yet).
-- VERSION_LABEL is what the game shows and what players compare, so a friend on an older zip gets a mismatch warning.
M.BUILD = dofile_once("mods/noita_kilpakentta/files/scripts/core/build.lua") or "dev"
M.VERSION_LABEL = (M.BUILD == "dev") and M.MOD_VERSION or (M.MOD_VERSION .. " build " .. M.BUILD)
M.PROTOCOL = 1               -- bump whenever an RPC is added/removed/reordered (EW RPC ids are positional)
M.POINTS_MIN, M.POINTS_MAX = 1, 6   -- fight wins per orb (0.3.18: the orbs over the statues have pieces for up to 6)

M.defaults = {
	-- ---------------------------------------------------------------- match structure (ROUNDS tempo)
	points_to_win_round = 4,          -- fight wins that complete an orb (a round), then the draft (user 2026-12-04: 4, quarters)
	                                  -- 0.3.18: 1..6, also the host's -/+ in the waiting room (POINTS_MIN/MAX below)
	rounds_to_win_match_duel = 5,     -- with 2 players
	rounds_to_win_match_ffa = 3,      -- with 3-4 players
	draw_replays_fight = true,        -- nobody survives -> no point, new fight
	start_with_progression = true,    -- everyone drafts once before the first fight
	-- ---------------------------------------------------------------- catch-up (round losers)
	loser_bonus = "extra_spell_pick", -- extra_spell_pick | extra_card_pick | extra_offer_per_category | reroll_token | none
	loser_bonus_amount = 1,
	-- ---------------------------------------------------------------- starting loadout
	starting_hp = 100,                -- max HP at the match start (0.3.17: fights only heal - perks and upgrades add to it)
	wand_preset = "standard",
	starter_spell_mode = "mirrored_random", -- mirrored_random | per_player_random | fixed
	starter_spell_pool = { "LIGHT_BULLET", "SPITTER", "RUBBER_BALL", "BOUNCY_ORB" }, -- vanilla "Bolt staff" spells
	starter_spell_fixed = "LIGHT_BULLET",
	digger_spell = "DIGGER",          -- DIGGER (Digging bolt) | POWERDIGGER | LUMINOUS_DRILL | CHAINSAW
	starting_flask = "none",          -- none | empty | water  (user choice 2026-12-02: an empty flask, fill it at the pool;
	                                  -- 0.3.20: none - every fight start gives the flasks, fight_potions below)
	fight_potions = "water_random",   -- 0.3.20 (user: "a potion of water and a second random potion ... (you always get your
	                                  -- water potion and a new random potion)"): water_random | water | off, every fight start
	item_pick = true,                 -- 0.3.20 (user: "An Item section to the draft round"); 0.3.21: the spell draft's item
	                                  -- column (user: "another column in the spell select portion ... not its own round")
	fight_result_delay = 4,           -- seconds the fight result shows before the next fight of the round
	round_result_delay = 5,           -- seconds the completed orb shows before everyone goes to the waiting room (0.3.5)
	match_result_delay = 6,           -- seconds the final orb board shows before the waiting room (clients, 0.3.5)
	round_break = 45,                 -- max seconds in the waiting room between rounds (Phase 5 progression replaces it)
	-- ---------------------------------------------------------------- spell draft
	draft_categories = {              -- spells offered per category each phase (0 disables the category)
		damage = 2, digging = 2, modifier = 2, combo = 2, support = 2, world = 2,   -- combo: triggers & multicasts
	},
	spell_picks = 2,
	opening_spell_picks = 3,          -- a player's first draft of a match (user 2026-12-06: "the first round of drafting should allow for 3 spells")
	freeze_enabled = true,
	freeze_limit = 1,                 -- extra (unpicked) spells you may freeze for your next offer
	freeze_penalty = 2,               -- your next offer shows this many fewer spells
	tier_start = 1,                   -- highest vanilla spawn tier offered in the first phase (0..6)
	tier_step = 1,                    -- +tiers per later phase
	tier_max = 6,
	refill_limited_uses = "per_fight",-- per_fight | per_round | never
	ignore_unlock_flags = true,       -- offer spells regardless of each player's own unlock progress
	-- ---------------------------------------------------------------- perks
	perk_offer = 3,
	perk_picks = 1,
	-- ---------------------------------------------------------------- wand-stat cards
	card_offer = 5,
	card_picks = 1,
	card_rarity_weights = { common = 1.0, uncommon = 0.4, rare = 0.1 },
	-- ---------------------------------------------------------------- timers (0 = unlimited)
	timer_spell_pick = 45,
	timer_perk_pick = 25,
	timer_card_pick = 25,
	edit_window = 60,                 -- test window: ends when everyone is Ready, at most this long (user choice)
	countdown = 3,
	grace_seconds = 3,                -- 0.3.23 (user): after FIGHT! and after a Monstrous Return, no damage for this long
	                                  -- (shooting ends it early); 0 = none (player/grace.lua)
	fight_time_limit = 180,           -- then sudden death (zone closes). 0.3.15 (user, CR-047): 3 minutes, was 2
	sudden_death_close_time = 30,
	zone_dps = 15,                    -- displayed HP/s at the zone edge (+ the same again per 32 px further out)
	fountain_heal = 8,                -- heal fountains (Healing Nexus): HP/s in the middle of the stream; 0 = off (user choice)
	-- ---------------------------------------------------------------- arenas
	arena_selection = "random_no_repeat", -- random_no_repeat | rotation
	arena_tags_any = { "M", "L" },    -- user choice: 1-2 screen arenas ("S" = single-screen test arenas)
	placement = "rotate",             -- rotate = a fresh spot every fight (0.3.10) | restamp (always slot 1)
	arena_lighting = "no_fog",        -- no_fog | full_bright | vanilla  (decided 2026-12-02)
	-- ---------------------------------------------------------------- combat rules
	damage_multiplier = 1.0,          -- global PvP damage scale (vanilla spell damage by default)
	explosion_multiplier = 0.35,      -- player explosion damage taken (vanilla 0.35)
	levitation_seconds = 3.0,         -- vanilla 3.0
	polymorph_protection = true,
	wand_editing = "anywhere",        -- anywhere | waiting_room. 0.3.19 (user: "all players can edit their wands all of
	                                  -- the time"; it was waiting room only) - player/wand_editing.lua
	self_damage = "vanilla",          -- decided 2026-12-02: own spells hurt you like in vanilla
	-- ---------------------------------------------------------------- shield (block / parry, user design 2026-12-02)
	shield_enabled = true,            -- the shield key in fights (Q by default since 0.3.28): the Shield perk's ring,
	                                  -- reflects projectiles back
	shield_window = 0.5,              -- seconds the shield is up per block (Mod Setting in ms). 0.3.18 (user): 0.3 -> 0.75;
	                                  -- 0.3.20 (user: "Lower the base shield uptime back down to 0.5 seconds"): 0.75 -> 0.5
	shield_cooldown = 3,              -- seconds from one block to the next. 0.3.18 (user: "actually be 3 seconds"): 4 -> 3
	-- 0.3.20 (user: "Tell me where I can manually adjust these values"): the upgrade steps are host settings too
	shield_up_step = 0.6,             -- seconds more per Duration pick (Mod Setting in ms)
	shield_cd_step = 0.75,            -- seconds off with the first Cooldown pick (Mod Setting in ms)
	shield_cd_decay = 2 / 3,          -- each later Cooldown pick takes off this share of the one before (Mod Setting in %)
	shield_gap = 0.5,                 -- the shield always drops for at least this long between blocks (Mod Setting in ms)
	-- ---------------------------------------------------------------- custom perks (0.3.20, perks/custom_perks.lua)
	-- the host's, for everyone: Mod Settings > Custom perks, or the pool editor (right click the perk); read fresh at
	-- every fight start (read_perk_tuning, fight_controller)
	aquatic_speed_pct = 100,          -- Child of the Deep: this much faster in water (a push on top of the lower drag)
	aquatic_range = 90,               -- px: its tentacles reach enemies this close
	aquatic_every = 1.2,              -- s between two lashes at the same enemy (Mod Setting in tenths of a second)
	aquatic_damage_pct = 100,         -- the tentacle's damage (the game's own Tentacles perk: 25 a hit)
	stillness_seconds = 8,            -- Mending Sigil: standing still this long heals to full (user: 8 s)
	-- 0.3.31 Monstrous Return's clock (user: "the player has 30 seconds to kill another player upon killing another player
	-- their timer for staying as a monster gets extended another 30 seconds, if their timer runs out they die")
	comeback_seconds = 30,            -- s the creature has, from the moment it appears
	comeback_kill_seconds = 30,       -- s added for every player it knocks out of the fight
	-- 0.3.24 Divine Intervention (perks/divine.lua): the game's own holy bomb (data/entities/projectiles/bomb_holy.xml:
	-- explosion damage 8 = 200 HP, radius 180 px; user: "Real holy bomb"), and the health a kill brings you back with
	divine_damage = 200,              -- displayed HP of damage at the blast
	divine_radius = 180,              -- px
	divine_hp_pct = 50,               -- % of max HP on coming back (user: "50% health")
	divine_fuse = 2,                  -- s from the fall to the blast (0.3.25, user: "upped to 2 seconds"; Mod Setting in tenths)
	-- 0.3.25 "Duck you!" (perks/ducks.lua): the game's Flock of Ducks at the nearest enemy when an enemy hurts you
	ducks_cooldown = 7,               -- s (user: "a cooldown of 7 seconds (editable in the custom perk settings area)")
	-- 0.3.29 "Acid Reflux" (perks/reflux.lua): a stream of acid every so often, where the player aims
	reflux_every = 10,                -- s between the starts of two streams, from FIGHT! (user: "every 10 seconds")
	reflux_seconds = 3,               -- s a stream lasts (user: "for 3 seconds")
	reflux_rate = 5,                  -- drops of acid a frame (user: "A strong jet"; the game's own vomit: 1-2)
	ducks_damage_pct = 100,           -- of the spell's own ducks (three; each 40 on the hit + 30 fire + a 60 burst - 0.3.28:
	                                  -- all three parts scaled, the fire used to be missed)
	-- ---------------------------------------------------------------- test fights (Phases 1-2, dev)
	auto_next = true,
	auto_next_delay = 5,
	sparring_enabled = true,          -- solo test fights: vanilla enemies spawn on the free spawn points
	sparring_enemy = "shotgunner",
	sparring_max = 8,                 -- one enemy per free spawn point (a missing player), at most this many
	draft_per_category = 2,           -- Mod Settings shortcut: sets every draft_categories entry (user: "like 10 spells")
}

-- Wand presets for the starting wands. Times are frames (60/s). "$STARTER" / "$DIGGER" are replaced
-- by starter_spell_* / digger_spell. Stats are identical for every player. Sprites are vanilla wand images (grip and
-- tip from the game's data/scripts/gun/procedural/wands.lua).
-- 0.3.11 (user: "a 3rd default wand with a very low mana recharge rate but a really big mana pool and a lot of slots for
-- casting big combos of spells but takes forever to recharge"): the Reservoir - empty, 16 slots, 1500 mana that refills
-- at 20 per second (75 s from empty), 2 s recharge. Every wand starts each fight with full mana (fight_client).
M.wand_presets = {
	standard = {
		{ name = "Caster", capacity = 6, actions_per_round = 1, cast_delay = 10, recharge = 24,
		  mana_max = 200, mana_charge = 60, spread = 0, speed_mult = 1.0, shuffle = false, spells = { "$STARTER" },
		  sprite = { file = "data/items_gfx/wands/wand_0000.png", grip_x = 2, grip_y = 5, tip_x = 21, tip_y = 5 } },
		{ name = "Digger", capacity = 4, actions_per_round = 1, cast_delay = 6, recharge = 20,
		  mana_max = 150, mana_charge = 40, spread = 0, speed_mult = 1.0, shuffle = false, spells = { "$DIGGER" },
		  sprite = { file = "data/items_gfx/wands/wand_0003.png", grip_x = 2, grip_y = 4, tip_x = 13, tip_y = 4 } },
		{ name = "Reservoir", capacity = 16, actions_per_round = 1, cast_delay = 20, recharge = 120,
		  mana_max = 1500, mana_charge = 20, spread = 0, speed_mult = 1.0, shuffle = false, spells = {},
		  sprite = { file = "data/items_gfx/wands/wand_0090.png", grip_x = 4, grip_y = 7, tip_x = 22, tip_y = 7 } },
	},
}

-- Vanilla enemies usable as solo sparring partners (data/entities/animals/<id>.xml).
M.sparring_enemies = { "shotgunner", "sniper", "scavenger_smg", "firemage_weak", "wizard_tele", "tank", "zombie_weak" }

local function deep_copy(v)
	if type(v) ~= "table" then return v end
	local t = {}
	for k, x in pairs(v) do t[k] = deep_copy(x) end
	return t
end
M.deep_copy = deep_copy

-- Returns a fresh copy of the defaults (deep copy so callers can mutate it).
function M.copy_defaults()
	return deep_copy(M.defaults)
end

-- ------------------------------------------------------------------------------------------- Mod Settings
local function get(id, default)
	local v = ModSettingGet(M.MOD_ID .. "." .. id)
	if v == nil then return default end
	return v
end
M.setting = get

local function num(id, default, lo, hi, integer)
	local v = tonumber(get(id, default)) or default
	if integer then v = math.floor(v + 0.5) end
	if lo and v < lo then v = lo end
	if hi and v > hi then v = hi end
	return v
end

local function trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

-- Mod Settings > Test shortcuts > "Map" (id arena_fixed, 0.3.5: a dropdown; older saves hold a typed id), or "" =
-- random from the pool. 0.3.10: it only feeds "Start a new match on this map" (match_controller.new_test_match) -
-- every fight of THAT match is on it. Normal matches and test fights always shuffle (read_tuning leaves arena_fixed
-- empty): a map picked for the shortcut used to lock every later match too, silently (user: "the same maps were getting
-- chosen each time").
function M.arena_choice()
	local v = trim(get("arena_fixed", ""))
	if v == "random" then return "" end
	return v
end

-- The host reads its Mod Settings ("tuning") and broadcasts the result with every fight start, so all players
-- use the host's values. Plain values only (numbers/strings/bools/tables) - it travels over the network.
function M.read_tuning()
	local d = M.defaults
	local t = {
		starting_hp = num("starting_hp", d.starting_hp, 1, 100000, true),
		damage_multiplier = num("damage_multiplier", d.damage_multiplier, 0, 100),
		levitation_seconds = num("levitation_seconds", d.levitation_seconds, 0, 100),
		starter_spell_mode = get("starter_spell_mode", d.starter_spell_mode),
		starter_spell_fixed = string.upper(trim(get("starter_spell_fixed", d.starter_spell_fixed))),
		starter_spell_pool = deep_copy(d.starter_spell_pool),
		digger_spell = get("digger_spell", d.digger_spell),
		test_spells = string.upper(trim(get("test_spells", ""))),
		countdown = num("countdown", d.countdown, 0, 30, true),
		grace_seconds = num("grace_seconds", d.grace_seconds, 0, 30),
		fight_time_limit = num("fight_time_limit", d.fight_time_limit, 10, 3600, true),
		sudden_death_close_time = num("sudden_death_close_time", d.sudden_death_close_time, 5, 600, true),
		zone_dps = num("zone_dps", d.zone_dps, 0, 1000),
		fountain_heal = num("fountain_heal", d.fountain_heal, 0, 200),
		arena_fixed = "",                 -- only "new match on this map" locks a match to one map (see arena_choice)
		arena_tags = string.upper(trim(get("arena_tags", ""))),
		placement = get("placement", d.placement),
		arena_lighting = get("arena_lighting", d.arena_lighting),   -- 0.3.17: the host's (lamps in every game)
		wand_editing = get("wand_editing", d.wand_editing),         -- 0.3.19: the host's rule for everyone
		auto_next = get("auto_next", d.auto_next) == true,
		auto_next_delay = num("auto_next_delay", d.auto_next_delay, 0, 120, true),
		sparring_enabled = get("sparring_enabled", d.sparring_enabled) == true,
		sparring_enemy = get("sparring_enemy", d.sparring_enemy),
		sparring_max = num("sparring_max", d.sparring_max, 1, 8, true),
		refill_limited_uses = d.refill_limited_uses,
		-- match (Phase 3)
		points_to_win_round = num("points_to_win_round", d.points_to_win_round, M.POINTS_MIN, M.POINTS_MAX, true),
		rounds_to_win_match_duel = num("rounds_to_win_match_duel", d.rounds_to_win_match_duel, 1, 50, true),
		rounds_to_win_match_ffa = num("rounds_to_win_match_ffa", d.rounds_to_win_match_ffa, 1, 50, true),
		draw_replays_fight = get("draw_replays_fight", d.draw_replays_fight) == true,
		fight_result_delay = num("fight_result_delay", d.fight_result_delay, 1, 30, true),
		round_result_delay = num("round_result_delay", d.round_result_delay, 1, 30, true),
		match_result_delay = d.match_result_delay,
		round_break = num("round_break", d.round_break, 5, 600, true),
		-- progression (Phase 5)
		start_with_progression = get("start_with_progression", d.start_with_progression) == true,
		timer_spell_pick = num("timer_spell_pick", d.timer_spell_pick, 5, 600, true),
		timer_perk_pick = num("timer_perk_pick", d.timer_perk_pick, 5, 600, true),
		timer_card_pick = num("timer_card_pick", d.timer_card_pick, 5, 600, true),
		item_pick = get("item_pick", d.item_pick) == true,                            -- 0.3.20
		fight_potions = get("fight_potions", d.fight_potions),                         -- 0.3.20
		edit_window = num("edit_window", d.edit_window, 5, 1200, true),
		tier_start = d.tier_start, tier_step = d.tier_step, tier_max = d.tier_max,
		-- spell draft (Phase 6 rules, GAME_DESIGN.md 6.1)
		draft_categories = deep_copy(d.draft_categories),
		spell_picks = num("spell_picks", d.spell_picks, 1, 5, true),
		opening_spell_picks = num("opening_spell_picks", d.opening_spell_picks, 1, 6, true),
		freeze_enabled = get("freeze_enabled", d.freeze_enabled) == true,
		freeze_limit = d.freeze_limit,
		freeze_penalty = d.freeze_penalty,
		loser_bonus = d.loser_bonus,
		loser_bonus_amount = d.loser_bonus_amount,
		-- shield (the key is each player's own setting, read in player/shield.lua)
		shield_enabled = get("shield_enabled", d.shield_enabled) == true,
		shield_window = num("shield_window_ms", d.shield_window * 1000, 50, 2000, true) / 1000,
		shield_cooldown = num("shield_cooldown", d.shield_cooldown, 0.5, 60),
		shield_up_step = num("shield_up_step_ms", d.shield_up_step * 1000, 0, 5000, true) / 1000,       -- 0.3.20
		shield_cd_step = num("shield_cd_step_ms", d.shield_cd_step * 1000, 0, 10000, true) / 1000,
		shield_cd_decay = num("shield_cd_decay_pct", math.floor(d.shield_cd_decay * 100 + 0.5), 0, 100, true) / 100,
		shield_gap = num("shield_gap_ms", d.shield_gap * 1000, 0, 10000, true) / 1000,
		-- loadout (Phase 4)
		starting_flask = get("starting_flask", d.starting_flask),
		wands = {},
	}
	local per_cat = num("draft_per_category", d.draft_per_category, 0, 4, true)
	for cat in pairs(t.draft_categories) do t.draft_categories[cat] = per_cat end
	for i, base in ipairs(M.wand_presets.standard) do
		local p = "wand" .. i .. "_"
		t.wands[i] = {
			name = base.name,
			capacity = num(p .. "capacity", base.capacity, 1, 26, true),
			actions_per_round = num(p .. "spells_per_cast", base.actions_per_round, 1, 10, true),
			cast_delay = num(p .. "cast_delay", base.cast_delay, -21, 300, true),
			recharge = num(p .. "recharge", base.recharge, -21, 600, true),
			mana_max = num(p .. "mana_max", base.mana_max, 0, 20000, true),
			mana_charge = num(p .. "mana_charge", base.mana_charge, 0, 20000, true),
			spread = num(p .. "spread", base.spread, -60, 60),
			speed_mult = num(p .. "speed_mult", base.speed_mult, 0.1, 10),
			shuffle = get(p .. "shuffle", base.shuffle) == true,
			spells = deep_copy(base.spells),
			sprite = deep_copy(base.sprite),
		}
	end
	return t
end

-- 0.3.20: the custom perks' numbers (host's) - fresh at every fight start, so a change applies from the next fight
function M.read_perk_tuning()
	local d = M.defaults
	return {
		aquatic_speed = num("aquatic_speed_pct", d.aquatic_speed_pct, 0, 500, true) / 100,
		aquatic_range = num("aquatic_range", d.aquatic_range, 20, 400, true),
		aquatic_every = num("aquatic_every_ds", math.floor(d.aquatic_every * 10 + 0.5), 2, 100, true) * 6,   -- frames
		aquatic_damage = num("aquatic_damage_pct", d.aquatic_damage_pct, 0, 1000, true) / 100,
		stillness_frames = num("stillness_seconds", d.stillness_seconds, 1, 60, true) * 60,
		comeback_frames = num("comeback_seconds", d.comeback_seconds, 5, 300, true) * 60,                -- 0.3.31, frames
		comeback_bonus = num("comeback_kill_seconds", d.comeback_kill_seconds, 0, 300, true) * 60,       -- 0.3.31, frames
		divine_damage = num("divine_damage", d.divine_damage, 0, 2000, true) / 25,   -- internal HP units (the explosion's)
		divine_radius = num("divine_radius", d.divine_radius, 20, 400, true),
		divine_hp = num("divine_hp_pct", d.divine_hp_pct, 1, 100, true) / 100,
		divine_fuse = num("divine_fuse_ds", math.floor(d.divine_fuse * 10 + 0.5), 5, 100, true) * 6,   -- frames
		ducks_cooldown = num("ducks_cooldown", d.ducks_cooldown, 1, 60, true) * 60,                    -- frames
		ducks_damage = num("ducks_damage_pct", d.ducks_damage_pct, 0, 1000, true) / 100,
		reflux_every = num("reflux_every", d.reflux_every, 2, 120, true) * 60,                         -- frames
		reflux_frames = num("reflux_seconds", d.reflux_seconds, 1, 30, true) * 60,                     -- frames
		reflux_rate = num("reflux_rate", d.reflux_rate, 1, 30, true),
	}
end

-- Comma separated list -> array of trimmed upper-case tokens.
function M.split_csv(s)
	local out = {}
	for part in string.gmatch(tostring(s or ""), "[^,]+") do
		local v = string.upper(trim(part))
		if v ~= "" then table.insert(out, v) end
	end
	return out
end

return M
