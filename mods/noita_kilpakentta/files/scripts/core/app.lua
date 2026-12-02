-- The Noita Kilpakentta "app": one object both run modes forward their hooks to.
--   EW mode        : files/ew_module.lua forwards EW hooks here.
--   standalone mode: init.lua forwards vanilla callbacks here (this client acts as host; no networking).
-- Systems (match controller, progression phase, UI...) are ticked from here as they get implemented.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local arena_preview = dofile_once("mods/noita_kilpakentta/files/scripts/dev/arena_preview.lua")

local App = {
	mode = nil,        -- "ew" | "standalone"
	net = nil,         -- ew_adapter (EW mode) or net_local (standalone): send/on/is_host/my_peer_id/players
	player = nil,      -- local player entity id
	frame = 0,
	settings = nil,    -- active lobby settings (copy of config.defaults until the lobby exists)
}

function App.init(mode)
	if App.mode ~= nil then return end -- dofile_once cache shared across both entry points
	App.mode = mode
	App.net = (mode == "ew") and dofile_once("mods/noita_kilpakentta/files/scripts/net/ew_adapter.lua")
		or dofile_once("mods/noita_kilpakentta/files/scripts/net/net_local.lua")
	App.settings = config.copy_defaults()
	log.info("app init (mode=%s, version=%s, protocol=%s)", mode, config.MOD_VERSION, config.PROTOCOL)
end

function App.on_local_player_spawn(player_entity)
	App.player = player_entity
	log.info("local player spawned: %s", player_entity)
	if ModSettingGet("noita_kilpakentta.dev_mode") then
		arena_preview.enable()
	end
	-- TODO(Phase 1): player_util.prepare_for_match(player) - death interception, herd, polymorph protection
end

-- Every frame, every client.
function App.on_world_update()
	App.frame = App.frame + 1
	if ModSettingGet("noita_kilpakentta.dev_mode") then
		arena_preview.enable()
		arena_preview.update()
	end
	-- TODO(Phase 1+): client-side systems (HUD, progression UI, local player rules)
end

-- Every frame, host only (in standalone mode the single client is the host).
function App.on_world_update_host()
	-- TODO(Phase 3): match_controller.tick()
end

function App.on_new_player_seen(peer_id, player_count)
	log.info("player seen: %s (count %s)", peer_id, player_count)
end

return App
