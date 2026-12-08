-- UI elements in the game's own style (0.3.18, user 2026-12-06: "The dev panel & the waiting room UI needs to be
-- cleaned up so it looks better like an actual addition to the game rather than hokey text. Create clean UI menu
-- elements to clean the visual aspect up for both of these areas").
--   * Frames and tabs are the game's own art, drawn by path: data/ui_gfx/decorations/9piece0_gray.png (dark, grey rim:
--     panels and buttons), 9piece0.png (gold rim: a hovered or chosen button), tab.png / tab_hovered.png /
--     tab_selected.png (57 x 20, the chosen one 22 high).
--   * A button's hit area is an invisible nine-piece that takes the mouse (GUI_OPTION.ForceFocusable; hover from
--     GuiGetPreviousWidgetInfo, the click from InputIsMouseButtonJustDown - Entangled Worlds' settings do the same),
--     so a click on a button never fires the wand. Everything else here only shows something (non-interactive): a
--     shot aimed across a panel still fires.
--   * Panels fit their contents: the frame is drawn first with the height the contents had last frame (immediate
--     mode), panel_end() records the new one.
-- Every widget takes a numeric id that is unique within the caller's GuiIdPush scope (a widget uses id and id + 1).
local gui_util = dofile_once("mods/noita_kilpakentta/files/scripts/ui/gui.lua")

local W = {}
W.FRAME = "data/ui_gfx/decorations/9piece0_gray.png"
W.FRAME_HOT = "data/ui_gfx/decorations/9piece0.png"
W.TAB = "data/ui_gfx/decorations/tab.png"
W.TAB_HOT = "data/ui_gfx/decorations/tab_hovered.png"
W.TAB_ON = "data/ui_gfx/decorations/tab_selected.png"
W.TAB_W, W.TAB_H = 57, 20
W.FOCUSABLE = (GUI_OPTION and GUI_OPTION.ForceFocusable) or 7
W.PAD = 6                 -- inside a panel's frame
W.GAP = 5                 -- between buttons
W.BUTTON_H = 15
W.LINE = 10               -- one line of text

-- depth (larger = deeper): panel frames at the back, then button frames, then text
W.Z = { panel = 40, hit = 39, button = 38, text = 36 }

