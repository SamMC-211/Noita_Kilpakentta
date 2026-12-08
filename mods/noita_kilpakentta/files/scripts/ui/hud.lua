-- In-fight HUD: fight number + timer / countdown / sudden death / result at the top centre, kill feed at the right.
-- 0.3.18 (user: "make sure UI pieces aren't overlapping"):
--   * the lines sit on a translucent dark backing (readable over a busy arena);
--   * the second line (y 27) carries "Starting in N" in the countdown and, once the fight is live, the spectator /
--     watcher note (it used to sit at y 38 - on the first orb row);
--   * "FIGHT!" is drawn here, under the orb rows (ui/orb_hud.lua: M.bottom) - the game's GamePrintImportant banner
--     landed on top of them;
--   * the kill feed is right-aligned at FEED_RIGHT - clear of Noita's perk and status icon column at the right edge
--     (it used to run under those icons) - each line on its own backing.
-- 0.3.20 (user, screenshot noita_B3sR2Qdl7g: "move the fight timer over to the side when a player is tabbed as well as
-- that UI is also getting covered"): while the inventory is open the top lines are right-aligned at the top right,
-- under the game's health / levitation / gold block (y INV_Y) - the open inventory's spell row covers the top centre.
local W = dofile_once("mods/noita_kilpakentta/files/scripts/ui/widgets.lua")
local gui_util = dofile_once("mods/noita_kilpakentta/files/scripts/ui/gui.lua")
local orb_hud = dofile_once("mods/noita_kilpakentta/files/scripts/ui/orb_hud.lua")

local M = {}
M.Y1, M.Y2 = 16, 27
M.FEED_RIGHT = 64          -- the kill feed's right edge, this far from the screen's right edge
M.FEED_Y = 62
M.BANNER_TIME = 70         -- frames "FIGHT!" shows
M.INV_RIGHT = 16           -- 0.3.20, inventory open: the lines' right edge this far from the screen's right edge
M.INV_Y = 55               -- under the gold line; the game's status effects ("Wet") start at y ~73

local side = false          -- this frame: the inventory is open, the lines go to the top right

local function centered(gui, id, y, s, c, scale)
	local sw = GuiGetScreenDimensions(gui)
	local tw, th = W.size(gui, s, scale)
	local x = math.floor((sw - tw) / 2)
	if side then
		x = sw - M.INV_RIGHT - tw
		y = M.INV_Y + ((y == M.Y2) and 11 or 0)
	end
	W.backing(gui, id, x - 4, y - 2, tw + 8, th + 3, 0.45 * (c[4] or 1))
	W.text(gui, x, y, s, c, scale)
end

local draw_lines

-- inventory_open (0.3.20): the open inventory covers the top centre - the lines go to the top right
-- monster_text, monster_color (0.3.31): a Monstrous Return creature's clock (perks/custom_perks.lua monster_line), on the
-- second line while the fight is live (that line is free then unless you spectate)
local monster = nil
function M.draw(gui, app, client, now, inventory_open, monster_text, monster_color)
	if not client.fight then return end
	side = inventory_open == true
	monster = monster_text and { monster_text, monster_color or W.C.warn } or nil
	GuiIdPushString(gui, "nk_hud_lines")           -- its own ids (the closing zone draws in the same scope)
	draw_lines(gui, app, client, now)
	GuiIdPop(gui)
	side = false
end

draw_lines = function(gui, app, client, now)
	local f = client.fight
	if f.phase == "countdown" then
		local left = f.countdown_end - now
		-- 0.3.10: say so when this match was started on one map ("new match on this map" - every fight is on it)
		local locked = f.t and f.t.arena_fixed and f.t.arena_fixed ~= ""
		centered(gui, 1, M.Y1, string.format("Fight %d - %s%s", f.n, f.arena.name,
			locked and "  (map locked for this match)" or ""), W.C.text)
		if f.watching then
			centered(gui, 2, M.Y2, "You watch this one - you join the match at the next round", W.C.warn)
		else
			centered(gui, 2, M.Y2, left > 0 and ("Starting in " .. math.ceil(left / 60)) or "Loading arena...", W.C.warn)
		end
	elseif f.phase == "live" then
		if f.sd_start and now >= f.sd_start then
			centered(gui, 1, M.Y1, "SUDDEN DEATH - the zone is closing!", { 1, 0.3, 0.3 })
		else
			centered(gui, 1, M.Y1, string.format("Fight %d   %s", f.n, gui_util.fmt_time((f.sd_start or now) - now)), W.C.text)
		end
		if client.spectating then
			centered(gui, 2, M.Y2, f.watching and "You watch this one - you join the match at the next round"
				or "Eliminated - spectating until the next fight", W.C.bad)
		elseif monster then
			centered(gui, 2, M.Y2, monster[1], monster[2])
		end
		-- FIGHT!, big, under the orb rows (they show for a few seconds after it)
		local t = f.live_frame and (now - f.live_frame) or M.BANNER_TIME
		if t < M.BANNER_TIME and not f.watching then
			local a = math.min(1, (M.BANNER_TIME - t) / 20)
			local y = math.max(M.Y2 + 14, (orb_hud.bottom or 0) + 6)
			local sw = GuiGetScreenDimensions(gui)
			local s = "FIGHT!"
			local tw = W.size(gui, s, 2)
			W.text(gui, math.floor((sw - tw) / 2), y, s, { 1, 0.86, 0.45, a }, 2)
		end
	elseif f.phase == "over" then
		centered(gui, 1, M.Y1, client.result or "Fight over", W.C.good)
	end
	-- kill feed (top right, fades after 8 s)
	local sw = GuiGetScreenDimensions(gui)
	local fy = M.FEED_Y
	for i, item in ipairs(client.feed) do
		local age = now - item.frame
		if age < 480 then
			local a = math.min(1, (480 - age) / 40)
			local tw, th = W.size(gui, item.text)
			local x = sw - M.FEED_RIGHT - tw
			W.backing(gui, 10 + i, x - 3, fy - 1, tw + 6, th + 2, 0.45 * a)
			W.text(gui, x, fy, item.text, { 1, 0.82, 0.8, a })
			fy = fy + 11
		end
	end
end

return M
