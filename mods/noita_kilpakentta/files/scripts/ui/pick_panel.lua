-- UI for the progression phase: a modal panel (nine-piece frame) with a shrinking timer bar, the offers and a
-- summary of everyone's picks underneath.
--   spells: the draft grid - one column per category, the spells drawn like the inventory's spell cards (the game's
--           own card background for the spell type + the spell's own icon, both by path, at 2x).
--           Left click = pick / unpick, right click or [F] = freeze for your next draft, [Confirm] when enough are
--           picked. 0.3.21: the last column holds items (the inventory's slot box + the item's icon, a flask tinted
--           with its liquid's colour) - an item counts as one of the picks; it can't be frozen. Taking items past the
--           two item slots shows them all: click the ones that go (or Back).
--   perk / card: a row of tiles (perk icon / wand-stat icon), click one to take it.
-- 0.3.21: the three picks follow one another for each player (progression/progression_client.lua): the title says
-- which one of three this is, the timer bar is that pick's own. When all three are made, the waiting room panel takes
-- over (ui/match_ui.lua: the test window).
local gui_util = dofile_once("mods/noita_kilpakentta/files/scripts/ui/gui.lua")
local pclient = dofile_once("mods/noita_kilpakentta/files/scripts/progression/progression_client.lua")
local offers = dofile_once("mods/noita_kilpakentta/files/scripts/progression/offers.lua")
local kit = dofile_once("mods/noita_kilpakentta/files/scripts/player/kit.lua")

local M = {}

local TITLES = { spells = "Spell draft", perk = "Pick a perk", card = "Pick an upgrade" }   -- card = wand or player upgrade
local CARD_BG = "data/ui_gfx/inventory/item_bg_%s.png"
local ITEM_BG = "data/ui_gfx/inventory/full_inventory_box.png"     -- 0.3.21: an item's card (20 x 20, like a spell's)
local CARD_TYPES = { projectile = true, static_projectile = true, modifier = true, draw_many = true,
	material = true, other = true, utility = true, passive = true }
local FORCE_FOCUSABLE = 7          -- GUI_OPTION.ForceFocusable (data/scripts/lib/utilities.lua, not loaded here)
local SCALE = 2                    -- whole-number scale keeps the pixel art crisp: 20 px card -> 40 px
local CARD = 20 * SCALE
local CELL_W, CELL_H = 76, 60
local PAD = 8
local FREEZE_COST_FALLBACK = 2

