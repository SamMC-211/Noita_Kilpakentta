-- Noita Kilpakentta - mod entry point. Runs in the shared mod-init Lua context (top level = mod init).
--
-- Two run modes:
--   * Entangled Worlds (quant.ew) enabled: our module file is appended to EW's extra_modules.lua; EW loads it in
--     its OnModInit and calls every on_* function it returns (see files/ew_module.lua).
--   * EW not enabled: "standalone" mode. Vanilla init.lua callbacks drive the same app object. Used for solo
--     testing: test fights vs sparring enemies, arena preview, loadouts, training dummy. No networking.
--
-- Rules (see CLAUDE.md): every Mod* data-patching call must happen here at file scope or in OnModInit/OnModPostInit
-- /OnMagicNumbersAndWorldSeedInitialized - they stop working after that.

local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")

-- Custom materials (unbreakable arena walls). wang colours are checked by tools/arena/palette.py.
ModMaterialsFileAdd("mods/noita_kilpakentta/files/materials/materials.xml")

-- Lighting (Mod Settings -> Developer). Patches the final post-processing shader once at start-up:
--   * always: a uniform `nk_light` whose x is a minimum light level. Lua sets it every frame with
--     GameSetPostFxParameter (files/scripts/world/environment.lua), so "Arena brightness" and "All sight" change
--     instantly without a restart.
--   * Arena lighting = No fog / Fully bright (restart): switch the fog-of-war block off AND make its default mean
--     "revealed". (0.2.1 only flipped the switch; the block's default value means "fully fogged", which multiplied
--     all light outside open sky - lamps included - to nearly zero. That was the "very dark arenas" bug.)
--   * Fully bright (restart): lighting off entirely.
local lighting = ModSettingGet("noita_kilpakentta.arena_lighting") or "no_fog"
do
	local path = "data/shaders/post_final.frag"
	local src = ModTextFileGetContent(path)
	local function splice_after(text, anchor, insert)
		local s, e = string.find(text, anchor, 1, true)
		if not s then return text, 0 end
		return text:sub(1, e) .. insert .. text:sub(e + 1), 1
	end
	if src then
		local n_uniform, n_floor, n_fog, n_reveal, n_light = 0, 0, 0, 0, 0
		src, n_uniform = splice_after(src, "uniform float drugged_doublevision_amount;",
			"\nuniform vec4 nk_light; // [noita_kilpakentta] x = minimum light level 0..1")
		if n_uniform == 1 then
			src, n_floor = splice_after(src, "lights += vec3(edge_dist_inv * drugged_nightvision_amount);",
				"\n\tlights = max(lights, vec3(nk_light.x)); // [noita_kilpakentta] arena brightness / all sight")
		end
		if lighting == "no_fog" or lighting == "full_bright" then
			src, n_fog = src:gsub("(ENABLE_FOG_OF_WAR%s*=%s*)1>0", "%11<0")
			src, n_reveal = src:gsub("float fog_of_war_amount = 1%.0;", "float fog_of_war_amount = 0.0;")
		end
		if lighting == "full_bright" then src, n_light = src:gsub("(ENABLE_LIGHTING%s*=%s*)1>0", "%11<0") end
		ModTextFileSetContent(path, src)
		log.info("shader '%s': brightness uniform %s/%s, fog switch %s, reveal %s, lighting switch %s",
			lighting, n_uniform, n_floor, n_fog, n_reveal, n_light)
		-- 0.3.17: the game reports it (match/sync.lua status) - in multiplayer it has to match the host's
		dofile_once("mods/noita_kilpakentta/files/scripts/world/environment.lua").shader_lighting = lighting
		if n_floor == 0 then
			print("[noita_kilpakentta] WARNING: post_final.frag changed - Arena brightness / All sight are unavailable")
		end
	end
end

-- On-screen error log of noita_dev.exe (Mod Settings -> Developer -> On-screen error log; restart required).
-- Errors always still reach logger.txt; our own hooks also catch theirs (log.guard) and show a counter in the dev panel.
local screen_log = ModSettingGet("noita_kilpakentta.screen_log") or "hidden"
if screen_log == "hidden" then
	ModMagicNumbersFileAdd("mods/noita_kilpakentta/files/magic_numbers/screen_log_hidden.xml")
elseif screen_log == "no_repeats" then
	ModMagicNumbersFileAdd("mods/noita_kilpakentta/files/magic_numbers/screen_log_no_repeats.xml")
end

