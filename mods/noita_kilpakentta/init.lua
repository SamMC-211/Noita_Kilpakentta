-- Noita Kilpakentta - mod entry point. Runs in the shared mod-init Lua context (top level = mod init).
--
-- Two run modes:
--   * Entangled Worlds (quant.ew) enabled: our module file is appended to EW's extra_modules.lua; EW loads it in
--     its OnModInit and calls every on_* function it returns (see files/ew_module.lua).
--   * EW not enabled: "standalone" mode. Vanilla init.lua callbacks drive the same app object. Used for solo
--     development: arena preview, UI work, draft/card logic against a training dummy. No networking.
--
-- Rules (see CLAUDE.md): every Mod* data-patching call must happen here at file scope or in OnModInit/OnModPostInit
-- /OnMagicNumbersAndWorldSeedInitialized - they stop working after that.

local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")

-- Custom materials (unbreakable arena walls). wang colours are checked by tools/arena/palette.py.
ModMaterialsFileAdd("mods/noita_kilpakentta/files/materials/materials.xml")

-- TODO(Phase 3/7/8): append spell/perk patches here, e.g.
-- ModLuaFileAppend("data/scripts/gun/gun_actions.lua", "mods/noita_kilpakentta/files/scripts/draft/action_patches.lua")
-- ModLuaFileAppend("data/scripts/perks/perk_list.lua", "mods/noita_kilpakentta/files/scripts/perks/perk_patches.lua")

if ModIsEnabled("quant.ew") then
	ModLuaFileAppend("mods/quant.ew/files/api/extra_modules.lua", "mods/noita_kilpakentta/files/ew_module.lua")
	log.info("Entangled Worlds detected - registered the Noita Kilpakentta EW module")
else
	local app = dofile_once("mods/noita_kilpakentta/files/scripts/core/app.lua")
	app.init("standalone")

	function OnPlayerSpawned(player_entity)
		app.on_local_player_spawn(player_entity)
	end

	function OnWorldPostUpdate()
		app.on_world_update()
		app.on_world_update_host() -- standalone: this client is the host
	end

	log.info("standalone mode (Entangled Worlds not enabled): dev tools only, no networking")
end

-- TODO(Phase 1, task 1.7): when a match starts, GameAddFlagRun("no_progress_flags_perk"/"_action"/"_animal") so PvP
-- picks don't unlock things in the player's normal save (Noita Arena does this). Do NOT set them unconditionally
-- here: that would also silence unlocks in ordinary single-player runs while this mod is enabled.