-- An image that reacts to the mouse (a plain GuiImage is not a button; EW's settings use the same trick).
-- Returns hovered, left_clicked, right_clicked.
local function hot_image(gui, id, x, y, sprite, scale, z)
	GuiOptionsAddForNextWidget(gui, (GUI_OPTION and GUI_OPTION.ForceFocusable) or FORCE_FOCUSABLE)
	if z then GuiZSetForNextWidget(gui, z) end
	GuiImage(gui, id, x, y, sprite, 1, scale, scale)
	local _, _, hovered = GuiGetPreviousWidgetInfo(gui)
	if not hovered then return false, false, false end
	return true, InputIsMouseButtonJustDown(1), InputIsMouseButtonJustDown(2)
end

local function image(gui, id, x, y, sprite, scale, z)
	if z then GuiZSetForNextWidget(gui, z) end
	GuiImage(gui, id, x, y, sprite, 1, scale, scale)
end

-- an item's icon, tinted when it has a colour (a flask)
local function tinted(gui, id, x, y, icon, scale, color, z)
	if not icon or icon == "" then return end
	local r, g, b = offers.rgb(color)
	if r then GuiColorSetForNextWidget(gui, 0.35 + 0.65 * r, 0.35 + 0.65 * g, 0.35 + 0.65 * b, 1) end
	image(gui, id, x, y, icon, scale, z)
end

local function frame(gui, id, x, y, w, h, r, g, b, z)
	GuiZSetForNextWidget(gui, z or 12)
	gui_util.box(gui, id, x, y, w, h, r, g, b, 1)
end

local function click_sound()
	local cx, cy = GameGetCameraPos()
	GamePlaySound("data/audio/Desktop/ui.bank", "ui/button_click", cx, cy)
end

-- the longest prefix of `text` that fits in `w` pixels at `scale`
local function fit(gui, text, w, scale)
	text = text or "?"
	if GuiGetTextDimensions(gui, text, scale) <= w then return text end
	while #text > 1 and GuiGetTextDimensions(gui, text .. ".", scale) > w do text = text:sub(1, -2) end
	return text .. "."
end

-- the open pick's own timer (0.3.21: each pick has its own); returns the seconds left
local function timer_bar(gui, x, y, w, now)
	local p = pclient.phase
	local deadline = pclient.step_deadline
	if not p or not deadline then return 0 end
	local total = math.max(1, ((p.timers and p.timers[pclient.kind]) or 25) * 60)
	local left = math.max(0, deadline - now)
	local frac = math.max(0, math.min(1, left / total))
	gui_util.box(gui, 900, x, y, w, 3, 0.2, 0.2, 0.25, 0.9)
	gui_util.box(gui, 901, x, y, w * frac, 3, frac > 0.25 and 0.4 or 1, frac > 0.25 and 0.8 or 0.35, 0.4, 1)
	return math.ceil(left / 60)
end

-- "(2/3)" - which of the three picks this is
local function step_tag()
	local n = pclient.step_count()
	if n <= 1 then return "" end
	return string.format(" (%d/%d)", pclient.step, n)
end

-- one line per player under the panel: what they took so far
local function summary(gui, app, x, y)
	for _, peer in ipairs(app.net.roster()) do
		local s = pclient.summary[peer] or {}
		local parts = {}
		for _, kind in ipairs((pclient.phase and pclient.phase.steps) or { "spells", "perk", "card" }) do
			if s[kind] then
				table.insert(parts, (#s[kind] > 0) and table.concat(s[kind], ", ") or "-")
			end
		end
		local txt = (#parts > 0) and table.concat(parts, "  |  ") or ""
		if s.done then
			txt = txt .. "   (done)"
		else
			txt = txt .. ((#parts > 0) and "   ..." or "choosing...")
		end
		if s.frozen_name then txt = txt .. "   (froze " .. s.frozen_name .. ")" end
		GuiColorSetForNextWidget(gui, 0.85, 0.85, 0.85, 1)
		GuiText(gui, x, y, app.net.peer_name(peer) .. ": " .. txt, 0.8)
		y = y + 9
	end
end

local function spell_tooltip(o)
	local lines = {}
	if o.frozen then table.insert(lines, "Frozen last draft - guaranteed here.") end
	if o.desc and o.desc ~= "" then table.insert(lines, o.desc) end
	if o.uses then table.insert(lines, "Uses: " .. tostring(o.uses)) end
	if o.item then
		table.insert(lines, string.format("Left click: pick (counts as one of your picks).   Item slots used: %d of %d.",
			#kit.drafted, kit.MAX_DRAFTED))
	else
		table.insert(lines, "Left click: pick.   Right click: freeze for your next draft.")
	end
	return table.concat(lines, "\n")
end

-- one card cell (top-left cx, cy): a spell card, or (0.3.21) an item in an inventory slot box
local function spell_cell(gui, i, o, cx, cy)
	local x, y = cx + (CELL_W - CARD) / 2, cy
	local selected, frozen = pclient.selected[i], pclient.freeze == i
	if selected then
		frame(gui, 100 + i, x - 2, y - 2, CARD + 4, CARD + 4, 0.35, 1, 0.45)
	elseif frozen then
		frame(gui, 100 + i, x - 2, y - 2, CARD + 4, CARD + 4, 0.45, 0.8, 1)
	end
	local bg = o.item and ITEM_BG or string.format(CARD_BG, CARD_TYPES[o.type] and o.type or "other")
	local hovered, left, right = hot_image(gui, 300 + i, x, y, bg, SCALE, 11)
	if o.item then
		tinted(gui, 340 + i, x + 2 * SCALE, y + 2 * SCALE, o.icon, SCALE, o.color, 10)
	elseif o.icon and o.icon ~= "" then
		image(gui, 340 + i, x + 2 * SCALE, y + 2 * SCALE, o.icon, SCALE, 10)
	end
	GuiTooltip(gui, o.name or o.id, spell_tooltip(o))
	if hovered and not selected and not frozen then
		frame(gui, 200 + i, x - 1, y - 1, CARD + 2, CARD + 2, 1, 1, 1)
	end
	if left then
		pclient.toggle(i)
		click_sound()
	elseif right and not o.item then
		pclient.toggle_freeze(i)
		click_sound()
	end
	-- name (green when picked, blue when frozen / kept from the last draft)
	local name = fit(gui, (o.frozen and "* " or "") .. (o.name or o.id), CELL_W - 4, 0.75)
	local nw = GuiGetTextDimensions(gui, name, 0.75)
	if selected then GuiColorSetForNextWidget(gui, 0.5, 1, 0.55, 1)
	elseif frozen or o.frozen then GuiColorSetForNextWidget(gui, 0.6, 0.85, 1, 1) end
	GuiText(gui, cx + (CELL_W - nw) / 2, y + CARD + 3, name, 0.75)
	-- freeze toggle beside the card (spells only)
	if not o.item and pclient.t.freeze_enabled ~= false and not selected then
		if frozen then GuiColorSetForNextWidget(gui, 0.6, 0.85, 1, 1) end
		if GuiButton(gui, 420 + i, x + CARD + 3, y + 1, frozen and "F*" or "F", 0.8) then pclient.toggle_freeze(i) end
		GuiTooltip(gui, frozen and "Frozen" or "Freeze",
			string.format("Keep this spell for your NEXT draft (that draft shows %d fewer spells).",
				pclient.t.freeze_penalty or FREEZE_COST_FALLBACK))
	end
end

local function draw_spells(gui, app, now)
	local sw, sh = GuiGetScreenDimensions(gui)
	-- columns by category (0.3.21: + the item column when there are items), rows as needed
	local order = {}
	for _, cat in ipairs(offers.CATEGORY_ORDER) do table.insert(order, cat) end
	for _, o in ipairs(pclient.offers) do
		if o.item then table.insert(order, "items") break end
	end
	local cols, col_of, row_of, per_col, rows = {}, {}, {}, {}, 1
	for ci, cat in ipairs(order) do cols[cat] = ci end
	for i, o in ipairs(pclient.offers) do
		local ci = cols[o.cat] or #order
		per_col[ci] = (per_col[ci] or 0) + 1
		col_of[i], row_of[i] = ci, per_col[ci]
		rows = math.max(rows, per_col[ci])
	end
	local w = #order * CELL_W + PAD * 2
	local h = 30 + rows * CELL_H + 26
	local x, y = math.floor((sw - w) / 2), math.floor(sh / 2 - h / 2 - 30)
	GuiZSetForNextWidget(gui, 20)
	GuiImageNinePiece(gui, 1, x, y, w, h)
	local left = timer_bar(gui, x + 4, y + 2, w - 8, now)

	local n = pclient.selected_count()
	local title = string.format("%s%s - pick %d (%d/%d)", TITLES.spells, step_tag(), pclient.picks_allowed, n,
		pclient.picks_allowed)
	GuiColorSetForNextWidget(gui, 1, 0.9, 0.6, 1)
	GuiText(gui, x + PAD, y + 8, title)
	if pclient.is_loser then
		GuiColorSetForNextWidget(gui, 1, 0.8, 0.3, 1)
		GuiText(gui, x + PAD + GuiGetTextDimensions(gui, title, 1) + 6, y + 9, "+1 pick (round loser bonus)", 0.75)
	elseif pclient.opening then
		GuiColorSetForNextWidget(gui, 0.6, 0.9, 1, 1)
		GuiText(gui, x + PAD + GuiGetTextDimensions(gui, title, 1) + 6, y + 9, "first draft of the match", 0.75)
	end
	local right_txt = string.format("tier %s   %d s", tostring(pclient.tier or "?"), left)
	GuiText(gui, x + w - PAD - GuiGetTextDimensions(gui, right_txt, 1), y + 8, right_txt)

	for ci, cat in ipairs(order) do
		local label = offers.CATEGORY_SHORT[cat] or cat
		local lw = GuiGetTextDimensions(gui, label, 0.8)
		if cat == "items" then
			GuiColorSetForNextWidget(gui, 1, 0.86, 0.52, 1)
		else
			GuiColorSetForNextWidget(gui, 0.7, 0.8, 1, (per_col[ci] or 0) > 0 and 1 or 0.4)
		end
		GuiText(gui, x + PAD + (ci - 1) * CELL_W + (CELL_W - lw) / 2, y + 20, label, 0.8)
	end
	for i, o in ipairs(pclient.offers) do
		spell_cell(gui, i, o, x + PAD + (col_of[i] - 1) * CELL_W, y + 31 + (row_of[i] - 1) * CELL_H)
	end

	local by = y + h - 18
	GuiColorSetForNextWidget(gui, 0.65, 0.65, 0.65, 1)
	GuiText(gui, x + PAD, by + 2, pclient.t.freeze_enabled ~= false
		and "Left click: pick (an item counts as a pick)    Right click or F: freeze a spell for your next draft"
		or "Left click: pick (an item counts as a pick)", 0.75)
	local ready = n >= pclient.picks_allowed
	if ready then GuiColorSetForNextWidget(gui, 0.5, 1, 0.5, 1) else GuiColorSetForNextWidget(gui, 0.55, 0.55, 0.55, 1) end
	if GuiButton(gui, 2, x + w - PAD - GuiGetTextDimensions(gui, "[Confirm]", 1), by, "[Confirm]") and ready then
		pclient.confirm(app)
	end
	if not ready then GuiTooltip(gui, "Confirm", string.format("Pick %d more first.", pclient.picks_allowed - n)) end
	summary(gui, app, x + 2, y + h + 4)
end

-- an offer's icon as a clickable image (0.3.20: tinted when the offer has a colour - a flask); returns hovered, clicked
local function offer_icon(gui, id, bx, ty, icon, scale, color)
	if not icon or icon == "" then return false, false end
	local iw, ih = GuiGetImageDimensions(gui, icon, scale)
	local r, g, b = offers.rgb(color)
	if r then GuiColorSetForNextWidget(gui, 0.35 + 0.65 * r, 0.35 + 0.65 * g, 0.35 + 0.65 * b, 1) end
	return hot_image(gui, id, bx + (44 - iw) / 2, ty + (44 - ih) / 2, icon, scale, 10)
end

-- 0.3.21: items past the two item slots - every item on the table (the ones you hold, the new ones): click the ones
-- that go. When enough are marked the draft goes on; Back returns to the cards.
local function draw_swap(gui, app, now)
	local s = pclient.swap
	local sw, sh = GuiGetScreenDimensions(gui)
	local tile_w = 84
	local w = math.max(300, #s.cands * tile_w + PAD * 2)
	local h = 116
	local x, y = math.floor((sw - w) / 2), math.floor(sh / 2 - h / 2 - 30)
	GuiZSetForNextWidget(gui, 20)
	GuiImageNinePiece(gui, 1, x, y, w, h)
	local left = timer_bar(gui, x + 4, y + 2, w - 8, now)
	GuiColorSetForNextWidget(gui, 1, 0.9, 0.6, 1)
	GuiText(gui, x + PAD, y + 8, "Your item slots are full")
	local right_txt = string.format("%d s", left)
	GuiText(gui, x + w - PAD - GuiGetTextDimensions(gui, right_txt, 1), y + 8, right_txt)
	local marked = 0
	for _ in pairs(s.marked) do marked = marked + 1 end
	GuiColorSetForNextWidget(gui, 0.8, 0.8, 0.8, 1)
	GuiText(gui, x + PAD, y + 19, string.format("You keep %d items - click %d to give up (%d chosen)", kit.MAX_DRAFTED, s.need,
		marked), 0.8)
	local x0 = x + (w - #s.cands * tile_w) / 2
	local all = offers.all_items()
	for k, c in ipairs(s.cands) do
		local it = all[c.id] or {}
		local tx, ty = x0 + (k - 1) * tile_w, y + 32
		local bx = tx + (tile_w - 44) / 2
		local mark = s.marked[k]
		frame(gui, 700 + k, bx, ty, 44, 44, mark and 0.45 or 0.12, mark and 0.10 or 0.12, mark and 0.10 or 0.16, 12)
		local hovered, clicked = offer_icon(gui, 720 + k, bx, ty, it.ic, 2, it.c)
		local name = offers.item_name(c.id)
		GuiTooltip(gui, name, (c.held and "You hold this one." or "New - from this draft.") .. "\nClick: give it up (again: keep it).")
		if hovered then frame(gui, 740 + k, bx - 1, ty - 1, 46, 46, 1, 0.5, 0.4, 13) end
		local label = fit(gui, (c.held and "" or "new: ") .. name, tile_w - 4, 0.8)
		if mark then GuiColorSetForNextWidget(gui, 1, 0.5, 0.45, 1) end
		if GuiButton(gui, 760 + k, tx + (tile_w - GuiGetTextDimensions(gui, label, 0.8)) / 2, ty + 47, label, 0.8) then
			clicked = true
		end
		if clicked then
			click_sound()
			pclient.choose_drop(app, k)
			return
		end
	end
	GuiColorSetForNextWidget(gui, 0.7, 0.8, 1, 1)
	if GuiButton(gui, 780, x + PAD, y + h - 14, "[Back - change the picks]", 0.8) then
		click_sound()
		pclient.choose_drop(app, nil)
	end
	summary(gui, app, x + 2, y + h + 4)
end

local function draw_row(gui, app, now, kind)
	local sw, sh = GuiGetScreenDimensions(gui)
	local n = #pclient.offers
	local tile_w = 84
	local w = math.max(260, n * tile_w + PAD * 2)
	local h = 98
	local x, y = math.floor((sw - w) / 2), math.floor(sh / 2 - h / 2 - 30)
	GuiZSetForNextWidget(gui, 20)
	GuiImageNinePiece(gui, 1, x, y, w, h)
	local left = timer_bar(gui, x + 4, y + 2, w - 8, now)
	GuiColorSetForNextWidget(gui, 1, 0.9, 0.6, 1)
	GuiText(gui, x + PAD, y + 8, (TITLES[kind] or kind) .. step_tag())
	local right_txt = string.format("%d s", left)
	GuiText(gui, x + w - PAD - GuiGetTextDimensions(gui, right_txt, 1), y + 8, right_txt)
	if pclient.is_loser then
		GuiColorSetForNextWidget(gui, 1, 0.8, 0.3, 1)
		GuiText(gui, x + PAD, y + 18, "+1 offer: round loser bonus", 0.75)
	end
	local x0 = x + (w - n * tile_w) / 2
	for i, o in ipairs(pclient.offers) do
		local tx, ty = x0 + (i - 1) * tile_w, y + 30
		local bx = tx + (tile_w - 44) / 2
		local scale = o.icon_scale or 2
		local hovered, clicked = false, false
		frame(gui, 500 + i, bx, ty, 44, 44, 0.12, 0.12, 0.16, 12)
		hovered, clicked = offer_icon(gui, 540 + i, bx, ty, o.icon, scale, o.color)
		GuiTooltip(gui, o.name or o.id, o.desc or "")
		if hovered then frame(gui, 580 + i, bx - 1, ty - 1, 46, 46, 1, 1, 1, 13) end
		local name = fit(gui, o.name or o.id, tile_w - 4, 0.8)
		if GuiButton(gui, 620 + i, tx + (tile_w - GuiGetTextDimensions(gui, name, 0.8)) / 2, ty + 47, name, 0.8) then
			clicked = true
		end
		GuiTooltip(gui, o.name or o.id, o.desc or "")
		if o.kind then   -- upgrades: what it changes
			local what = (o.kind == "wand") and "all your wands" or "you"
			GuiColorSetForNextWidget(gui, 0.65, 0.65, 0.65, 1)
			GuiText(gui, tx + (tile_w - GuiGetTextDimensions(gui, what, 0.7)) / 2, ty + 57, what, 0.7)
		end
		if clicked then
			click_sound()
			pclient.choose(app, i)
		end
	end
	summary(gui, app, x + 2, y + h + 4)
end

function M.draw(gui, app, now)
	local kind = pclient.kind
	-- nothing open: no pick, or all three made (the waiting room panel shows the test window - ui/match_ui.lua)
	if not kind or kind == "edit" or kind == "done" or not pclient.panel_open then return end
	if kind == "spells" then
		if pclient.swap then draw_swap(gui, app, now) else draw_spells(gui, app, now) end
	else
		draw_row(gui, app, now, kind)
	end
end

return M
