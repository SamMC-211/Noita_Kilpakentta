-- Shared GUI helpers (Noita's GUI is immediate-mode: redraw every frame with stable widget ids).
local M = {}
M.PIXEL = "mods/noita_kilpakentta/files/ui_gfx/pixel.png"   -- 1x1 white, scaled into lines/boxes

-- GUI_OPTION.NonInteractive (data/scripts/lib/utilities.lua): a widget drawn with it never takes the mouse. Without it
-- any image or text under the cursor swallows the click and the wand doesn't fire (0.3.8 bug report: the orb row at
-- the top, the closing zone's edge). Whatever only shows something is drawn this way; only real buttons catch clicks.
M.NON_INTERACTIVE = (GUI_OPTION and GUI_OPTION.NonInteractive) or 2

-- the next widget only shows something
function M.passive_next(gui)
	GuiOptionsAddForNextWidget(gui, M.NON_INTERACTIVE)
end

-- world pixels -> GUI coordinates (uses the current camera rectangle)
function M.world_to_gui(gui, wx, wy)
	local cx, cy, cw, ch = GameGetCameraBounds()
	local gw, gh = GuiGetScreenDimensions(gui)
	return (wx - cx) / cw * gw, (wy - cy) / ch * gh
end

-- solid rectangle (GUI coords) in a colour
function M.box(gui, id, x, y, w, h, r, g, b, a)
	if w <= 0 or h <= 0 then return end
	GuiColorSetForNextWidget(gui, r, g, b, 1)
	GuiImage(gui, id, x, y, M.PIXEL, a or 1, w, h)
end

function M.rect_outline(gui, id_base, x1, y1, x2, y2, r, g, b, a, thickness)
	local t = thickness or 1
	M.box(gui, id_base, x1, y1, x2 - x1, t, r, g, b, a)
	M.box(gui, id_base + 1, x1, y2 - t, x2 - x1, t, r, g, b, a)
	M.box(gui, id_base + 2, x1, y1, t, y2 - y1, r, g, b, a)
	M.box(gui, id_base + 3, x2 - t, y1, t, y2 - y1, r, g, b, a)
end

-- text centred horizontally on the screen at height y
function M.text_centered(gui, y, text, r, g, b, scale)
	local sw = GuiGetScreenDimensions(gui)
	local tw = GuiGetTextDimensions(gui, text, scale or 1)
	if r then GuiColorSetForNextWidget(gui, r, g, b, 1) end
	GuiText(gui, (sw - tw) / 2, y, text, scale or 1)
end

function M.fmt_time(frames)
	local s = math.max(0, math.ceil(frames / 60))
	return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

return M
