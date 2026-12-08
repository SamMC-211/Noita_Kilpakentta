-- Mod settings (Mods menu -> Noita Kilpakentta, also reachable in-game: pause menu -> Mod settings).
-- This is the TUNING UI: wand stats, spells, health, fight rules, test fights. Read in game with
-- ModSettingGet("noita_kilpakentta.<id>") via files/scripts/core/config.lua (read_tuning).
-- In multiplayer test fights the HOST's values are used for everyone (sent with each fight start).
-- This file can't load other mod files, so defaults are duplicated here - keep them in sync with config.lua.
dofile("data/scripts/lib/mod_settings.lua")

local mod_id = "noita_kilpakentta"
mod_settings_version = 8          -- 3 (0.3.11): fight wins per orb 2 -> 4; 4 (0.3.15): fight time limit 120 -> 180 s;
                                  -- 5 (0.3.18): Developer tools off, shield 0.75 s up / 3 s cooldown (see ModSettingsUpdate)
                                  -- 6 (0.3.20): shield 0.5 s up; 7 (0.3.27): shield key right mouse -> E;
                                  -- 8 (0.3.28): shield key E -> Q

local SPELL_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_,"

-- BEGIN GENERATED ARENA LIST (tools/arena rewrites this block with the arena index - do not edit by hand)
local ARENA_CHOICES = {
	{ "random", "Random (arena pool)" },
	{ "acid_orchard", "Acid Orchard" },
	{ "bouncing_saw_prism", "Bouncing Saw Prism" },
	{ "layer_coal_pits", "Coal Pits" },
	{ "drowned_colosseum", "Drowned Colosseum" },
	{ "flooding_grounds", "Flooding Grounds" },
	{ "frozen_hollow", "Frozen Hollow" },
	{ "layer_fungal", "Fungal Caverns" },
	{ "layer_hiisi_base", "Hiisi Base" },
	{ "lava_lanterns", "Lava Lanterns" },
	{ "layer_mines", "Mines" },
	{ "mossy_grotto", "Mossy Grotto" },
	{ "old_mine", "Old Mine" },
	{ "overgrown_ruins", "Overgrown Ruins" },
	{ "sky_isles", "Sky Isles" },
	{ "layer_snowy_depths", "Snowy Depths" },
	{ "layer_temple", "Temple of the Art" },
	{ "healing_nexus", "The Healing Nexus" },
	{ "layer_vault", "The Vault" },
	{ "wardens_bowl", "The Warden's Bowl" },
	{ "layer_hell", "The Work (Hell)" },
	{ "layer_jungle", "Underground Jungle" },
	{ "wild_depths", "Wild: Deep Biomes" },
	{ "wild_mines", "Wild: Mines & Coal Pits" },
	{ "wild_frost", "Wild: Snowy Depths" },
	{ "wild_surface", "Wild: Surface" },
	{ "wild_jungle", "Wild: Underground Jungle" },
	{ "worldroot", "Worldroot" },
}
-- END GENERATED ARENA LIST

-- Test shortcuts > Map (id arena_fixed): the plain list widget only steps forward through ~20 maps, so a picker -
-- click = next map, right click = previous, [pick from a list] shows them all. Like the built-in widgets it edits the
-- setting's NEXT value (the game applies it when this menu closes).
local function map_picker()
	local show_list = false
	local function label_of(v)
		for _, c in ipairs(ARENA_CHOICES) do
			if c[1] == v then return c[2] end
		end
		return v
	end
	return {
		id = "arena_fixed", ui_name = "Map", value_default = "random", scope = MOD_SETTING_SCOPE_RUNTIME,
		ui_description = "The map for the button below: 'Start a new match on this map' puts every fight of that match on it.\nNormal matches always shuffle the arenas. Click: next map, right click: previous.",
		ui_fn = function(mid, gui, in_main_menu, im_id, setting)
			local key = mid .. "." .. setting.id
			local cur = ModSettingGetNextValue(key)
			if type(cur) ~= "string" or cur == "" then cur = "random" end
			local idx = 1
			for i, c in ipairs(ARENA_CHOICES) do
				if c[1] == cur then idx = i end
			end
			local clicked, right = GuiButton(gui, im_id, mod_setting_group_x_offset, 0, "Map: " .. label_of(cur))
			if clicked or right then
				idx = idx + (clicked and 1 or -1)
				if idx > #ARENA_CHOICES then idx = 1 elseif idx < 1 then idx = #ARENA_CHOICES end
				ModSettingSetNextValue(key, ARENA_CHOICES[idx][1], false)
			end
			GuiTooltip(gui, setting.ui_name, setting.ui_description)
			if GuiButton(gui, im_id + 7000, mod_setting_group_x_offset + 8, 0,
				show_list and "[hide the map list]" or "[pick from a list]") then
				show_list = not show_list
			end
			if show_list then
				for i, c in ipairs(ARENA_CHOICES) do
					if GuiButton(gui, im_id + 7000 + i, mod_setting_group_x_offset + 16, 0, ((c[1] == cur) and "> " or "   ") .. c[2]) then
						ModSettingSetNextValue(key, c[1], false)
					end
				end
			end
		end,
	}
