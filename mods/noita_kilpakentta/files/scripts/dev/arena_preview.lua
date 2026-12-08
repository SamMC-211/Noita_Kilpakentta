-- Dev panel "Arenas" tab: preview arenas anywhere in the world and pick one for the next test fight.
--   * prev/next selects an arena; "Use for next fight" makes the Fight tab offer it
--   * "Stamp here" places it above you and teleports you to spawn 1; "Re-stamp" resets dug terrain;
--     S1..Sn teleport to each spawn; spawn points are labelled in the world
-- After re-importing a PNG, restart the run (or press Ctrl+R in noita_dev.exe) if the game shows the old image.
local registry = dofile_once("mods/noita_kilpakentta/files/scripts/arena/arena_registry.lua")
local loader = dofile_once("mods/noita_kilpakentta/files/scripts/arena/arena_loader.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local gui_util = dofile_once("mods/noita_kilpakentta/files/scripts/ui/gui.lua")
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local orbs = dofile_once("mods/noita_kilpakentta/files/scripts/arena/orbs.lua")
local fountains = dofile_once("mods/noita_kilpakentta/files/scripts/arena/fountains.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local mcontrol = dofile_once("mods/noita_kilpakentta/files/scripts/match/match_controller.lua")
local W = dofile_once("mods/noita_kilpakentta/files/scripts/ui/widgets.lua")

local M = { index = 1, origin = nil, selected = nil, app = nil }

local function app_is_host()
	return M.app == nil or M.app.net == nil or M.app.net.is_host()
end

local function current()
	local list = registry.list()
	if #list == 0 then return nil, 0 end
	if M.index < 1 or M.index > #list then M.index = 1 end
	return list[M.index], #list
end

function M.selected_id()
	return M.selected
end

-- heal fountains run non-stop in a preview (strength from Mod Settings)
local function preview_fountains(arena)
	local tag = M.app and M.app.net and M.app.net.LOCAL_ONLY_TAG
	fountains.prepare(arena, M.origin.x, M.origin.y, config.read_tuning(), tag)
	fountains.open(nil, false)
end

local function goto_spawn(arena, i)
	local p = putil.get_local_player()
	if not p or not M.origin then return end
	local x, y = loader.spawn_world_pos(arena, M.origin.x, M.origin.y, i)
	putil.teleport(p, x, y)
	putil.protect(p, 120)
end

-- designed arenas: above you; wild arenas: a frame centred ON you (around the terrain you are standing in)
local function stamp_here(arena)
	local p = putil.get_local_player()
	if not p then return end
	local px, py = EntityGetTransform(p)
	if loader.is_wild(arena) then
		M.origin = { x = math.floor(px - arena.width / 2), y = math.floor(py - arena.height / 2), id = arena.id }
	else
		M.origin = { x = math.floor(px - arena.width / 2), y = math.floor(py - arena.height - 64), id = arena.id }
	end
	loader.cleanup(arena, M.origin.x, M.origin.y)
	loader.stamp(arena, M.origin.x, M.origin.y)
	orbs.start(arena, M.origin.x, M.origin.y)
	preview_fountains(arena)
	-- dev preview: right next to you, so it is loaded - place everything at once
	loader.place_loaded(loader.pending_placements(arena, app_is_host()), M.origin.x, M.origin.y, true)
	log.info("dev: stamped '%s' at %s,%s", arena.id, M.origin.x, M.origin.y)
	goto_spawn(arena, 1)
end

-- draws the tab at (x, y), w wide (0.3.18: the dev panel's framed style, ui/widgets.lua); returns the next free y
function M.draw_tab(gui, app, x, y, w)
	M.app = app
	w = w or 230
	local arena, count = current()
	if arena == nil then
		W.text(gui, x, y, "No arenas - run: tools/arena/generate.py --all", W.C.warn)
		return y + W.LINE
	end
	W.text(gui, x, y, W.fit(gui, string.format("%d/%d  %s", M.index, count, arena.name), w), W.C.title)
	y = y + W.LINE
	y = W.paragraph(gui, x, y, w, string.format("%dx%d, %d spawns - id %s, tags %s%s", arena.width, arena.height,
		#arena.spawns, arena.id, table.concat(arena.tags or {}, ","),
		loader.is_wild(arena) and string.format(" (wild: %d world sites)", #(arena.sites or {})) or ""), W.C.dim)
	y = y + 2
	local cw = math.floor((w - 2 * W.GAP) / 3)
	if W.button(gui, 500, x, y, "< Prev", { w = cw }) then M.index = M.index - 1; if M.index < 1 then M.index = count end end
	if W.button(gui, 502, x + cw + W.GAP, y, "Next >", { w = cw }) then M.index = M.index + 1; if M.index > count then M.index = 1 end end
	local chosen = M.selected == arena.id
	if W.button(gui, 504, x + 2 * (cw + W.GAP), y, chosen and "Chosen" or "Choose", { w = cw, selected = chosen,
		tooltip = { "Use for the next test fight", "The Fight tab then offers a test fight on this arena (click again: off)." } }) then
		M.selected = chosen and nil or arena.id
	end
	y = y + W.BUTTON_H + 4
	if W.button(gui, 506, x, y, loader.is_wild(arena) and "Frame the terrain around me" or "Stamp it here", { w = w,
		tooltip = { "Preview", (loader.is_wild(arena) and "A frame around the terrain you stand in" or "The arena above you")
			.. ", then you go to spawn 1." } }) then
		stamp_here(arena)
	end
	y = y + W.BUTTON_H + 4
	-- a fresh match straight into fight 1, every fight on this map (host; drops the running match)
	if W.button(gui, 508, x, y, "New match on this map", { w = w, tooltip = { "New match on this map",
		"Drops the running match (no result), resets scores and orbs and starts fight 1 right away.\nEveryone keeps their wands and items. Every fight of that match is on this map." } }) then
		local ok, why = mcontrol.new_test_match(app, arena.id)
		if not ok then log.screen("New match: %s", why or "not possible right now") end
	end
	y = y + W.BUTTON_H + 4
	if M.origin and M.origin.id == arena.id then
		if W.button(gui, 510, x, y, "Re-stamp (reset the terrain)", { w = w }) then
			loader.stamp(arena, M.origin.x, M.origin.y)
			orbs.start(arena, M.origin.x, M.origin.y) -- the orbs are whole again
			preview_fountains(arena)
		end
		y = y + W.BUTTON_H + 4
		W.text(gui, x, y + 3, "Go to spawn", W.C.dim)
		local bx = x + W.size(gui, "Go to spawn") + 8
		for i = 1, #arena.spawns do
			if W.button(gui, 520 + i * 2, bx + (i - 1) * 27, y, "S" .. i, { w = 24 }) then goto_spawn(arena, i) end
		end
		y = y + W.BUTTON_H + 4
		for i, s in ipairs(arena.spawns) do
			local gx, gy = gui_util.world_to_gui(gui, M.origin.x + s.x, M.origin.y + s.y)
			GuiColorSetForNextWidget(gui, 1, 0.4, 1, 1)
			gui_util.passive_next(gui)              -- a label in the arena: shots aimed at it still fire
			GuiText(gui, gx - 4, gy - 22, "S" .. i)
		end
	end
	return y
end

return M
