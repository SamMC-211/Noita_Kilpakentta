-- The shield indicator under the hotbar (user design 2026-12-02), shown during fights (hidden while the inventory is
-- open): a small dark tile with the Shield perk's icon (drawn by path). It deliberately does NOT reuse the hotbar's
-- slot art, so it never looks like - or gets mistaken for - one of the game's own slots.
--   ready     bright icon, the key next to it ("Q" by default)
--   cooldown  dimmed icon under a dark curtain that shrinks as the cooldown runs out, seconds left next to it
--   up        blue frame while the shield is raised; "reflected!" after a successful parry
local gui_util = dofile_once("mods/noita_kilpakentta/files/scripts/ui/gui.lua")

local M = {}

M.X, M.Y = 20, 50           -- GUI coordinates: under the left end of the hotbar
M.SIZE = 20                 -- the tile (0.3.20: the dev panel lines up under it)
local ICON = "data/ui_gfx/perk_icons/shield.png"   -- 16 x 16
local SIZE = M.SIZE

-- st = shield.state(now)
function M.draw(gui, st)
	local x, y = M.X, M.Y
	local lit = st.up or st.reflected_recently
	-- tile + frame
	GuiZSetForNextWidget(gui, 6)
	gui_util.box(gui, 1, x, y, SIZE, SIZE, 0.08, 0.08, 0.12, 0.75)
	local fr, fg, fb = 0.35, 0.35, 0.42
	if lit then fr, fg, fb = 0.5, 0.8, 1 elseif st.ready then fr, fg, fb = 0.45, 0.75, 0.5 end
	GuiZSetForNextWidget(gui, 5)
	gui_util.rect_outline(gui, 10, x, y, x + SIZE, y + SIZE, fr, fg, fb, 1)
	-- icon (+ the cooldown curtain over it)
	GuiZSetForNextWidget(gui, 4)
	GuiImage(gui, 2, x + 2, y + 2, ICON, st.ready and 1 or 0.4, 1, 1)
	if not st.ready then
		local h = math.floor(16 * st.left / math.max(1, st.total) + 0.5)
		if h > 0 then
			GuiZSetForNextWidget(gui, 3)
			gui_util.box(gui, 3, x + 2, y + 2, 16, h, 0, 0, 0, 0.6)
		end
	end
	local label, r, g, b
	if st.up then
		label, r, g, b = "UP", 0.55, 0.85, 1
	elseif st.reflected_recently then
		label, r, g, b = "reflected!", 0.55, 0.85, 1
	elseif st.ready then
		label, r, g, b = st.key, 0.6, 1, 0.6
	else
		label, r, g, b = string.format("%.1f s", st.left / 60), 1, 0.8, 0.55
	end
	GuiColorSetForNextWidget(gui, r, g, b, 1)
	GuiText(gui, x + SIZE + 3, y + 6, label, 0.9)
end

return M