end

local function wand_settings(i, d)
	local p = "wand" .. i .. "_"
	return {
		{ id = p .. "capacity", ui_name = "Capacity", ui_description = "Spell slots.",
		  value_default = d.capacity, value_min = 1, value_max = 26, value_display_formatting = " $0 slots", scope = MOD_SETTING_SCOPE_RUNTIME },
		{ id = p .. "spells_per_cast", ui_name = "Spells per cast", ui_description = "gun_config.actions_per_round",
		  value_default = 1, value_min = 1, value_max = 10, scope = MOD_SETTING_SCOPE_RUNTIME },
		{ id = p .. "cast_delay", ui_name = "Cast delay", ui_description = "Frames between casts (60 frames = 1 s). Negative = faster.",
		  value_default = d.cast_delay, value_min = -21, value_max = 120, value_display_formatting = " $0 frames", scope = MOD_SETTING_SCOPE_RUNTIME },
		{ id = p .. "recharge", ui_name = "Recharge time", ui_description = "Frames to recharge after the deck runs out (60 = 1 s).",
		  value_default = d.recharge, value_min = -21, value_max = 240, value_display_formatting = " $0 frames", scope = MOD_SETTING_SCOPE_RUNTIME },
		{ id = p .. "mana_max", ui_name = "Max mana", ui_description = "",
		  value_default = d.mana_max, value_min = 10, value_max = 3000, scope = MOD_SETTING_SCOPE_RUNTIME },
		{ id = p .. "mana_charge", ui_name = "Mana recharge", ui_description = "Mana per second.",
		  value_default = d.mana_charge, value_min = 1, value_max = 2000, scope = MOD_SETTING_SCOPE_RUNTIME },
		{ id = p .. "spread", ui_name = "Spread", ui_description = "Degrees. Negative = more accurate than the spell itself.",
		  value_default = 0, value_min = -30, value_max = 45, value_display_formatting = " $0 deg", scope = MOD_SETTING_SCOPE_RUNTIME },
		{ id = p .. "speed_mult", ui_name = "Projectile speed x", ui_description = "Multiplier on projectile speed.",
		  value_default = 1.0, value_min = 0.25, value_max = 4.0, scope = MOD_SETTING_SCOPE_RUNTIME },
		{ id = p .. "shuffle", ui_name = "Shuffle", ui_description = "Shuffle the deck (vanilla 'shuffle' wands).",
		  value_default = false, scope = MOD_SETTING_SCOPE_RUNTIME },
	}
end

-- Test shortcuts are buttons, not settings. This menu can't reach the running game directly, so a click leaves a
-- command in the setting "dev_command"; the game runs it once the menu is closed (files/scripts/core/app.lua).
local function shortcut(command, label, description)
	return {
		id = "shortcut_" .. command, ui_name = label, ui_description = description, not_setting = true,
		ui_fn = function(mid, gui, in_main_menu, im_id, setting)
			if in_main_menu then
				GuiColorSetForNextWidget(gui, 0.55, 0.55, 0.55, 1)
				GuiText(gui, mod_setting_group_x_offset, 0, label .. "   (in a run: pause > Mod settings)")
				GuiTooltip(gui, label, description)
				return
			end
			local queued = ModSettingGet(mid .. ".dev_command") == command
			if GuiButton(gui, im_id, mod_setting_group_x_offset, 0, "[" .. label .. "]" .. (queued and "   queued - close this menu" or "")) then
				ModSettingSet(mid .. ".dev_command", queued and "" or command)
			end
			GuiTooltip(gui, label, description)
		end,
	}
end

