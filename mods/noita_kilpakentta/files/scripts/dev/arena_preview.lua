-- Developer panel: preview arenas in-game. Enabled by the "Developer tools" mod setting.
--   * pick an arena (prev/next), "Stamp here" places it above the player and teleports you to spawn 1
--   * "Re-stamp" resets the terrain at the same spot; S1..Sn buttons teleport to each spawn
--   * spawn points are labelled in the world while the arena is loaded
-- Works in standalone mode (EW disabled) and in EW mode (stamped terrain then syncs to peers - fine for tests).
-- After re-importing a PNG, restart the run (or press Ctrl+R in noita_dev.exe) if the game shows the old image.
local registry = dofile_once("mods/noita_kilpakentta/files/scripts/arena/arena_registry.lua")
local loader = dofile_once("mods/noita_kilpakentta/files/scripts/arena/arena_loader.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")

local M = { enabled = false, index = 1, origin = nil, gui = nil, collapsed = false }

function M.enable()
	M.enabled = true
end

local function current()
	local list = registry.list()
	if #list == 0 then return nil, 0 end
	if M.index < 1 or M.index > #list then M.index = 1 end
	return list[M.index], #list
end

local function goto_spawn(arena, i)
	local p = putil.get_local_player()
	if not p or not M.origin then return end
	local x, y = loader.spawn_world_pos(arena, M.origin.x, M.origin.y, i)
	putil.teleport(p, x, y)
	putil.protect(p, 120)
end

local function stamp_here(arena)
	local p = putil.get_local_player()
	if not p then return end
	local px, py = EntityGetTransform(p)
	M.origin = { x = math.floor(px - arena.width / 2), y = math.floor(py - arena.height - 64), id = arena.id }
	loader.stamp(arena, M.origin.x, M.origin.y)
	log.info("dev: stamped '%s' at %s,%s", arena.id, M.origin.x, M.origin.y)
	goto_spawn(arena, 1)
end

local function world_to_gui(gui, wx, wy)
	local cx, cy, cw, ch = GameGetCameraBounds()
	local gw, gh = GuiGetScreenDimensions(gui)
	return (wx - cx) / cw * gw, (wy - cy) / ch * gh
end

function M.update()
	if not M.enabled then return end
	if M.gui == nil then M.gui = GuiCreate() end
	local gui = M.gui
	GuiStartFrame(gui)
	GuiIdPushString(gui, "nk_dev_arena_preview")
	local x, y = 4, 80
	if GuiButton(gui, 1, x, y, M.collapsed and "[+] Noita Kilpakentta dev" or "[-] Noita Kilpakentta dev") then
		M.collapsed = not M.collapsed
	end
	if not M.collapsed then
		local arena, count = current()
		if arena == nil then
			GuiText(gui, x, y + 12, "No arenas - run: tools\\arena\\generate.py --all")
		else
			GuiText(gui, x, y + 12, string.format("Arena %d/%d: %s  (%dx%d, %d spawns)",
				M.index, count, arena.name, arena.width, arena.height, #arena.spawns))
			if GuiButton(gui, 2, x, y + 24, "< prev") then M.index = M.index - 1; if M.index < 1 then M.index = count end end
			if GuiButton(gui, 3, x + 48, y + 24, "next >") then M.index = M.index + 1; if M.index > count then M.index = 1 end end
			if GuiButton(gui, 4, x, y + 36, "Stamp here + go to spawn 1") then stamp_here(arena) end
			if M.origin and M.origin.id == arena.id then
				if GuiButton(gui, 5, x, y + 48, "Re-stamp (reset terrain)") then loader.stamp(arena, M.origin.x, M.origin.y) end
				for i = 1, #arena.spawns do
					if GuiButton(gui, 10 + i, x + (i - 1) * 22, y + 60, "S" .. i) then goto_spawn(arena, i) end
				end
				for i, s in ipairs(arena.spawns) do
					local gx, gy = world_to_gui(gui, M.origin.x + s.x, M.origin.y + s.y)
					GuiText(gui, gx - 4, gy - 22, "S" .. i)
				end
			end
		end
	end
	GuiIdPop(gui)
end

return M
