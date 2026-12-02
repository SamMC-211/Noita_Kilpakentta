-- Mod settings (Mods menu). Read in game with ModSettingGet("noita_kilpakentta.<id>").
-- Match/lobby rules are NOT here: the host sets them in the in-game lobby (files/scripts/core/config.lua).
-- This file can't access other mod files in all circumstances, so keep it self-contained.
dofile("data/scripts/lib/mod_settings.lua")

local mod_id = "noita_kilpakentta"
mod_settings_version = 1
mod_settings =
{
	{
		id = "dev_mode",
		ui_name = "Developer tools",
		ui_description = "Show the Noita Kilpakentta dev panel (arena preview, teleport to spawns, re-stamp).",
		value_default = false,
		scope = MOD_SETTING_SCOPE_RUNTIME,
	},
	{
		id = "log_level",
		ui_name = "Log level",
		ui_description = "How much Noita Kilpakentta prints to the dev console / logger.txt.",
		value_default = "info",
		values = { { "debug", "Debug" }, { "info", "Info" }, { "warn", "Warnings only" } },
		scope = MOD_SETTING_SCOPE_RUNTIME,
	},
	{
		id = "take_over_ew_pvp",
		ui_name = "Take over EW PvP (experimental)",
		ui_description = "Disable Entangled Worlds' own biome-race PvP flow so Noita Kilpakentta can run rounds.\nUNTESTED - see docs/IMPLEMENTATION_PLAN.md spike S2. Restart required.",
		value_default = false,
		scope = MOD_SETTING_SCOPE_RUNTIME_RESTART,
	},
}

function ModSettingsUpdate( init_scope )
	local old_version = mod_settings_get_version( mod_id ) -- luacheck: ignore (kept for future migrations)
	mod_settings_update( mod_id, mod_settings, init_scope )
end

function ModSettingsGuiCount()
	return mod_settings_gui_count( mod_id, mod_settings )
end

function ModSettingsGui( gui, in_main_menu )
	mod_settings_gui( mod_id, mod_settings, gui, in_main_menu )
end
