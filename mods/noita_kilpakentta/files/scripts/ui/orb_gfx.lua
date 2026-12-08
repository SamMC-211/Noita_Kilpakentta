-- One round orb in the GUI (0.3.5; user choices: the game's own orbs, "flame until complete", your orbs blue /
-- everyone else's red):
--   * still being built: the game's flaming orb (data/items_gfx/orbs/orb.png / orb_red.png through our sprite XMLs in
--     files/ui_gfx/orbs - read by path, animated) with a translucent dark disc over the part of its inside not built
--     yet, so the flame and the white rim outline the empty part
--   * complete: the game's flameless orb (orb_picked.png); an opponent's gets a translucent red disc on top
-- 0.3.11 (user: "split the orbs into quarters when winning"): the pieces are slices of the circle, filled clockwise
-- from the bottom - with 4 fight wins per orb the bottom-left, top-left, top-right, then bottom-right quarter; with 2
-- the left half, then the right half, as before (0.3.5-0.3.10 cut the circle into vertical strips).
-- The dark/red discs are drawn as 1-pixel-wide boxes (vertical runs of pixels) from the mod's 1x1 white pixel.
-- tools/ui/make_orb_gfx.py draws the same shapes into the masks of the orbs over the waiting-room statues.
local gui_util = dofile_once("mods/noita_kilpakentta/files/scripts/ui/gui.lua")

local M = {}
M.W, M.H = 40, 50                       -- the vanilla orb frame
M.CX, M.CY, M.RIN = 19.5, 35.5, 9.6     -- circle centre and inside radius (inside the white rim), in frame pixels
M.FLAME = {
	blue = "mods/noita_kilpakentta/files/ui_gfx/orbs/orb_blue.xml",
	red = "mods/noita_kilpakentta/files/ui_gfx/orbs/orb_red.xml",
}
M.DONE = "data/items_gfx/orbs/orb_picked.png"
M.LOOP = 2                              -- GUI_RECT_ANIMATION_PLAYBACK.Loop (data/scripts/lib/utilities.lua)
M.DARK = { 0.07, 0.06, 0.10, 0.80 }
M.RED = { 0.86, 0.16, 0.20, 0.74 }
M.WHITE = { 1, 1, 1, 0.9 }

local TAU = 2 * math.pi

-- Where a pixel of the frame lies on the orb: nil outside the inside circle, else its clockwise sweep from straight
-- down (6 o'clock), 0..1 - 0.25 = 9 o'clock, 0.5 = 12, 0.75 = 3. Piece k of n (1 = the first) is [(k-1)/n, k/n). A
-- pixel on a dividing line belongs to the piece that starts there, so all 4 quarters have the same number of pixels.
function M.sweep(x, y)
	local dx, dy = x + 0.5 - M.CX, y + 0.5 - M.CY
	if dx * dx + dy * dy > M.RIN * M.RIN then return nil end
	local a = math.atan2(-dx, dy)
	if a < 0 then a = a + TAU end
	return math.min(a / TAU, 0.999999)
end

local RUNS = {}

-- the inside pixels of pieces k0+1 .. k1 (of n) as vertical runs { x, top, h }, computed once per range
local function runs(k0, k1, n)
	if k0 <= 0 and k1 >= n then k0, k1, n = 0, 1, 1 end            -- the whole inside: one shared list
	local key = k0 .. "_" .. k1 .. "_" .. n
	if RUNS[key] then return RUNS[key] end
	local list, f0, f1 = {}, k0 / n, k1 / n
	for x = 0, M.W - 1 do
		local top = nil
		for y = 0, M.H do                                            -- one row past the end closes an open run
			local f = (y < M.H) and M.sweep(x, y) or nil
			local inside = f ~= nil and f >= f0 and f < f1
			if inside and not top then
				top = y
			elseif not inside and top then
				table.insert(list, { x = x, top = top, h = y - top })
				top = nil
			end
		end
	end
	RUNS[key] = list
	return list
end

-- pieces k0+1 .. k1 of n in colour c (alpha c[4] * a), at depth z
local function cover(gui, id_base, x, y, scale, k0, k1, n, c, a, z)
	if a <= 0.004 or k1 <= k0 then return end
	for i, r in ipairs(runs(k0, k1, n)) do
		GuiColorSetForNextWidget(gui, c[1], c[2], c[3], 1)
		GuiZSetForNextWidget(gui, z)
		GuiImage(gui, id_base + i, x + r.x * scale, y + r.top * scale, gui_util.PIXEL, c[4] * a, scale, r.h * scale)
	end
end

-- Draw one orb with its frame's top-left corner at (x, y), `scale` GUI px per frame px.
-- o = { colour = "blue"|"red", pieces = n, built = 0..n (complete when built >= n),
--       alpha = 1, z = 0,
--       fresh = 0..1 (the newest built piece fading in: 0 = not visible yet),
--       losing = { to = m, t = 0..1 } (pieces m+1..built going dark again - someone else completed an orb, so this
--                round's progress is lost: t = 0 still shown, 1 = gone),
--       flash = 0..1 (white flash over the inside) }
-- key: unique per orb per frame (widget ids are scoped by it).
function M.draw(gui, key, x, y, scale, o)
	local a = o.alpha or 1
	if a <= 0.004 then return end
	local z = o.z or 0
	local n = math.max(1, o.pieces or 4)
	local built = math.max(0, math.min(n, o.built or 0))
	GuiIdPushString(gui, "nk_orb_" .. key)
	if built >= n and not (o.fresh and o.fresh < 1) then
		GuiZSetForNextWidget(gui, z)
		GuiImage(gui, 1, x, y, M.DONE, a, scale, scale)
		if o.colour == "red" then cover(gui, 100, x, y, scale, 0, n, n, M.RED, a, z - 0.1) end
	else
		GuiZSetForNextWidget(gui, z)
		GuiImage(gui, 1, x, y, M.FLAME[o.colour] or M.FLAME.blue, a, scale, scale, 0, M.LOOP, "default")
		cover(gui, 100, x, y, scale, built, n, n, M.DARK, a, z - 0.1)          -- not built yet: dark
		if o.fresh and o.fresh < 1 and built > 0 then          -- the newest piece appears
			cover(gui, 200, x, y, scale, built - 1, built, n, M.DARK, a * (1 - o.fresh), z - 0.1)
		end
		if o.losing and (o.losing.to or 0) < built then           -- pieces lost: they go dark again
			cover(gui, 300, x, y, scale, o.losing.to or 0, built, n, M.DARK, a * (o.losing.t or 0), z - 0.1)
		end
	end
	if o.flash and o.flash > 0 then cover(gui, 400, x, y, scale, 0, n, n, M.WHITE, a * o.flash, z - 0.2) end
	GuiIdPop(gui)
end

-- The state of orb number k (1 = the first) of a participant in a score snapshot.
function M.state_of(snap, p, k)
	local rounds = (snap.rounds and snap.rounds[p]) or 0
	local points = (snap.points and snap.points[p]) or 0
	local n = snap.points_to_win or 4
	if k <= rounds then return { pieces = n, built = n } end
	if k == rounds + 1 then return { pieces = n, built = points } end
	return { pieces = n, built = 0 }
end

return M