mod_settings =
{
	{
		category_id = "shortcuts", ui_name = "Test shortcuts", ui_description = "Buttons for testing (host only). They run as soon as you close this menu.",
		foldable = true, _folded = false,
		settings = {
			map_picker(),
			shortcut("new_match", "Start a new match on this map", "Drops the running match (no result), resets scores and orbs and goes straight into fight 1 - no opening\ndraft. Everyone keeps their wands and items. Every fight is on the Map above (Random = the arena pool)."),
			shortcut("force_draft", "Go to the between-rounds stage now", "Spell draft, then perk, then wand upgrade, then the test window - right away.\nStarts a match first if none is running; a fight in progress is dropped without a result."),
			shortcut("win_round", "Win the current round", "You take the current round outright (it counts as a fight win), then the round-end draft follows.\nStarts a match first if none is running."),
			shortcut("start_match", "Start a match", "A match right away - nobody needs to click Ready. Alone you play against the sparring enemies."),
			shortcut("pool_editor", "Edit the draft pools", "Opens the pool editor: which spells (and in which column), perks and upgrades the picks can offer.\nSpells look like the game's spell book. Works in the waiting room. Picks use the host's pools."),
		},
	},
	-- 0.3.18 (user: "a slider within the mod settings to allow players to be able to turn the music down or off (and
	-- other features that make sense to have as audio settings for the mod)"): every player's own
	{
		category_id = "audio", ui_name = "Audio", ui_description = "The arena music. Everyone hears the same song (the host's game picks one per fight);\nit plays through the game's own Music volume, and these settings are your own.",
		foldable = true, _folded = false,
		settings = {
			{ id = "music_volume", ui_name = "Music volume", ui_description = "The arena songs, on top of the game's own Music volume. 0 = off.\nApplies when you unpause.",
			  value_default = 100, value_min = 0, value_max = 100, value_display_formatting = " $0 %", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "music_mute_game", ui_name = "Noita's own music in fights", ui_description = "While an arena song plays, the game's own music fades out - or keeps playing under it.",
			  value_default = "mute", values = { { "mute", "Off while a song plays" }, { "keep", "Keep it" } }, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "music_show_title", ui_name = "Show the song title", ui_description = "A line at the bottom of the screen for a few seconds when a song starts.",
			  value_default = true, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "music_engine", ui_name = "Music playback", ui_description = "Sound loop: the normal way - the volume slider above works.\nNoita's music system: only the game's Music volume applies. Try it if no song plays. Restart required.",
			  value_default = "loop", values = { { "loop", "Sound loop" }, { "music_system", "Noita's music system" } }, scope = MOD_SETTING_SCOPE_RUNTIME_RESTART },
		},
	},
	{
		category_id = "shield", ui_name = "Shield (block)", ui_description = "In fights you can raise the Shield perk's full-circle shield: projectiles that reach it fly back at\nwhoever shot them, and you take no damage while it is up.",
		foldable = true, _folded = true,
		settings = {
			{ id = "shield_enabled", ui_name = "Shield", ui_description = "The block / parry in fights (host's setting, for everyone).",
			  value_default = true, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "shield_key", ui_name = "Shield key", ui_description = "Your own key (every player picks their own). Click to go through the list (right click: back).\nE is also the game's interact key (picking things up), F its kick.\nRight mouse button: throwing (flasks, wands) is off during fights.",
			  value_default = "q", values = { { "q", "Q" }, { "e", "E" }, { "r", "R" }, { "f", "F" }, { "g", "G" }, { "t", "T" },
			  { "z", "Z" }, { "x", "X" }, { "c", "C" }, { "v", "V" }, { "left_shift", "Left Shift" }, { "left_ctrl", "Left Ctrl" },
			  { "left_alt", "Left Alt" }, { "space", "Space" }, { "caps_lock", "Caps Lock" }, { "middle_mouse", "Middle mouse button" },
			  { "mouse_4", "Mouse button 4 (back)" }, { "mouse_5", "Mouse button 5 (forward)" }, { "right_mouse", "Right mouse button" } },
			  scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "shield_window_ms", ui_name = "Shield up time", ui_description = "How long the shield stays up per block (host's setting). 500 ms = 0.5 s.\nApplies from the next match (test fights: the next fight).",
			  value_default = 500, value_min = 100, value_max = 2000, value_display_formatting = " $0 ms", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "shield_cooldown", ui_name = "Shield cooldown", ui_description = "Seconds from one block to the next (host's setting).\nApplies from the next match (test fights: the next fight).",
			  value_default = 3, value_min = 1, value_max = 15, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			-- 0.3.20 (user: "Tell me where I can manually adjust these values so I don't have to prompt you")
			{ id = "shield_up_step_ms", ui_name = "Duration upgrade", ui_description = "How much longer the shield stays up per Duration upgrade (host's setting).",
			  value_default = 600, value_min = 0, value_max = 2000, value_display_formatting = " +$0 ms per pick", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "shield_cd_step_ms", ui_name = "Cooldown upgrade (first)", ui_description = "What the FIRST Cooldown upgrade takes off the cooldown (host's setting).",
			  value_default = 750, value_min = 0, value_max = 5000, value_display_formatting = " -$0 ms", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "shield_cd_decay_pct", ui_name = "Later cooldown upgrades", ui_description = "Each later Cooldown upgrade takes off this share of the one before (host's setting).\n67 % = 0.75 s, 0.50 s, 0.33 s ...   100 % = always the same amount.",
			  value_default = 67, value_min = 10, value_max = 100, value_display_formatting = " $0 % of the one before", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "shield_gap_ms", ui_name = "Shortest gap", ui_description = "The shield always drops for at least this long between blocks (host's setting):\ncooldown upgrades stop there, and Duration upgrades lengthen the cooldown past it.",
			  value_default = 500, value_min = 0, value_max = 3000, value_display_formatting = " $0 ms", scope = MOD_SETTING_SCOPE_RUNTIME },
		},
	},
	{
		category_id = "dev", ui_name = "Developer", ui_description = "Dev panel, logging, experimental switches.",
		foldable = true, _folded = false,
		settings = {
			{ id = "dev_mode", ui_name = "Developer tools", ui_description = "The Kilpakentta dev panel (test fights, arenas, loadouts, dummy) - for the host when testing.\nIn another player's game it is a read-only Info view; guests can leave this off.",
			  value_default = false, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "log_level", ui_name = "Log level", ui_description = "How much the mod prints to the dev console / logger.txt.",
			  value_default = "info", values = { { "debug", "Debug" }, { "info", "Info" }, { "warn", "Warnings only" } }, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "take_over_ew_pvp", ui_name = "Take over EW PvP", ui_description = "In Entangled Worlds PvP mode, replace EW's biome-race rounds with ours.\nRequired for multiplayer test fights. Restart required.",
			  value_default = true, scope = MOD_SETTING_SCOPE_RUNTIME_RESTART },
			{ id = "all_sight", ui_name = "All sight", ui_description = "Everything fully lit, everywhere - like having no darkness at all.\nApplies instantly (also a button in the dev panel's Info tab).",
			  value_default = false, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "min_brightness", ui_name = "Arena brightness", ui_description = "Minimum light level everywhere (0 = Noita lighting only, 100 = fully lit).\nLamps, fire and glowing things still shine brighter. Applies instantly.",
			  value_default = 50, value_min = 0, value_max = 100, value_display_formatting = " $0 %", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "arena_lighting", ui_name = "Arena lighting", ui_description = "No fog: whole arena visible, Noita lighting kept (+ arena lamps).\nFully bright: no darkness at all. Vanilla: fog + darkness. Restart required.",
			  value_default = "no_fog", values = { { "no_fog", "No fog (Noita lighting)" }, { "full_bright", "Fully bright" }, { "vanilla", "Vanilla darkness" } }, scope = MOD_SETTING_SCOPE_RUNTIME_RESTART },
			{ id = "time_of_day", ui_name = "Time of day", ui_description = "Freezes the day/night cycle so arenas stay lit. Applies immediately.\nVanilla = normal day/night cycle.",
			  value_default = "noon", values = { { "noon", "Always noon" }, { "morning", "Always morning" }, { "evening", "Always evening" }, { "night", "Always night" }, { "vanilla", "Vanilla cycle" } },
			  scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "clear_weather", ui_name = "Clear sky", ui_description = "Removes fog and cloud darkening (rain/snow particles may still fall).",
			  value_default = true, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "screen_log", ui_name = "On-screen error log", ui_description = "The red text noita_dev.exe prints on the left of the screen.\nHidden: never shown (errors still go to logger.txt; the dev panel shows a one-line error counter).\nShow each error once: repeats are dropped. Vanilla: unchanged. Restart required.",
			  value_default = "hidden", values = { { "hidden", "Hidden" }, { "no_repeats", "Show each error once" }, { "vanilla", "Vanilla" } }, scope = MOD_SETTING_SCOPE_RUNTIME_RESTART },
		},
	},
	{
		category_id = "fights", ui_name = "Match & fights", ui_description = "Match length, fight timers, sudden death, arena choice.\nThe host's values are used for everyone.",
		foldable = true, _folded = true,
		settings = {
			{ id = "points_to_win_round", ui_name = "Fight wins per orb", ui_description = "Fight wins that complete an orb (a round) - then everyone drafts in the waiting room.\n4 = each fight win fills a quarter of the orb; 2 = halves. Also the -/+ in the waiting room.",
			  value_default = 4, value_min = 1, value_max = 6, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "rounds_to_win_match_duel", ui_name = "Orbs to win (2 players)", ui_description = "Orbs (rounds) needed to win a duel (also solo vs sparring).",
			  value_default = 5, value_min = 1, value_max = 15, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "rounds_to_win_match_ffa", ui_name = "Orbs to win (3-4 players)", ui_description = "Orbs (rounds) needed to win a free-for-all match.",
			  value_default = 3, value_min = 1, value_max = 15, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "draw_replays_fight", ui_name = "Replay draws", ui_description = "Nobody survived: no point, the fight is replayed on a new arena.",
			  value_default = true, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "fight_result_delay", ui_name = "Result pause", ui_description = "Seconds between a fight's end and the next fight of the same round (the orb board shows meanwhile).",
			  value_default = 4, value_min = 1, value_max = 20, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "round_result_delay", ui_name = "Orb complete pause", ui_description = "Seconds the completed orb shows on the orb board before everyone goes to the waiting room for the draft.",
			  value_default = 5, value_min = 1, value_max = 20, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "start_with_progression", ui_name = "Draft before fight 1", ui_description = "Everyone picks once before the first fight of a match.",
			  value_default = true, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "draft_per_category", ui_name = "Spells offered per category", ui_description = "The spell draft offers this many spells in each of the 6 columns (2 = 12 spells):\nDamage, Digging, Modifiers, Combo (triggers and multicasts), Support, World.",
			  value_default = 2, value_min = 1, value_max = 4, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "spell_picks", ui_name = "Spells picked per draft", ui_description = "How many of the offered spells each player takes (round losers get +1).",
			  value_default = 2, value_min = 1, value_max = 5, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "opening_spell_picks", ui_name = "Spells picked in the first draft", ui_description = "A player's first draft of a match (the opening one, or a late joiner's first) takes this many.",
			  value_default = 3, value_min = 1, value_max = 6, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "freeze_enabled", ui_name = "Freezing", ui_description = "Right click a spell you did not pick to keep it for your next draft (that draft shows 2 fewer spells).",
			  value_default = true, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "timer_spell_pick", ui_name = "Spell draft time", ui_description = "Seconds for the spell draft (then random picks are made for you).",
			  value_default = 45, value_min = 5, value_max = 180, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "timer_perk_pick", ui_name = "Perk pick time", ui_description = "Seconds to pick a perk.",
			  value_default = 25, value_min = 5, value_max = 180, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "timer_card_pick", ui_name = "Upgrade pick time", ui_description = "Seconds to pick an upgrade (a wand or a player upgrade).",
			  value_default = 25, value_min = 5, value_max = 180, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			-- 0.3.20 (user: "An Item section to the draft round (you get items back at the start of each round)"); 0.3.21: a column of
			-- the spell draft (user: "I want it to be another column in the spell select portion of the draft phase, not its own round")
			{ id = "item_pick", ui_name = "Items in the spell draft", ui_description = "The spell draft's last column offers items; taking one counts as one of your picks.\nA drafted item comes back, full, at every fight start (two at most). The pool editor's Items tab says which.",
			  value_default = true, scope = MOD_SETTING_SCOPE_RUNTIME },
			-- 0.3.20 (user: "a potion of water and a second random potion using the list that you can have at the start of any noita game")
			{ id = "fight_potions", ui_name = "Flasks each fight", ui_description = "What every player gets at every fight start, full (plus their drafted items).\nWater + random: a water flask and one from Noita's own starting-flask list.",
			  value_default = "water_random", values = { { "water_random", "Water + random" }, { "water", "Water only" }, { "off", "None" } }, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "wand_editing", ui_name = "Wand editing", ui_description = "Anywhere, any time: every player can edit their wands everywhere, also during fights.\nOnly in the waiting room: the rule before 0.3.19. The host's setting, for everyone.",
			  value_default = "anywhere", values = { { "anywhere", "Anywhere, any time" }, { "waiting_room", "Only in the waiting room" } }, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "edit_window", ui_name = "Test window (max)", ui_description = "Wand editing + testing in the waiting room; ends early when everyone is Ready.",
			  value_default = 60, value_min = 10, value_max = 600, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "countdown", ui_name = "Countdown", ui_description = "Seconds frozen at spawn before FIGHT.",
			  value_default = 3, value_min = 0, value_max = 10, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			-- 0.3.23 (user: "upon spawning into an arena there should be a 3 second grace period before you are able to take damage")
			{ id = "grace_seconds", ui_name = "Grace after FIGHT!", ui_description = "Seconds after FIGHT! (and after a Monstrous Return comeback) in which a player takes no damage,\ninside a shield bubble. Shooting ends it early. 0 = none.",
			  value_default = 3, value_min = 0, value_max = 10, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "fight_time_limit", ui_name = "Fight time limit", ui_description = "Seconds from FIGHT! until sudden death starts (the zone closes in).",
			  value_default = 180, value_min = 15, value_max = 600, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "sudden_death_close_time", ui_name = "Sudden death close time", ui_description = "Seconds for the zone to close completely.",
			  value_default = 30, value_min = 5, value_max = 180, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "zone_dps", ui_name = "Zone damage", ui_description = "HP per second at the zone edge (doubles every 32 px further out).",
			  value_default = 15, value_min = 1, value_max = 200, value_display_formatting = " $0 HP/s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "fountain_heal", ui_name = "Healing fountain", ui_description = "Arenas with a heal fountain (Healing Nexus): HP per second for a player standing in the\nmiddle of its stream of heal bolts. It rains from FIGHT! until sudden death. 0 = off.",
			  value_default = 8, value_min = 0, value_max = 40, value_display_formatting = " $0 HP/s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "auto_next", ui_name = "Auto-start next test fight", ui_description = "Test fights (dev panel) only: start the next one automatically.\nTest fights are endless practice - rounds and drafts only happen in a match.",
			  value_default = true, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "auto_next_delay", ui_name = "Next fight delay", ui_description = "",
			  value_default = 5, value_min = 1, value_max = 30, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "arena_tags", ui_name = "Arena pool tags", ui_description = "Comma-separated tags, e.g. layer, natural, wild, M, L.\nEmpty = every natural arena (wild ones only when tagged).",
			  value_default = "", text_max_length = 40, allowed_characters = "SMLsml,abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "placement", ui_name = "Arena placement", ui_description = "Fresh spot: every fight in a part of the empty world nobody has fought in yet (needed with\nEntangled Worlds - it paints old terrain back over a reused spot). Re-stamp: always the same spot (tests the terrain reset).",
			  value_default = "rotate", values = { { "rotate", "Fresh spot each fight" }, { "restamp", "Re-stamp one spot" } }, scope = MOD_SETTING_SCOPE_RUNTIME },
		},
	},
	-- 0.3.20 (user 2026-12-07, "Custom Perks"): the numbers of the mod's own perks - also in the pool editor (Perks tab,
	-- right click a modded perk). Monstrous Return's creatures are chosen there only.
	{
		category_id = "custom_perks", ui_name = "Custom perks", ui_description = "The mod's own perks (host's values, for everyone; they apply from the next fight).\nAlso in the pool editor: Perks tab, right click a modded perk. Monstrous Return's creatures are chosen there.",
		foldable = true, _folded = true,
		settings = {
			-- 0.3.31: Monstrous Return's clock (the creatures themselves: pool editor only)
			{ id = "comeback_seconds", ui_name = "Monstrous Return: time to kill", ui_description = "Seconds a player's creature has to knock another player out of the fight.\nWhen the time runs out, the player is out. Applies from the next fight.",
			  value_default = 30, value_min = 10, value_max = 120, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "comeback_kill_seconds", ui_name = "Monstrous Return: time per kill", ui_description = "Seconds added to the creature's time for every player it knocks out of the fight.",
			  value_default = 30, value_min = 0, value_max = 120, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "aquatic_speed_pct", ui_name = "Child of the Deep: speed in water", ui_description = "How much faster a player with the perk moves in water.",
			  value_default = 100, value_min = 0, value_max = 300, value_display_formatting = " +$0 %", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "aquatic_range", ui_name = "Child of the Deep: tentacle reach", ui_description = "Enemies this close to a player in water get lashed.",
			  value_default = 90, value_min = 30, value_max = 250, value_display_formatting = " $0 px", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "aquatic_every_ds", ui_name = "Child of the Deep: lash every", ui_description = "Tenths of a second between two lashes at the same enemy (12 = 1.2 s).",
			  value_default = 12, value_min = 3, value_max = 50, value_display_formatting = " $0 tenths of a second", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "aquatic_damage_pct", ui_name = "Child of the Deep: tentacle damage", ui_description = "Of the game's own Tentacles perk tentacle (25 a hit).",
			  value_default = 100, value_min = 25, value_max = 400, value_display_formatting = " $0 %", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "stillness_seconds", ui_name = "Mending Sigil: time to heal", ui_description = "How long a player stands still (the sigil being drawn) before healing to full.",
			  value_default = 8, value_min = 2, value_max = 30, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "divine_damage", ui_name = "Divine Intervention: bomb damage", ui_description = "The holy bomb left where the player fell (the game's own: 200).",
			  value_default = 200, value_min = 25, value_max = 1000, value_display_formatting = " $0", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "divine_radius", ui_name = "Divine Intervention: blast radius", ui_description = "How far the holy bomb reaches (the game's own: 180 px).",
			  value_default = 180, value_min = 40, value_max = 300, value_display_formatting = " $0 px", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "divine_hp_pct", ui_name = "Divine Intervention: health on return", ui_description = "Of the player's max health, when the bomb's kill brings them back.",
			  value_default = 50, value_min = 10, value_max = 100, value_display_formatting = " $0 %", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "divine_fuse_ds", ui_name = "Divine Intervention: fuse", ui_description = "Tenths of a second from the fall to the blast (20 = 2 s).",
			  value_default = 20, value_min = 5, value_max = 50, value_display_formatting = " $0 tenths of a second", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "ducks_cooldown", ui_name = "Duck you!: cooldown", ui_description = "Seconds after a flock of ducks before the next one.",
			  value_default = 7, value_min = 1, value_max = 30, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "reflux_every", ui_name = "Acid Reflux: every", ui_description = "Seconds between the starts of two acid streams, counted from FIGHT!.",
			  value_default = 10, value_min = 3, value_max = 60, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "reflux_seconds", ui_name = "Acid Reflux: stream length", ui_description = "Seconds each acid stream lasts.",
			  value_default = 3, value_min = 1, value_max = 10, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "reflux_rate", ui_name = "Acid Reflux: amount", ui_description = "Drops of acid a frame (the game's own vomit: 1-2).\nApplies from the next fight.",
			  value_default = 5, value_min = 1, value_max = 20, value_display_formatting = " $0 drops a frame", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "ducks_damage_pct", ui_name = "Duck you!: duck damage", ui_description = "Of the Flock of Ducks spell's own ducks. Each of the three does 40 on the hit, 30 fire and a 60 burst\n(all three scaled). Applies from the next fight.",
			  value_default = 100, value_min = 10, value_max = 300, value_display_formatting = " $0 %", scope = MOD_SETTING_SCOPE_RUNTIME },
		},
	},
	{
		category_id = "solo", ui_name = "Solo sparring", ui_description = "Opponents when you play alone (solo matches and test fights).",
		foldable = true, _folded = true,
		settings = {
			{ id = "sparring_enabled", ui_name = "Spawn sparring enemies", ui_description = "Solo test fights spawn vanilla enemies on the free spawn points (solo matches always do).",
			  value_default = true, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "sparring_enemy", ui_name = "Sparring enemy", ui_description = "",
			  value_default = "shotgunner", values = { { "shotgunner", "Hiisi shotgunner" }, { "sniper", "Hiisi sniper" }, { "scavenger_smg", "Hiisi gunner (SMG)" },
			  { "firemage_weak", "Fire mage (weak)" }, { "wizard_tele", "Teleporting wizard" }, { "tank", "Robot tank (hard)" }, { "zombie_weak", "Zombie (easy)" }, { "mixed", "Mixed" } },
			  scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "sparring_max", ui_name = "Sparring enemies (max)", ui_description = "One enemy spawns on every spawn point no player uses (solo on a 4-spawn arena = 3), at most this many.",
			  value_default = 8, value_min = 1, value_max = 8, scope = MOD_SETTING_SCOPE_RUNTIME },
		},
	},
	{
		category_id = "player", ui_name = "Health & damage", ui_description = "Host's values. Health and levitation are set when a match starts (a new game);\nfights heal you to full - perks and upgrades add to them for the whole match.",
		foldable = true, _folded = true,
		settings = {
			{ id = "starting_hp", ui_name = "Health", ui_description = "Max HP when a match starts (vanilla 100). Perks and Health upgrades add to it.",
			  value_default = 100, value_min = 25, value_max = 1000, value_display_formatting = " $0 HP", scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "damage_multiplier", ui_name = "Damage taken x", ui_description = "Scales all damage players take (1 = vanilla).",
			  value_default = 1.0, value_min = 0.1, value_max = 4.0, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "levitation_seconds", ui_name = "Levitation", ui_description = "Flight time in seconds (vanilla 3). Levitation upgrades add to it.",
			  value_default = 3.0, value_min = 0.0, value_max = 10.0, value_display_formatting = " $0 s", scope = MOD_SETTING_SCOPE_RUNTIME },
		},
	},
	{
		category_id = "spells", ui_name = "Spells", ui_description = "Starter spells and test spells.",
		foldable = true, _folded = true,
		settings = {
			{ id = "starter_spell_mode", ui_name = "Starter spell", ui_description = "Spell in the Caster wand.\nSame random for all: one of Spark bolt / Spitter / Bouncing burst / Energy sphere per match.",
			  value_default = "mirrored_random", values = { { "mirrored_random", "Same random for all" }, { "per_player_random", "Random per player" }, { "fixed", "Fixed (below)" } },
			  scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "starter_spell_fixed", ui_name = "Fixed starter spell id", ui_description = "Used when Starter spell = Fixed. Spell ids: docs/generated/spell_catalog.md",
			  value_default = "LIGHT_BULLET", text_max_length = 40, allowed_characters = SPELL_CHARS, scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "digger_spell", ui_name = "Digger spell", ui_description = "Spell in the Digger wand.",
			  value_default = "DIGGER", values = { { "DIGGER", "Digging bolt" }, { "POWERDIGGER", "Digging blast" }, { "LUMINOUS_DRILL", "Luminous drill" }, { "CHAINSAW", "Chainsaw" } },
			  scope = MOD_SETTING_SCOPE_RUNTIME },
			{ id = "test_spells", ui_name = "Test spells", ui_description = "Comma-separated spell ids the dev panel's 'Give test spells' adds to your inventory,\ne.g. BOMB,BOUNCE,HEAVY_BULLET",
			  value_default = "BOMB,BOUNCE,HEAVY_BULLET", text_max_length = 200, allowed_characters = SPELL_CHARS, scope = MOD_SETTING_SCOPE_RUNTIME },
		},
	},
	{
		category_id = "wand1", ui_name = "Wand 1 - Caster", ui_description = "Stats of the first starting wand ('Give loadout').",
		foldable = true, _folded = true,
		settings = wand_settings(1, { capacity = 6, cast_delay = 10, recharge = 24, mana_max = 200, mana_charge = 60 }),
	},
	{
		category_id = "wand2", ui_name = "Wand 2 - Digger", ui_description = "Stats of the second starting wand ('Give loadout').",
		foldable = true, _folded = true,
		settings = wand_settings(2, { capacity = 4, cast_delay = 6, recharge = 20, mana_max = 150, mana_charge = 40 }),
	},
	{
		category_id = "wand3", ui_name = "Wand 3 - Reservoir", ui_description = "Stats of the third starting wand: empty, many slots for big combos, a huge mana pool that\nrefills very slowly, a long recharge ('Give loadout'). Every wand starts each fight with full mana.",
		foldable = true, _folded = true,
		settings = wand_settings(3, { capacity = 16, cast_delay = 20, recharge = 120, mana_max = 1500, mana_charge = 20 }),
	},
}

-- 0.3.17 (user 2026-12-06: "Non-hosts should not be allowed to have the developer mod options"): in a run where this
-- game is a GUEST in another player's game - the running game writes its role into the setting "role"
-- (files/scripts/core/access.lua) - the menu shows only the guest's own settings. Everything else is the host's there:
-- the match and fight values, the test shortcuts, the looks (All sight, brightness, lighting, time of day, sky), the
-- spells and wands. In the main menu everything shows as usual (you may host the next game).
local GUEST_KEEP = {
	audio = { music_volume = true, music_mute_game = true, music_show_title = true, music_engine = true },   -- 0.3.18
	shield = { shield_key = true },
	dev = { dev_mode = true, log_level = true, take_over_ew_pvp = true, screen_log = true },
}
local guest_view = nil

local function build_guest_view()
	local out = {
		{ id = "guest_note", not_setting = true, ui_name = "", ui_description = "",
		  ui_fn = function(mid, gui, in_main_menu, im_id, setting)
			GuiColorSetForNextWidget(gui, 1, 0.85, 0.5, 1)
			GuiText(gui, mod_setting_group_x_offset, 0, "You are a guest in another player's game: the match, the arenas, the looks")
			GuiColorSetForNextWidget(gui, 1, 0.85, 0.5, 1)
			GuiText(gui, mod_setting_group_x_offset, 0, "and the developer tools are the host's. Your own settings are below.")
		  end },
	}
	for _, cat in ipairs(mod_settings) do
		local keep = cat.category_id and GUEST_KEEP[cat.category_id]
		if keep then
			-- own category tables (the menu keeps each one's folded state in it), the same setting entries
			local c = { category_id = cat.category_id .. "_guest", ui_name = cat.ui_name, ui_description = cat.ui_description,
				foldable = true, _folded = false, settings = {} }
			for _, s in ipairs(cat.settings) do
				if s.id and keep[s.id] then table.insert(c.settings, s) end
			end
			table.insert(out, c)
		end
	end
	return out
end

local function shown_settings(in_main_menu)
	if in_main_menu or ModSettingGet(mod_id .. ".role") ~= "guest" then return mod_settings end
	guest_view = guest_view or build_guest_view()
	return guest_view
end

function ModSettingsUpdate( init_scope )
	local old_version = mod_settings_get_version( mod_id )
	-- Version 3 (0.3.11, user: "require 4 rounds before another spell selection phase"): the default fight wins per orb
	-- went from 2 to 4. The game saves every default on first start, so a saved 2 is most likely the old default rather
	-- than a choice: move it to 4, once. Any other saved value stays.
	if old_version < 3 then
		local id = mod_id .. ".points_to_win_round"
		local v = tonumber(ModSettingGet(id))
		if v ~= nil and math.floor(v + 0.5) == 2 then
			ModSettingSetNextValue(id, 4, false)
			ModSettingSet(id, 4)
		end
	end
	-- Version 4 (0.3.15, user: "the timeout until the zone starts closing ... should be upped to 3 minutes instead of
	-- 2 (and this change should be globally)"): the default fight time limit went from 120 to 180 s. Same as above: a
	-- saved 120 is the old default, so it moves to 180, once. Any other saved value stays.
	if old_version < 4 then
		local id = mod_id .. ".fight_time_limit"
		local v = tonumber(ModSettingGet(id))
		if v ~= nil and math.floor(v + 0.5) == 120 then
			ModSettingSetNextValue(id, 180, false)
			ModSettingSet(id, 180)
		end
	end
	-- Version 5 (0.3.18), once for everyone, whatever was saved - the user (2026-12-06): "Turn the mod tool off by
	-- default since clients don't really need it but I as the testing host will" (the friend README used to tell
	-- everyone to switch it on), "Raise the base shield duration to 0.75 seconds from 0.3", "I want the cooldown for
	-- the shield to actually be 3 seconds". Fight wins per orb now goes up to 6.
	if old_version < 5 then
		local function force(name, v)
			ModSettingSetNextValue(mod_id .. "." .. name, v, false)
			ModSettingSet(mod_id .. "." .. name, v)
		end
		force("dev_mode", false)
		force("shield_window_ms", 750)
		force("shield_cooldown", 3)
		local p = tonumber(ModSettingGet(mod_id .. ".points_to_win_round"))
		if p ~= nil and p > 6 then force("points_to_win_round", 6) end
	end
	-- Version 6 (0.3.20), once for everyone - the user (2026-12-07): "Lower the base shield uptime back down to 0.5
	-- seconds". The saved 750 ms came from version 5 above, so it moves to 500 whatever it was.
	if old_version < 6 then
		ModSettingSetNextValue(mod_id .. ".shield_window_ms", 500, false)
		ModSettingSet(mod_id .. ".shield_window_ms", 500)
	end
	-- Version 7 (0.3.27), once - the user (2026-12-07): "revert the key bindings for shielding to allow you to right click
	-- again to throw items and potions, rebind the shield to E by default". A saved right mouse button was the old
	-- default, so it moved to E (that step ran in 0.3.27 only - version 8 below took its place).
	-- Version 8 (0.3.28), once - the user: "Ok make it Q instead". E was the default for one build only, so a saved E
	-- moves to Q too (and the right mouse button straight to Q for anyone who skipped 0.3.27).
	if old_version < 8 then
		local id = mod_id .. ".shield_key"
		local k = ModSettingGet(id)
		if k == nil or k == "right_mouse" or k == "e" then
			ModSettingSetNextValue(id, "q", false)
			ModSettingSet(id, "q")
		end
	end
	mod_settings_update( mod_id, mod_settings, init_scope )
end

function ModSettingsGuiCount()
	return mod_settings_gui_count( mod_id, mod_settings )
end

function ModSettingsGui( gui, in_main_menu )
	mod_settings_gui( mod_id, shown_settings(in_main_menu), gui, in_main_menu )
end
