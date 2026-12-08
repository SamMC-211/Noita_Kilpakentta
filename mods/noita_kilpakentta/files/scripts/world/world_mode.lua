-- The world check (0.3.9; user decision 2026-12-03: "one TRUE MAP that the players share"). Every game with the mod
-- runs the arena world - our empty void with the waiting room, the arena spots and small zones of real biomes
-- (init.lua always applies files/magic_numbers/arena_world.xml; the old "Normal world" option is gone).
-- A game that is NOT the arena world - an older save continued, a run started before the mod was on - must never be
-- touched: we don't build the waiting room into it, don't move the player, and tell the player to start a NEW GAME.
-- (0.3.8 decided this from the frame number at the first spawn - an Entangled Worlds client spawns late, so a fresh
-- run was taken for an old one: the friend got the waiting room of another world and the host's starts were refused.)
--
-- How we know: the run remembers the verdict (Globals nk_world_mode, saved with the run). A run without it is checked
-- on the ground: the strip right under the waiting room's stone ring is empty void in the arena world and solid earth
-- in the normal world (the forest surface is far above it). Three horizontal raytraces across it decide, once it has
-- streamed in. Nothing of ours is ever built there, and the wild-biome zones are thousands of pixels away.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")

local M = {
	state = nil,          -- nil = still checking | "arena" | "other"
	next_check = 0,
}
-- in the two chunk columns and the chunk row right below the player start (-50, 78): streamed in at once
M.PROBE_X1, M.PROBE_X2 = -320, 320
M.PROBE_YS = { 560, 640, 720 }      -- the lobby's ring ends at y 466 (world.lua: temple_y + temple_h + pad_y)

-- "arena" | "other" | "checking" (peer_info / status messages, dev panel)
function M.label()
	return M.state or "checking"
end

-- confirmed arena world: safe to build the waiting room, move the player, play
function M.ok()
	return M.state == "arena"
end

-- anything the mod builds goes into the arena world's layout - false only for a game we must not touch
function M.is_arena()
	return M.state ~= "other"
end

local function decide(state, why)
	M.state = state
	GlobalsSetValue("nk_world_mode", state == "arena" and "arena" or "normal")
	if state == "arena" then
		log.info("world: arena world (%s)", why)
	else
		log.warn("world: this game is NOT the arena world (%s) - nothing will be built into it", why)
	end
end

-- the probe strip has streamed in (or is still loading / far away)
function M.probe_loaded()
	local y1, y2 = M.PROBE_YS[1] - 8, M.PROBE_YS[#M.PROBE_YS] + 8
	return DoesWorldExistAt(M.PROBE_X1, y1, M.PROBE_X2, y2)
end

-- every frame, every client, until decided (cheap: a Globals read, then three raytraces once loaded)
function M.update(now)
	if M.state or now < M.next_check then return M.state end
	M.next_check = now + 15
	local saved = GlobalsGetValue("nk_world_mode", "")
	if saved == "arena" then
		M.state = "arena"
		log.info("world: arena world (remembered by this run)")
		return M.state
	elseif saved ~= "" then
		M.state = "other"
		log.warn("world: this run was made as a '%s' world - not the arena world", saved)
		return M.state
	end
	if not M.probe_loaded() then return nil end
	for _, y in ipairs(M.PROBE_YS) do
		if RaytraceSurfaces(M.PROBE_X1, y, M.PROBE_X2, y) then
			decide("other", string.format("solid ground under the waiting room at y %d", y))
			return M.state
		end
	end
	decide("arena", "the void under the waiting room is empty")
	return M.state
end

return M