-- colours { r, g, b }
W.C = {
	title = { 1, 0.86, 0.52 },    -- headings (the game's warm gold)
	text = { 0.93, 0.93, 0.93 },
	dim = { 0.62, 0.64, 0.70 },   -- secondary lines
	good = { 0.55, 1, 0.55 },
	bad = { 1, 0.52, 0.47 },
	warn = { 1, 0.80, 0.45 },
	accent = { 0.62, 0.85, 1 },
	button = { 0.95, 0.93, 0.88 },
	hot = { 1, 0.86, 0.45 },      -- a hovered button's label
	off = { 0.48, 0.48, 0.50 },   -- a disabled button
	rule = { 0.50, 0.46, 0.40 },
}

local function passive(gui)
	GuiOptionsAddForNextWidget(gui, gui_util.NON_INTERACTIVE)
end

function W.click_sound()
	local cx, cy = GameGetCameraPos()
	GamePlaySound("data/audio/Desktop/ui.bank", "ui/button_click", cx, cy)
end

-- ------------------------------------------------------------------------------------------- text
function W.size(gui, s, scale)
	return GuiGetTextDimensions(gui, s, scale or 1)
end

-- text that only shows something; c = { r, g, b[, a] }
function W.text(gui, x, y, s, c, scale, z)
	c = c or W.C.text
	GuiColorSetForNextWidget(gui, c[1], c[2], c[3], c[4] or 1)
	GuiZSetForNextWidget(gui, z or W.Z.text)
	passive(gui)
	GuiText(gui, x, y, s, scale or 1)
end

-- the longest start of `s` that fits in w pixels (with a "." when cut)
function W.fit(gui, s, w, scale)
	s = tostring(s or "")
	if W.size(gui, s, scale) <= w then return s end
	while #s > 1 and W.size(gui, s .. ".", scale) > w do s = s:sub(1, -2) end
	return s .. "."
end

-- `s` broken into lines of at most w pixels (at spaces; a word longer than a line is cut)
function W.wrap(gui, s, w, scale)
	local lines, cur = {}, ""
	for word in string.gmatch(tostring(s or ""), "%S+") do
		local try = (cur == "") and word or (cur .. " " .. word)
		if W.size(gui, try, scale) <= w then
			cur = try
		else
			if cur ~= "" then table.insert(lines, cur) end
			cur = W.fit(gui, word, w, scale)
		end
	end
	if cur ~= "" then table.insert(lines, cur) end
	if #lines == 0 then lines[1] = "" end
	return lines
end

-- wrapped lines from y downwards; returns the next free y
function W.paragraph(gui, x, y, w, s, c, scale)
	for _, l in ipairs(W.wrap(gui, s, w, scale)) do
		W.text(gui, x, y, l, c, scale)
		y = y + W.LINE
	end
	return y
end

-- ------------------------------------------------------------------------------------------- shapes
-- a translucent dark box behind HUD text over a busy arena (display only)
function W.backing(gui, id, x, y, w, h, alpha, z)
	GuiZSetForNextWidget(gui, z or (W.Z.text + 1))
	passive(gui)
	gui_util.box(gui, id, x, y, w, h, 0, 0, 0, alpha or 0.5)
end

-- the game's frame (display only); hot = the gold rim
function W.frame(gui, id, x, y, w, h, alpha, hot, z)
	GuiZSetForNextWidget(gui, z or W.Z.panel)
	passive(gui)
	GuiImageNinePiece(gui, id, x, y, w, h, alpha or 1, hot and W.FRAME_HOT or W.FRAME, hot and W.FRAME_HOT or W.FRAME)
end

-- a thin line across a panel
function W.rule(gui, id, x, y, w)
	GuiZSetForNextWidget(gui, W.Z.text + 1)
	passive(gui)
	gui_util.box(gui, id, x, y, w, 1, W.C.rule[1], W.C.rule[2], W.C.rule[3], 0.8)
end

-- an area that takes the mouse: hovered, left_clicked, right_clicked (an invisible frame, as in EW's settings)
function W.hit(gui, id, x, y, w, h)
	GuiOptionsAddForNextWidget(gui, W.FOCUSABLE)
	GuiZSetForNextWidget(gui, W.Z.hit)
	GuiImageNinePiece(gui, id, x, y, w, h, 0)
	local _, _, hovered = GuiGetPreviousWidgetInfo(gui)
	if not hovered then return false, false, false end
	return true, InputIsMouseButtonJustDown(1), InputIsMouseButtonJustDown(2)
end

-- ------------------------------------------------------------------------------------------- buttons
-- opts: w (default: fits the label), h, disabled, selected (gold rim), color (label), scale,
--       tooltip = { title, text } (shown on hover)
-- returns clicked, right_clicked, hovered, width
function W.button(gui, id, x, y, label, opts)
	opts = opts or {}
	local scale = opts.scale or 1
	local tw, th = W.size(gui, label, scale)
	local w = opts.w or (tw + 12)
	local h = opts.h or W.BUTTON_H
	local hovered, clicked, right = false, false, false
	if not opts.disabled then
		hovered, clicked, right = W.hit(gui, id, x, y, w, h)
		if hovered and opts.tooltip then GuiTooltip(gui, opts.tooltip[1] or label, opts.tooltip[2] or "") end
	end
	W.frame(gui, id + 1, x, y, w, h, opts.disabled and 0.55 or 1, hovered or opts.selected, W.Z.button)
	local c
	if opts.disabled then c = W.C.off
	elseif hovered then c = W.C.hot
	else c = opts.color or W.C.button end
	W.text(gui, x + math.floor((w - tw) / 2 + 0.5), y + math.floor((h - th) / 2 + 0.5), label, c, scale)
	if clicked or right then W.click_sound() end
	return clicked, right, hovered, w
end

-- a switch: "label: ON" (gold rim) / "label: OFF". Returns the new state, clicked, width.
function W.toggle(gui, id, x, y, label, on, opts)
	opts = opts or {}
	local o = { w = opts.w, disabled = opts.disabled, tooltip = opts.tooltip, selected = on,
		color = on and W.C.good or W.C.dim }
	local clicked, _, _, w = W.button(gui, id, x, y, label .. (on and ": ON" or ": OFF"), o)
	if clicked then return not on, true, w end
	return on, false, w
end

-- "label  [-] value [+]". Returns the new value, the width used. opts: disabled, tooltip, format (string.format
-- pattern for the value), label_w (fixed label column), step (0.3.20: the -/+ amount, default 1), shown (0.3.20: the
-- value as text, instead of format)
function W.stepper(gui, id, x, y, label, value, lo, hi, opts)
	opts = opts or {}
	local th = select(2, W.size(gui, label))
	local lw = opts.label_w or (W.size(gui, label) + 6)
	W.text(gui, x, y + math.floor((W.BUTTON_H - th) / 2 + 0.5), label, opts.disabled and W.C.dim or W.C.text)
	local bx = x + lw
	local v = value
	local minus = W.button(gui, id, bx, y, "-", { w = 15, disabled = opts.disabled or value <= lo, tooltip = opts.tooltip })
	local shown = opts.shown or string.format(opts.format or "%d", value)
	local vw = math.max(18, W.size(gui, shown) + 8)
	W.frame(gui, id + 2, bx + 17, y, vw, W.BUTTON_H, 1, false, W.Z.button)
	W.text(gui, bx + 17 + math.floor((vw - W.size(gui, shown)) / 2 + 0.5), y + math.floor((W.BUTTON_H - th) / 2 + 0.5),
		shown, opts.disabled and W.C.dim or W.C.title)
	local plus = W.button(gui, id + 4, bx + 19 + vw, y, "+", { w = 15, disabled = opts.disabled or value >= hi,
		tooltip = opts.tooltip })
	local step = opts.step or 1
	if minus then v = math.max(lo, value - step) end
	if plus then v = math.min(hi, value + step) end
	return v, lw + 34 + vw
end

-- the game's tabs in a row; list = { { key, label }, ... }. Returns the key clicked (nil: none) and the row's width.
function W.tabs(gui, id, x, y, list, current)
	local cx, picked = x, nil
	for i, t in ipairs(list) do
		local on = (t[1] == current)
		local hovered, clicked = W.hit(gui, id + i * 2, cx, y, W.TAB_W, W.TAB_H)
		GuiZSetForNextWidget(gui, W.Z.button)
		passive(gui)
		GuiImage(gui, id + i * 2 + 1, cx, on and (y - 2) or y, on and W.TAB_ON or (hovered and W.TAB_HOT or W.TAB), 1, 1, 1)
		local tw, th = W.size(gui, t[2])
		local c = on and W.C.title or (hovered and W.C.hot or W.C.dim)
		W.text(gui, cx + math.floor((W.TAB_W - tw) / 2 + 0.5), y + math.floor((W.TAB_H - th) / 2 + 0.5) - (on and 1 or 0), t[2], c)
		if clicked and not on then
			picked = t[1]
			W.click_sound()
		end
		cx = cx + W.TAB_W + 1
	end
	return picked, cx - x
end

-- ------------------------------------------------------------------------------------------- panels
local heights = {}

-- Draws the panel's frame (its height = what its contents needed last frame) and returns where the contents start.
-- key: the panel's name; opts: alpha, min_h
function W.panel_begin(gui, key, id, x, y, w, opts)
	opts = opts or {}
	local h = math.max(opts.min_h or 20, heights[key] or opts.min_h or 40)
	W.frame(gui, id, x, y, w, h, opts.alpha or 0.96, false, W.Z.panel)
	return x + W.PAD, y + W.PAD
end

-- the contents ended at bottom_y: the frame's height from the next frame on
function W.panel_end(key, top_y, bottom_y)
	heights[key] = math.floor(bottom_y - top_y + W.PAD + 0.5)
end

function W.panel_height(key)
	return heights[key]
end

-- a title line with a rule under it; returns the next free y
function W.title(gui, id, x, y, w, s, right_text)
	W.text(gui, x, y, s, W.C.title)
	if right_text and right_text ~= "" then
		local rw = W.size(gui, right_text)
		W.text(gui, x + w - rw, y, right_text, W.C.dim)
	end
	W.rule(gui, id, x, y + W.LINE + 2, w)
	return y + W.LINE + 6
end

return W
