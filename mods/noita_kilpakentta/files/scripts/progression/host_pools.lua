-- The host's draft pools for everyone's pool editor (0.3.20, user 2026-12-07: "Only host can change what perks spells
-- etc are able to show in the draft (if possible)"). The pool editor is the host's: a guest's editor shows the HOST's
-- pools, read-only (ui/pool_editor.lua). The picks themselves always used the host's pools (each pick carries its
-- pool); this only lets the others see them.
--   * The host's game sends its pool strings (protocol "pools") every SEND_EVERY frames, and right after an edit.
--   * Every game keeps the last ones it got.
-- Solo: nothing is sent - the editor shows this game's own pools.
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local spell_pool = dofile_once("mods/noita_kilpakentta/files/scripts/progression/spell_pool.lua")
local pools = dofile_once("mods/noita_kilpakentta/files/scripts/progression/pools.lua")

local M = {
	received = nil,        -- the host's last "pools" message (nil: none yet)
	received_frame = nil,
	dirty = true,          -- host: send at the next tick
	last_sent = -99999,
}
M.SEND_EVERY = 600

-- this game's own pool strings
function M.own()
	return {
		spells = spell_pool.load_string(),
		perks = pools.load_string(pools.PERKS),
		upgrades = pools.load_string(pools.UPGRADES),
		items = pools.load_string(pools.ITEMS),
		creatures = pools.load_string(pools.CREATURES),
		perks = config.read_perk_tuning(),     -- the custom perks' numbers (their settings window in the editor)
	}
end

-- the host changed a pool: the others hear of it at once
function M.mark_dirty() M.dirty = true end

-- host, every frame (multiplayer only)
function M.tick(app, now)
	if app.mode ~= "ew" or not app.net.is_host() then return end
	if M.dirty or now - M.last_sent >= M.SEND_EVERY then
		app.net.send(protocol.POOLS, M.own())
		M.dirty, M.last_sent = false, now
	end
end

-- every game (the host's own copy included - harmless)
function M.on_message(app, p)
	if type(p) ~= "table" then return end
	M.received, M.received_frame = p, GameGetFrameNum()
end

-- the host's pool strings as this game knows them: the host / solo its own, a guest the last ones received (or nil)
function M.host_strings(guest)
	if guest then return M.received end
	return M.own()
end

return M