-- The arena world (Phase 2b; 0.3.9: the ONLY world - user decision 2026-12-03, "one true map the players share"):
-- our empty nk_void biome is registered and the arena world magic numbers point BIOME_MAP at
-- files/world/biome_map.lua and the player start into the Holy Mountain lobby. Every game with the mod generates
-- exactly this world, so no two players can end up in different worlds (scripts/world/world_mode.lua checks a run
-- and refuses to touch one that isn't it - an older save).
do
	local path = "data/biome/_biomes_all.xml"
	local xml = ModTextFileGetContent(path)
	if xml and not string.find(xml, "nk_void.xml", 1, true) then
		local entry = '\t<Biome biome_filename="mods/noita_kilpakentta/files/world/biomes/nk_void.xml" height_index="0" color="ff1b0e2f" >\n\t</Biome>\n'
		local s = string.find(xml, "</BiomesToLoad>", 1, true)
		if s then
			ModTextFileSetContent(path, xml:sub(1, s - 1) .. entry .. xml:sub(s))
		else
			print("[noita_kilpakentta] WARNING: _biomes_all.xml has no </BiomesToLoad> - the arena world is unavailable")
		end
	end
end
ModMagicNumbersFileAdd("mods/noita_kilpakentta/files/magic_numbers/arena_world.xml")
-- 0.3.10: and truly empty - none of the game's fixed structures that data/biome/_pixel_scenes.xml places wherever the
-- biome map is (the pyramid's treasure room, the snow castle forge, the spliced lava lake / tree / boss arena...).
-- They floated in our void ("the world's normal generation had partially happened", first multiplayer session) and
-- could sit where an arena gets stamped. The waiting room's Holy Mountain is loaded by path and not affected.
ModTextFileSetContent("data/biome/_pixel_scenes.xml",
	"<PixelScenes>\n  <PixelSceneFiles>\n  </PixelSceneFiles>\n  <mBufferedPixelScenes>\n  </mBufferedPixelScenes>\n</PixelScenes>\n")
log.info("world: arena world (empty void + Holy Mountain lobby + wild zones)")

-- 0.3.15 (CR-047): arenas that show the game's own background picture in part of their back wall (Flooding Grounds'
-- mine: the Mines' own cave wall) get it painted into their back-wall tiles now - the ModImage API only works during
-- mod init. Read from the player's game files, nothing copied; see files/scripts/arena/back_fill.lua.
local back_fill = dofile_once("mods/noita_kilpakentta/files/scripts/arena/back_fill.lua")
back_fill.apply_all()

-- 0.3.18 (CR-062): the arena music - tools/audio/build_music.py builds files/audio/nk_music.bank from the songs in
-- <project>/music. The game finds the songs' events through the mapping file (only possible here, at mod init). A
-- zip built with -NoMusic has no bank: nothing is registered and files/scripts/audio/music.lua stays quiet.
do
	local bank = "mods/noita_kilpakentta/files/audio/nk_music.bank"
	local mapping = "mods/noita_kilpakentta/files/audio/nk_music_guids.txt"
	if ModDoesFileExist and ModDoesFileExist(bank) and ModDoesFileExist(mapping) then
		ModRegisterAudioEventMappings(mapping)
		-- Mod Settings > Audio > Music playback = Noita's music system (restart): the bank joins the game's music system
		if (ModSettingGet("noita_kilpakentta.music_engine") or "loop") == "music_system" then ModRegisterMusicBank(bank) end
		log.info("music: bank registered")
	else
		log.info("music: no bank in this build (no arena music)")
	end
end

-- 0.3.20 (user 2026-12-07, "Custom Perks"): the mod's own perks join the game's perk list - the game's perk pickup, its
-- HUD icons and Entangled Worlds' perk sync treat them like its own (files/scripts/perks/custom_perk_defs.lua).
ModLuaFileAppend("data/scripts/perks/perk_list.lua", "mods/noita_kilpakentta/files/scripts/perks/perk_list_append.lua")

if ModIsEnabled("quant.ew") then
	ModLuaFileAppend("mods/quant.ew/files/api/extra_modules.lua", "mods/noita_kilpakentta/files/ew_module.lua")
	log.info("Entangled Worlds detected - registered the Kilpakentta EW module")
end

-- Standalone driver. If EW is connected, its module already ran app.init("ew") during OnModInit and these callbacks
-- stay idle. If EW is disabled - or enabled but not connected to its proxy - they run the app in standalone mode.
local app = dofile_once("mods/noita_kilpakentta/files/scripts/core/app.lua")

local function standalone_active()
	if app.mode == nil then
		-- EW enabled and (as far as we can tell) connected: its hooks drive the app - never run both.
		if ModIsEnabled("quant.ew") and not (net and net.connect_failed) then return false end
		app.init("standalone")
		log.info("standalone mode: solo testing, no networking")
	end
	return app.mode == "standalone"
end

function OnPlayerSpawned(player_entity)
	if standalone_active() then app.on_local_player_spawn(player_entity) end
end

function OnWorldPostUpdate()
	if standalone_active() then
		app.on_world_update()
		app.on_world_update_host() -- standalone: this client is the host
		log.rethrow_pending()       -- new errors -> logger.txt, once each (see core/log.lua)
	end
end

-- PvP picks are kept out of permanent unlock progress by fight_client.lua (no_progress_flags_* at the first fight).
