-- Entangled Worlds extra module for Noita Kilpakentta.
-- Loaded by EW during its OnModInit (we appended this file to mods/quant.ew/files/api/extra_modules.lua).
-- Every function in the returned table whose name starts with "on_" becomes an EW hook (EW docs/hooks.md).
-- Keep this file thin: it only forwards hooks to the shared app, so standalone mode and EW mode run the same code.

local ew_api = dofile_once("mods/quant.ew/files/api/ew_api.lua")
local app = dofile_once("mods/noita_kilpakentta/files/scripts/core/app.lua")
local adapter = dofile_once("mods/noita_kilpakentta/files/scripts/net/ew_adapter.lua")

-- RPCs MUST be defined here, at load time, in a fixed order (ids are positional). See scripts/net/protocol.lua.
adapter.bind(ew_api.new_rpc_namespace("noita_kilpakentta"), ew_api)
app.init("ew")

local module = {}

function module.on_late_init()
	adapter.on_late_init()
end

function module.on_local_player_spawn(my_player)
	app.on_local_player_spawn(my_player.entity)
	adapter.send_hello() -- version handshake (RPCs work only after the local player spawned)
end

function module.on_world_update()
	app.on_world_update()
end

function module.on_world_update_host()
	app.on_world_update_host()
end

function module.on_new_player_seen(new_playerdata, player_count)
	app.on_new_player_seen(new_playerdata and new_playerdata.peer_id, player_count)
end

return module
