-- Lobby settings: schema + defaults. SOURCE OF TRUTH for tunables; keep in sync with docs/GAME_DESIGN.md §9.
-- The host edits these in the lobby (Phase 10); the final table is broadcast to every client at match start.
-- All times are in seconds unless the name says frames. HP values are *displayed* HP (internal = /25).
local M = {}

M.MOD_VERSION = "0.1.0-dev"  -- bump on every build you hand to other players
M.PROTOCOL = 1               -- bump whenever an RPC is added/removed/reordered (EW RPC ids are positional)

M.defaults = {
	-- ---------------------------------------------------------------- match structure (ROUNDS tempo)
	points_to_win_round = 2,          -- fight wins needed to take a round
	rounds_to_win_match_duel = 5,     -- with 2 players
	rounds_to_win_match_ffa = 3,      -- with 3-4 players
	draw_replays_fight = true,        -- nobody survives -> no point, new fight
	start_with_progression = true,    -- everyone drafts once before the first fight
	-- ---------------------------------------------------------------- catch-up (round losers)
	loser_bonus = "extra_spell_pick", -- extra_spell_pick | extra_card_pick | extra_offer_per_category | reroll_token | none
	loser_bonus_amount = 1,
	-- ---------------------------------------------------------------- starting loadout
	starting_hp = 100,
	wand_preset = "standard",
	starter_spell_mode = "mirrored_random", -- mirrored_random | per_player_random | fixed
	starter_spell_pool = { "LIGHT_BULLET", "SPITTER", "RUBBER_BALL", "BOUNCY_ORB" }, -- vanilla "Bolt staff" spells
	starter_spell_fixed = "LIGHT_BULLET",
	digger_spell = "DIGGER",          -- DIGGER (Digging bolt) | POWERDIGGER | LUMINOUS_DRILL | CHAINSAW
	starting_flask = false,
	-- ---------------------------------------------------------------- spell draft
	draft_categories = {              -- spells offered per category each phase (0 disables the category)
		damage = 2, digging = 2, modifier = 2, support = 2, world = 2,
	},
	spell_picks = 2,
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
	edit_window = 30,                 -- wand edit + test-fire window before each fight
	countdown = 3,
	fight_time_limit = 120,           -- then sudden death (zone closes)
	sudden_death_close_time = 30,
	-- ---------------------------------------------------------------- arenas
	arena_selection = "random_no_repeat", -- random_no_repeat | rotation
	arena_tags_any = { "M", "L" },    -- user choice: 1-2 screen arenas ("S" = single-screen test arenas)
	-- ---------------------------------------------------------------- combat rules
	damage_multiplier = 1.0,          -- global PvP damage scale (vanilla spell damage by default)
	explosion_multiplier = 0.35,      -- player explosion damage taken (vanilla 0.35)
	levitation_seconds = 3.0,         -- vanilla 3.0
	polymorph_protection = true,
	edit_wands_only_in_window = true,
}

-- Wand presets for the two starting wands. Times are frames (60/s). "$STARTER" / "$DIGGER" are replaced
-- by starter_spell_* / digger_spell at match start. Stats are identical for every player.
M.wand_presets = {
	standard = {
		{ name = "Caster", capacity = 6, actions_per_round = 1, cast_delay = 10, recharge = 24,
		  mana_max = 200, mana_charge = 60, spread = 0, speed_mult = 1.0, shuffle = false, spells = { "$STARTER" } },
		{ name = "Digger", capacity = 4, actions_per_round = 1, cast_delay = 6, recharge = 20,
		  mana_max = 150, mana_charge = 40, spread = 0, speed_mult = 1.0, shuffle = false, spells = { "$DIGGER" } },
	},
	roomy = { -- bigger wands for longer matches
		{ name = "Caster", capacity = 10, actions_per_round = 1, cast_delay = 8, recharge = 20,
		  mana_max = 350, mana_charge = 100, spread = 0, speed_mult = 1.0, shuffle = false, spells = { "$STARTER" } },
		{ name = "Digger", capacity = 6, actions_per_round = 1, cast_delay = 6, recharge = 18,
		  mana_max = 250, mana_charge = 70, spread = 0, speed_mult = 1.0, shuffle = false, spells = { "$DIGGER" } },
	},
}

-- Returns a fresh copy of the defaults (deep copy so callers can mutate it).
function M.copy_defaults()
	local function copy(v)
		if type(v) ~= "table" then return v end
		local t = {}
		for k, x in pairs(v) do t[k] = copy(x) end
		return t
	end
	return copy(M.defaults)
end

return M
