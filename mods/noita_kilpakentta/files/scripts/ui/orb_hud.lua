-- Match progress during fights (0.3.5, user choice "top centre, under the timer"): one row of small round orbs per
-- participant - completed orbs solid, the current one built piece by piece, empty slots up to the orbs that win the
-- match. Your own row first and blue, everyone else's red. Replaces the 0.3.4 text scoreboard.
-- 0.3.18 (user: "Make it so the rounds won UI element only shows briefly at the start of a round before going away,
-- and also show it when hitting tab"):
--   * at the top centre only during the countdown and SHOW_AFTER frames after FIGHT!, then it fades out;
--   * Tab (Noita's inventory key - also while the inventory is open, whatever key opened it): a framed scoreboard at
--     the bottom centre, where the open inventory leaves room (it covers the top of the screen).
-- 0.3.20 (user, screenshot noita_B3sR2Qdl7g: "Move where the orb menu shows when a player is tabbed into their wands it
-- is blocked by the bigger wand UI, move the rounds won over to the right"): with the inventory open the scoreboard
-- sits at the bottom right - right of the open wand panels (a 16-slot wand reaches x ~350) and left of the perk names
-- the game lists down the right edge (they start at x ~535). Bottom centre stays for Tab held without the inventory.
local orb_gfx = dofile_once("mods/noita_kilpakentta/files/scripts/ui/orb_gfx.lua")
local W = dofile_once("mods/noita_kilpakentta/files/scripts/ui/widgets.lua")

local M = {}
M.Y = 38                 -- below the timer and the countdown lines (hud.lua: y 16 and 27)
M.SHOW_AFTER = 180       -- frames after FIGHT! the top rows stay
M.FADE = 30              -- frames they take to fade out
M.KEY_TAB = 43           -- data/scripts/debug/keycodes.lua: Key_TAB
M.bottom = nil           -- the top rows' bottom edge this frame (nil: not shown) - the FIGHT! banner goes under it
-- 0.3.20: the scoreboard's corner while the inventory is open (GUI units, 640 x 360 at 16:9)
M.INV_RIGHT = 108        -- its right edge this far from the screen's right edge (the perk names start ~105 from it)
M.INV_BOTTOM = 8         -- its bottom edge this far from the screen's bottom
M.INV_WANDS_X = 356      -- left of this, the open wand panels reach down to y INV_WANDS_Y
M.INV_WANDS_Y = 258

-- participants in display order (you first) with their label and orb colour
function M.rows(app, snap)
	local me = app.net.my_peer_id()
	local rows = {}
	for _, p in ipairs(snap.participants or {}) do
		local label
		if p == me then label = "You"
		elseif p == "sparring" then label = "Sparring"
		else label = app.net.peer_name(p) or tostring(p) end
		if #label > 14 then label = string.sub(label, 1, 13) .. "." end
		local row = { id = p, label = label, colour = (p == me) and "blue" or "red" }
		if p == me then table.insert(rows, 1, row) else table.insert(rows, row) end
	end
	return rows
end

-- the rows at (x0, y0), scale s; returns the bottom edge
local function draw_rows(gui, app, snap, rows, x0, y0, scale, alpha, prefix, z)
	local need = math.max(1, snap.rounds_to_win or 5)
	local ow, oh = orb_gfx.W * scale, orb_gfx.H * scale
	local step = ow - 2 * scale
	local row_h = oh - 4 * scale
	for i, r in ipairs(rows) do
		local y = y0 + (i - 1) * row_h
		local tw = GuiGetTextDimensions(gui, r.label, 0.75)
		local c = (r.colour == "blue") and { 0.6, 0.85, 1, alpha } or { 1, 0.6, 0.6, alpha }
		W.text(gui, x0 - tw - 3, y + oh * 0.62, r.label, c, 0.75, z and (z - 1) or nil)
		for k = 1, need do
			local st = orb_gfx.state_of(snap, r.id, k)
			st.colour, st.alpha, st.z = r.colour, alpha, z
			orb_gfx.draw(gui, prefix .. i .. "_" .. k, x0 + (k - 1) * step, y, scale, st)
		end
	end
	return y0 + #rows * row_h + 4 * scale
end

-- the top rows' alpha now: 1 in the countdown, then fading out after FIGHT!; 0 = hidden
local function top_alpha(fight, now)
	if not fight then return 0 end
	if fight.phase == "countdown" then return 1 end
	if fight.phase == "live" and fight.live_frame then
		local t = now - fight.live_frame - M.SHOW_AFTER
		if t <= 0 then return 1 end
		return math.max(0, 1 - t / M.FADE)
	end
	return 0
end

-- Tab: held (InputIsKeyDown) or the inventory open (Tab opens it in Noita)
function M.tab_held(inventory_open)
	return inventory_open or (InputIsKeyDown and InputIsKeyDown(M.KEY_TAB)) or false
end

-- ctx = { fight = fight_client.fight, now = frame, tab = bool, inventory = bool (0.3.20: the inventory is open) }
function M.draw(gui, app, snap, ctx)
	M.bottom = nil
	if not snap or not snap.participants or #snap.participants == 0 then return end
	local rows = M.rows(app, snap)
	local need = math.max(1, snap.rounds_to_win or 5)
	local sw, sh = GuiGetScreenDimensions(gui)
	GuiIdPushString(gui, "nk_orb_hud")
	if ctx.tab then
		-- the scoreboard at the bottom centre, in a frame
		local scale = (#rows <= 2) and 0.6 or 0.5
		if need > 7 then scale = scale * 7 / need end
		local step = (orb_gfx.W - 2) * scale
		local row_h = (orb_gfx.H - 4) * scale
		local label_w = 0
		for _, r in ipairs(rows) do label_w = math.max(label_w, GuiGetTextDimensions(gui, r.label, 0.75)) end
		local title = string.format("Round %d - first to %d orbs - %d fight win(s) per orb", snap.round_no or 1, need,
			snap.points_to_win or 4)
		local tw = GuiGetTextDimensions(gui, title)
		local inner_w = math.max(tw, label_w + 6 + need * step)
		local pw = math.floor(inner_w + 2 * W.PAD + 0.5)
		local ph = math.floor(W.LINE + 4 + #rows * row_h + 4 * scale + 2 * W.PAD + 0.5)
		local px, py = math.floor((sw - pw) / 2), sh - ph - 40
		if ctx.inventory then
			-- bottom right; a tall board (3-4 players) that would reach up beside the wand panels moves right of them
			px, py = sw - M.INV_RIGHT - pw, sh - M.INV_BOTTOM - ph
			if py < M.INV_WANDS_Y and px < M.INV_WANDS_X then px = math.min(M.INV_WANDS_X, sw - 40 - pw) end
		end
		W.frame(gui, 1, px, py, pw, ph, 0.95, false, 12)
		W.text(gui, px + W.PAD + math.floor((inner_w - tw) / 2), py + W.PAD, title, W.C.title, 1, 10)
		local x0 = px + W.PAD + label_w + 6 + math.floor((inner_w - (label_w + 6 + need * step)) / 2)
		draw_rows(gui, app, snap, rows, x0, py + W.PAD + W.LINE + 4 - 6 * scale, scale, 1, "t", 10)
	else
		local alpha = top_alpha(ctx.fight, ctx.now)
		if alpha > 0.01 then
			local scale = (#rows <= 2) and 0.5 or 0.4
			if need > 7 then scale = scale * 7 / need end
			local step = orb_gfx.W * scale - 2 * scale
			local x0 = math.floor((sw - need * step) / 2 + 0.5)
			M.bottom = draw_rows(gui, app, snap, rows, x0, M.Y, scale, alpha, "h", nil)
		end
	end
	GuiIdPop(gui)
end

return M
