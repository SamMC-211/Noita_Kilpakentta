-- The pool editor: which spells, perks, items and upgrades the picks can offer (user designs 2026-12-02 and, for perks
-- and upgrades, 2026-12-06: "Add UI for adjusting the draft pool for perk AND upgrades (wand and player) similar to the
-- existing pool for adjusting spells"). Tabs at the top:
--   Spells   every spell in the game laid out like the game's own spell book (the Progress menu's grid boxes, tabs and
--            nine-piece frame, the spell icons - all loaded from the game files by path), one tab per draft column.
--            Left click = in / out of the draft pool, right click = move the spell to another column (small menu).
--            Saved in the Mod Setting draft_pool (progression/spell_pool.lua).
--   Perks    every perk, the same grid with the perk icons. Left click = in / out. Saved in perk_pool
--            (progression/pools.lua). Glass Cannon starts out (user 2026-12-06), banned perks too.
--            0.3.20 (user 2026-12-07: custom perks "should show up to be enabled / disabled in the regular perk menu but
--            should be in their own area below where the base game perks are ... right clicking on the custom perks
--            should open an overlayed (put in a good spot) UI to configure it"): the mod's own perks in a "Modded perks"
--            row under the game's; right click opens their settings window over the editor - Monstrous Return: its
--            creatures (left click in / out, Try = become it for 10 s in the waiting room), Child of the Deep and
--            Mending Sigil: their numbers.
--   Items    0.3.20 (user: "An Item section to the draft round ... create a UI section where the items can be toggled
--            and have game breaking/useless items off by default"): the item pick's pool, the same grid (flasks tinted
--            with their liquid). Saved in item_pool.
--   Upgrades the wand upgrades and the player upgrades (progression/upgrades.lua) as two lists. Left click = in / out.
--            Saved in upgrade_pool. The spread upgrade starts out (user 2026-12-06).
-- Banned / excluded / off-by-default entries carry a warning mark and the tooltip says why. Every change is saved at
-- once. Picks use the HOST's pools (they travel with every pick). You can't move while the editor is open.
-- 0.3.20 (user: "Only host can change what perks spells etc area able to show in the draft (if possible)"): the editor
-- is the host's. A guest's shows the host's pools (progression/host_pools.lua), read-only - clicks say so.
local offers = dofile_once("mods/noita_kilpakentta/files/scripts/progression/offers.lua")
local pool = dofile_once("mods/noita_kilpakentta/files/scripts/progression/spell_pool.lua")
local pools = dofile_once("mods/noita_kilpakentta/files/scripts/progression/pools.lua")
local upgrades = dofile_once("mods/noita_kilpakentta/files/scripts/progression/upgrades.lua")
local pclient = dofile_once("mods/noita_kilpakentta/files/scripts/progression/progression_client.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local access = dofile_once("mods/noita_kilpakentta/files/scripts/core/access.lua")
local host_pools = dofile_once("mods/noita_kilpakentta/files/scripts/progression/host_pools.lua")
local custom_perks = dofile_once("mods/noita_kilpakentta/files/scripts/perks/custom_perks.lua")
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local W = dofile_once("mods/noita_kilpakentta/files/scripts/ui/widgets.lua")

local M = {
	open = false, tab = 1, page = 1,
	mode = "spells",    -- spells | perks | items | upgrades
	o = nil,            -- spell overrides being edited (spell_pool.parse format)
	po = nil,           -- perk overrides (pools.parse format)
	uo = nil,           -- upgrade overrides
	io = nil,           -- 0.3.20: item overrides
	co = nil,           -- 0.3.20: Monstrous Return's creature overrides
	cache = nil,        -- { lists = { column -> { {id, s}, ... } }, on = { column -> count }, total = { column -> count } }
	perk_list = nil,    -- { {id, p, name}, ... } sorted by name (the game's perks)
	custom_list = nil,  -- 0.3.20: the mod's own perks, in their order
	item_list = nil,    -- 0.3.20: the items, in the catalog's order
	creature_list = nil,
	menu = nil,         -- right-click column menu { id, s, x, y }
	overlay = nil,      -- 0.3.20: the custom perk whose settings window is open (its id)
	overlay_page = 1,
	read_only = false,  -- 0.3.20: a guest's editor - the host's pools, view only
	no_host_data = false,
	msg = nil, msg_until = 0,
	reset_armed_until = 0,
}

local ART = {
	box = "data/ui_gfx/progress_menu/grid_box.png",                 -- 21 x 21
	box_off = "data/ui_gfx/progress_menu/grid_box_unknown.png",
	hover = "data/ui_gfx/progress_menu/grid_highlight_new.png",
	tab = "data/ui_gfx/decorations/tab.png",                        -- 57 x 20
	tab_hover = "data/ui_gfx/decorations/tab_hovered.png",
	tab_on = "data/ui_gfx/decorations/tab_selected.png",            -- 57 x 22
	frame = "data/ui_gfx/decorations/9piece0.png",
	banned = "data/ui_gfx/inventory/icon_danger.png",               -- 16 x 16, drawn at half size
	excluded = "data/ui_gfx/inventory/icon_warning.png",
	moved = "data/ui_gfx/inventory/icon_info.png",
}
local COLS, PITCH, PAD, TAB_W = 19, 22, 10, 57
local FORCE_FOCUSABLE = 7          -- GUI_OPTION.ForceFocusable (data/scripts/lib/utilities.lua, not loaded here)
local LOOP = 2                     -- GUI_RECT_ANIMATION_PLAYBACK.Loop (data/scripts/lib/utilities.lua)
local MODES = { { id = "spells", label = "Spells" }, { id = "perks", label = "Perks" }, { id = "items", label = "Items" },
	{ id = "upgrades", label = "Upgrades" } }

local function rebuild()
	local all = offers.all_spells()
	local lists, on, total = {}, {}, {}
	for _, c in ipairs(pool.COLUMNS) do lists[c], on[c], total[c] = {}, 0, 0 end
	for id, s in pairs(all) do
		local col = pool.column(id, s, M.o)
		if lists[col] then
			table.insert(lists[col], { id = id, s = s })
			total[col] = total[col] + 1
			if pool.is_on(id, s, M.o) then on[col] = on[col] + 1 end
		end
	end
	-- the game's own spell-list order (the Progress menu shows them the same way)
	for _, c in ipairs(pool.COLUMNS) do
		table.sort(lists[c], function(a, b)
			if (a.s.o or 9999) ~= (b.s.o or 9999) then return (a.s.o or 9999) < (b.s.o or 9999) end
			return a.id < b.id
		end)
	end
	M.cache = { lists = lists, on = on, total = total }
end

-- every perk, by its name in the player's language; the mod's own ones apart (0.3.20)
local function perk_entries()
	if M.perk_list then return M.perk_list, M.custom_list end
	local list, custom = {}, {}
	for id, p in pairs(offers.all_perks()) do
		local e = { id = id, p = p, name = offers.translate(p.n, id) }
		table.insert(p.custom and custom or list, e)
	end
	table.sort(list, function(a, b)
		if a.name ~= b.name then return a.name < b.name end
		return a.id < b.id
	end)
	table.sort(custom, function(a, b) return (a.p.o or 0) < (b.p.o or 0) end)
	M.perk_list, M.custom_list = list, custom
	return list, custom
end

local function by_order(list)
	table.sort(list, function(a, b)
		if (a.v.o or 9999) ~= (b.v.o or 9999) then return (a.v.o or 9999) < (b.v.o or 9999) end
		return a.id < b.id
	end)
	return list
end

local function item_entries()
	if M.item_list then return M.item_list end
	local list = {}
	for id, it in pairs(offers.all_items()) do table.insert(list, { id = id, v = it, name = offers.item_name(id) }) end
	M.item_list = by_order(list)
	return M.item_list
end

local function creature_entries()
	if M.creature_list then return M.creature_list end
	local list = {}
	for id, c in pairs(offers.all_creatures()) do table.insert(list, { id = id, v = c, name = offers.creature_name(id) }) end
	M.creature_list = by_order(list)
	return M.creature_list
end

local function say(text)
	M.msg, M.msg_until = text, GameGetFrameNum() + 150
end

-- 0.3.20: a guest's editor is a view of the host's pools
local function editable()
	if not M.read_only then return true end
	say("Only the host changes the draft pools - this is a view of theirs")
	return false
end

local function changed()
	host_pools.mark_dirty()           -- the guests' editors hear of it at once
end

local function save()
	if M.read_only then rebuild() return end
	pool.save(M.o)
	rebuild()
	changed()
end

local function save_perks() if not M.read_only then pools.save(pools.PERKS, M.po); changed() end end
local function save_upgrades() if not M.read_only then pools.save(pools.UPGRADES, M.uo); changed() end end
local function save_items() if not M.read_only then pools.save(pools.ITEMS, M.io); changed() end end
local function save_creatures() if not M.read_only then pools.save(pools.CREATURES, M.co); changed() end end

-- clicks on the editor's grids wait while a menu or a settings window is open over them
local function blocked() return M.menu ~= nil or M.overlay ~= nil end

local function freeze(on)
	local player = putil.get_local_player()
	if not putil.alive(player) then return end
	putil.lock(player, on)
	local inv = EntityGetFirstComponentIncludingDisabled(player, "InventoryGuiComponent")
	if inv then EntitySetComponentIsEnabled(player, inv, not on) end
end

-- returns ok, reason
function M.open_editor(app, in_fight)
	if M.open then return true end
	if in_fight then return false, "open the draft pools in the waiting room, not during a fight" end
	if pclient.panel_open then return false, "finish your pick first" end
	M.read_only = access.is_guest()
	local src = M.read_only and host_pools.host_strings(true) or nil
	M.no_host_data = M.read_only and src == nil
	if M.read_only then
		src = src or {}
		M.o = pool.parse(src.spells or "")
		M.po = pools.parse(src.perks or "")
		M.uo = pools.parse(src.upgrades or "")
		M.io = pools.parse(src.items or "")
		M.co = pools.parse(src.creatures or "")
	else
		M.o = pool.load()
		M.po = pools.load(pools.PERKS)
		M.uo = pools.load(pools.UPGRADES)
		M.io = pools.load(pools.ITEMS)
		M.co = pools.load(pools.CREATURES)
	end
	M.per_cat = config.read_tuning().draft_categories or {}   -- for the "too few spells" warning
	M.open, M.page, M.menu, M.overlay = true, 1, nil, nil
	rebuild()
	freeze(true)
	return true
end

function M.close()
	if not M.open then return end
	if not M.read_only then
		pool.save(M.o)
		save_perks()
		save_upgrades()
		save_items()
		save_creatures()
	end
	M.open, M.menu, M.overlay = false, nil, nil
	if not pclient.panel_open then freeze(false) end
end

-- an image that reacts to the mouse; returns hovered, left_clicked, right_clicked
local function hot(gui, id, x, y, sprite, alpha, z)
	GuiOptionsAddForNextWidget(gui, (GUI_OPTION and GUI_OPTION.ForceFocusable) or FORCE_FOCUSABLE)
	if z then GuiZSetForNextWidget(gui, z) end
	GuiImage(gui, id, x, y, sprite, alpha or 1, 1, 1)
	local _, _, hovered = GuiGetPreviousWidgetInfo(gui)
	if not hovered then return false, false, false end
	return true, InputIsMouseButtonJustDown(1), InputIsMouseButtonJustDown(2)
end

local function image(gui, id, x, y, sprite, alpha, scale, z)
	if z then GuiZSetForNextWidget(gui, z) end
	GuiImage(gui, id, x, y, sprite, alpha or 1, scale or 1, scale or 1)
end

-- an icon centred in a 21 px grid box, scaled up by whole steps to about 16 px; color = "rrggbb" tint (a flask)
local function box_icon(gui, id, cx, cy, sprite, alpha, z, color)
	local iw, ih = GuiGetImageDimensions(gui, sprite, 1)
	if not iw or iw <= 0 then return end
	local scale = math.max(1, math.floor(16 / math.max(iw, ih)))
	local r, g, b = offers.rgb(color)
	if r then GuiColorSetForNextWidget(gui, 0.35 + 0.65 * r, 0.35 + 0.65 * g, 0.35 + 0.65 * b, 1) end
	image(gui, id, cx + math.floor((21 - iw * scale) / 2), cy + math.floor((21 - ih * scale) / 2), sprite, alpha, scale, z)
end

local function name_of(e)
	return offers.translate(e.s.n, e.id)
end

local function tooltip_text(e, on)
	local lines = {}
	local desc = offers.translate(e.s.d, "")
	if desc ~= "" then table.insert(lines, desc) end
	local status = on and "In the draft pool" or "Not in the draft pool"
	if e.s.s == "banned" then
		status = status .. "  -  banned by the rules: " .. (e.s.why or "?")
	elseif e.s.s == "excluded" then
		status = status .. "  -  excluded by the rules: " .. (e.s.why or "?")
	end
	table.insert(lines, status)
	local col = pool.column(e.id, e.s, M.o)
	local col_line = "Column: " .. (offers.CATEGORY_SHORT[col] or col)
	if col ~= e.s.c then col_line = col_line .. "  (rules: " .. (offers.CATEGORY_SHORT[e.s.c] or e.s.c) .. ")" end
	table.insert(lines, col_line)
	local stats = {}
	if e.s.m then table.insert(stats, "Mana " .. tostring(e.s.m)) end
	if e.s.u then table.insert(stats, "Uses " .. tostring(e.s.u)) end
	if #stats > 0 then table.insert(lines, table.concat(stats, "   ")) end
	table.insert(lines, M.read_only and "The host's pool (view only)." or "Left click: in / out of the pool.   Right click: move to another column.")
	return table.concat(lines, "\n")
end

local function draw_column_menu(gui)
	local m = M.menu
	local w, h = 78, 8 + #pool.COLUMNS * 11 + 12
	GuiOptionsAddForNextWidget(gui, (GUI_OPTION and GUI_OPTION.ForceFocusable) or FORCE_FOCUSABLE)
	GuiZSetForNextWidget(gui, -60)
	GuiImageNinePiece(gui, 50, m.x, m.y, w, h, 1)
	local _, _, over_box = GuiGetPreviousWidgetInfo(gui)
	local cur = pool.column(m.id, m.s, M.o)
	local chosen = nil
	GuiZSetForNextWidget(gui, -61)
	GuiText(gui, m.x + 4, m.y + 2, "Move to:", 0.8)
	for i, col in ipairs(pool.COLUMNS) do
		local label = (col == cur and "> " or "  ") .. (offers.CATEGORY_SHORT[col] or col) .. (col == m.s.c and "  (rules)" or "")
		GuiZSetForNextWidget(gui, -61)
		if col == cur then GuiColorSetForNextWidget(gui, 1, 0.9, 0.5, 1) end
		if GuiButton(gui, 60 + i, m.x + 4, m.y + 10 + (i - 1) * 11, label, 0.9) then chosen = col end
	end
	if chosen then
		pool.set_column(M.o, m.id, m.s, chosen)
		say(string.format("%s: column %s", offers.translate(m.s.n, m.id), offers.CATEGORY_SHORT[chosen] or chosen))
		M.menu = nil
		save()
	elseif not over_box and (InputIsMouseButtonJustDown(1) or InputIsMouseButtonJustDown(2)) then
		M.menu = nil
	end
end

local function set_all(list, on)
	for _, e in ipairs(list) do pool.set_on(M.o, e.id, e.s, on) end
end

-- a row of text buttons at (bx, by); returns a function(id, label) -> clicked
local function button_row(gui, bx, by)
	return function(id, label)
		local clicked = GuiButton(gui, id, bx, by, label)
		bx = bx + GuiGetTextDimensions(gui, label) + 8
		return clicked and not blocked()
	end
end

-- [Reset all] with a second click to confirm; `what` resets the current tab's pool
local function reset_all_button(button, now, what, done_msg)
	local armed = now < M.reset_armed_until
	if button(83, armed and "[Click again: reset EVERYTHING here]" or "[Reset all]") then
		if armed then
			what()
			M.reset_armed_until = 0
			say(done_msg)
		else
			M.reset_armed_until = now + 180
		end
	end
end

-- the footer's help line; a guest's says whose pools these are
local function help_line(gui, x, y, text)
	GuiColorSetForNextWidget(gui, 0.65, 0.65, 0.65, 1)
	GuiText(gui, x, y, M.read_only and "The host's pools - only the host changes them." or text, 0.75)
end

-- ------------------------------------------------------------------------------------------- Spells tab
local function draw_spells(gui, app, now, px, py, w, rows)
	-- tabs: one per draft column
	local tab_y = py + 18
	for ci, col in ipairs(pool.COLUMNS) do
		local tx = px + PAD + (ci - 1) * (TAB_W + 2)
		local selected = ci == M.tab
		local sprite = selected and ART.tab_on or ART.tab
		local hov, left = hot(gui, 10 + ci, tx, selected and tab_y or tab_y + 2, sprite, 1, 30)
		if hov and not selected then image(gui, 20 + ci, tx, tab_y + 2, ART.tab_hover, 1, 1, 29) end
		if left and not selected and not blocked() then M.tab, M.page = ci, 1 end
		local label = offers.CATEGORY_SHORT[col] or col
		local lw = GuiGetTextDimensions(gui, label, 0.9)
		if selected then GuiColorSetForNextWidget(gui, 1, 0.9, 0.6, 1) else GuiColorSetForNextWidget(gui, 0.75, 0.75, 0.75, 1) end
		GuiText(gui, tx + (TAB_W - lw) / 2, tab_y + 7, label, 0.9)
	end

	-- the grid
	local col = pool.COLUMNS[M.tab]
	local list = M.cache.lists[col]
	local per_page = COLS * rows
	local pages = math.max(1, math.ceil(#list / per_page))
	if M.page > pages then M.page = pages end
	local first = (M.page - 1) * per_page + 1
	local last = math.min(#list, first + per_page - 1)
	local gx, gy = px + PAD, tab_y + 24
	for k = first, last do
		local e = list[k]
		local i = k - first
		local cx = gx + (i % COLS) * PITCH
		local cy = gy + math.floor(i / COLS) * PITCH
		local on = pool.is_on(e.id, e.s, M.o)
		local hov, left, right = hot(gui, 1000 + i, cx, cy, on and ART.box or ART.box_off, 1, 20)
		if hov then GuiTooltip(gui, name_of(e), tooltip_text(e, on)) end   -- built only for the hovered spell
		if e.s.sp then image(gui, 1500 + i, cx + 2, cy + 2, e.s.sp, on and 1 or 0.3, 1, 19) end
		if e.s.s == "banned" or e.s.s == "excluded" then
			image(gui, 2000 + i, cx + 13, cy, e.s.s == "banned" and ART.banned or ART.excluded, 1, 0.5, 18)
		end
		if M.o.col[e.id] then image(gui, 2500 + i, cx, cy + 13, ART.moved, 1, 0.5, 18) end
		if hov then image(gui, 3000 + i, cx, cy, ART.hover, 1, 1, 17) end
		if not blocked() then
			if left and editable() then
				pool.set_on(M.o, e.id, e.s, not on)
				say(string.format("%s %s the draft pool", name_of(e), on and "taken out of" or "added to"))
				save()
				list = M.cache.lists[col]
			elseif right and editable() then
				M.menu = { id = e.id, s = e.s, x = math.min(cx + 22, px + w - 82), y = cy }
			end
		end
	end
	if #list == 0 then
		GuiColorSetForNextWidget(gui, 0.6, 0.6, 0.6, 1)
		GuiText(gui, gx, gy + 4, "No spells in this column.")
	end

	-- footer: counts, warnings, buttons
	local fy = gy + rows * PITCH + 3
	local per_cat = M.per_cat or {}
	local counts = string.format("%s: %d of %d in the pool", offers.CATEGORY_SHORT[col] or col, M.cache.on[col], M.cache.total[col])
	GuiText(gui, gx, fy, counts, 0.9)
	local short = {}
	for _, c in ipairs(pool.COLUMNS) do
		if M.cache.on[c] < ((per_cat[c] or 2) + 1) then table.insert(short, offers.CATEGORY_SHORT[c] or c) end
	end
	if #short > 0 then
		GuiColorSetForNextWidget(gui, 1, 0.6, 0.4, 1)
		GuiText(gui, gx + GuiGetTextDimensions(gui, counts, 0.9) + 10, fy,
			"Few spells in: " .. table.concat(short, ", ") .. " (drafts may show fewer)", 0.8)
	end
	if pages > 1 then
		local label = string.format("Page %d/%d", M.page, pages)
		local lx = px + w - PAD - 60
		if GuiButton(gui, 90, lx - 10, fy, "<") and M.page > 1 then M.page = M.page - 1 end
		GuiText(gui, lx, fy, label, 0.9)
		if GuiButton(gui, 91, lx + 48, fy, ">") and M.page < pages then M.page = M.page + 1 end
	end
	local by = fy + 13
	if not M.read_only then
		local button = button_row(gui, gx, by)
		if button(80, "[All in]") then set_all(list, true); save(); say("Every spell of this tab is in the pool") end
		if button(81, "[All out]") then set_all(list, false); save(); say("Every spell of this tab is out of the pool") end
		if button(82, "[Reset tab]") then
			for _, e in ipairs(list) do pool.reset(M.o, e.id) end
			save()
			say("This tab follows the rules again (spells moved here went back to their own column)")
		end
		reset_all_button(button, now, function() M.o = pool.parse(""); save() end, "The whole spell pool follows the rules file again")
	end
	help_line(gui, gx, by + 12, "Left click: in / out of the draft pool    Right click: move to another column    "
		.. "Marked: banned or excluded by the rules")
	return by
end

-- ------------------------------------------------------------------------------------------- Perks tab
local STATUS_WORD = { banned = "banned by the rules", excluded = "excluded by the rules", off = "out of the pool by default" }

local function perk_tooltip(e, on)
	local lines = {}
	local desc = offers.perk_desc(e.p)
	if desc ~= "" then table.insert(lines, desc) end
	local status = on and "In the perk pool" or "Not in the perk pool"
	if STATUS_WORD[e.p.s] then status = status .. "  -  " .. STATUS_WORD[e.p.s] .. ": " .. (e.p.why or "?") end
	table.insert(lines, status)
	if e.p.st then
		table.insert(lines, e.p.mx and string.format("Stacks (up to %d)", e.p.mx) or "Stacks")
	else
		table.insert(lines, "Doesn't stack (never offered again once you have it)")
	end
	if e.p.r then table.insert(lines, "Watched in playtests (review)") end
	if e.p.custom then table.insert(lines, "One of this mod's own perks.") end
	local how = M.read_only and "The host's pool (view only)." or "Left click: in / out of the pool."
	if e.p.cfg then how = how .. "   Right click: its settings." end
	table.insert(lines, how)
	return table.concat(lines, "\n")
end

-- one perk tile; returns nothing (handles its own clicks)
local function perk_tile(gui, e, i, cx, cy)
	local def = pools.perk_default(e.p)
	local on = pools.is_on(M.po, e.id, def)
	local hov, left, right = hot(gui, 1000 + i, cx, cy, on and ART.box or ART.box_off, 1, 20)
	if hov and M.overlay then hov = false end                -- a settings window lies over the grid
	if hov then GuiTooltip(gui, e.name, perk_tooltip(e, on)) end
	if e.p.ic then box_icon(gui, 1500 + i, cx, cy, e.p.ic, on and 1 or 0.3, 19) end
	if e.p.s == "banned" then
		image(gui, 2000 + i, cx + 13, cy, ART.banned, 1, 0.5, 18)
	elseif e.p.s == "excluded" or e.p.s == "off" then
		image(gui, 2000 + i, cx + 13, cy, ART.excluded, 1, 0.5, 18)
	end
	if e.p.cfg then image(gui, 2500 + i, cx, cy + 13, ART.moved, 1, 0.5, 18) end   -- it has settings (right click)
	if hov then image(gui, 3000 + i, cx, cy, ART.hover, 1, 1, 17) end
	if blocked() then return end
	if left and editable() then
		pools.set_on(M.po, e.id, def, not on)
		save_perks()
		say(string.format("%s %s the perk pool", e.name, on and "taken out of" or "added to"))
	elseif right and e.p.cfg then
		M.overlay, M.overlay_page = e.id, 1
	end
end

local function draw_perks(gui, app, now, px, py, w, rows)
	local list, custom = perk_entries()
	local gx, gy = px + PAD, py + 22
	GuiColorSetForNextWidget(gui, 0.75, 0.75, 0.75, 1)
	GuiText(gui, gx, py + 18 - 1, "Perks the perk pick can offer (3 per pick, +1 for round losers)", 0.8)
	gy = gy + 8
	-- the game's perks, then (0.3.20) the mod's own in their own row underneath
	local rows_v = math.max(1, rows - (#custom > 0 and 2 or 0))
	local per_page = COLS * rows_v
	local pages = math.max(1, math.ceil(#list / per_page))
	if M.page > pages then M.page = pages end
	local first = (M.page - 1) * per_page + 1
	local last = math.min(#list, first + per_page - 1)
	local n_on = 0
	for _, e in ipairs(list) do
		if pools.is_on(M.po, e.id, pools.perk_default(e.p)) then n_on = n_on + 1 end
	end
	for _, e in ipairs(custom) do
		if pools.is_on(M.po, e.id, pools.perk_default(e.p)) then n_on = n_on + 1 end
	end
	for k = first, last do
		local i = k - first
		perk_tile(gui, list[k], i, gx + (i % COLS) * PITCH, gy + math.floor(i / COLS) * PITCH)
	end
	if #custom > 0 then
		local used_rows = math.max(1, math.ceil((last - first + 1) / COLS))
		local hy = gy + used_rows * PITCH + 3
		GuiColorSetForNextWidget(gui, 1, 0.86, 0.52, 1)
		GuiText(gui, gx, hy, "Modded perks", 0.9)
		GuiColorSetForNextWidget(gui, 0.65, 0.65, 0.65, 1)
		GuiText(gui, gx + GuiGetTextDimensions(gui, "Modded perks", 0.9) + 8, hy + 1,
			"this mod's own - right click one for its settings", 0.75)
		local cy0 = hy + 11
		for j, e in ipairs(custom) do
			local i = 400 + j                                     -- ids apart from the game's perks
			perk_tile(gui, e, i, gx + ((j - 1) % COLS) * PITCH, cy0 + math.floor((j - 1) / COLS) * PITCH)
		end
	end
	local total = #list + #custom
	local fy = gy + rows * PITCH + 3
	local counts = string.format("Perks: %d of %d in the pool", n_on, total)
	GuiText(gui, gx, fy, counts, 0.9)
	if n_on < offers.OFFER_COUNT + 1 then
		GuiColorSetForNextWidget(gui, 1, 0.6, 0.4, 1)
		GuiText(gui, gx + GuiGetTextDimensions(gui, counts, 0.9) + 10, fy, "Few perks in the pool (picks may show fewer)", 0.8)
	end
	if pages > 1 then
		local label = string.format("Page %d/%d", M.page, pages)
		local lx = px + w - PAD - 60
		if GuiButton(gui, 90, lx - 10, fy, "<") and M.page > 1 then M.page = M.page - 1 end
		GuiText(gui, lx, fy, label, 0.9)
		if GuiButton(gui, 91, lx + 48, fy, ">") and M.page < pages then M.page = M.page + 1 end
	end
	local by = fy + 13
	if not M.read_only then
		local button = button_row(gui, gx, by)
		local function each(fn)
			for _, e in ipairs(list) do fn(e) end
			for _, e in ipairs(custom) do fn(e) end
		end
		if button(80, "[All in]") then
			each(function(e) pools.set_on(M.po, e.id, pools.perk_default(e.p), true) end)
			save_perks()
			say("Every perk is in the pool - banned ones too")
		end
		if button(81, "[All out]") then
			each(function(e) pools.set_on(M.po, e.id, pools.perk_default(e.p), false) end)
			save_perks()
			say("Every perk is out of the pool")
		end
		reset_all_button(button, now, function() M.po = pools.parse(""); save_perks() end,
			"The perk pool follows the rules file again (Glass Cannon, Homing Shots, Breathless out)")
	end
	help_line(gui, gx, by + 12, "Left click: in / out of the perk pool    Right click a modded perk: its settings    Marked: banned, excluded or out by default")
	return by
end

-- ------------------------------------------------------------------------------------------- Items tab (0.3.20)
local function item_tooltip(e, on)
	local lines = {}
	local desc = offers.item_desc(e.id)
	if desc ~= "" then table.insert(lines, desc) end
	local status = on and "In the item pool" or "Not in the item pool"
	if STATUS_WORD[e.v.s] then status = status .. "  -  " .. STATUS_WORD[e.v.s] .. ": " .. (e.v.why or "?") end
	table.insert(lines, status)
	table.insert(lines, "A drafted item comes back, full, at every fight start (two at most).")
	table.insert(lines, M.read_only and "The host's pool (view only)." or "Left click: in / out of the pool.")
	return table.concat(lines, "\n")
end

local function draw_items(gui, app, now, px, py, w, rows)
	local list = item_entries()
	local gx, gy = px + PAD, py + 22
	GuiColorSetForNextWidget(gui, 0.75, 0.75, 0.75, 1)
	GuiText(gui, gx, py + 18 - 1, "Items the item pick can offer (3 per pick, +1 for round losers) - every player also gets a water flask and a random flask each fight", 0.8)
	gy = gy + 8
	local n_on = 0
	for k, e in ipairs(list) do
		local def = pools.item_default(e.v)
		local on = pools.is_on(M.io, e.id, def) and e.v.s ~= "banned"
		if on then n_on = n_on + 1 end
		local i = k - 1
		local cx, cy = gx + (i % COLS) * PITCH, gy + math.floor(i / COLS) * PITCH
		if cy < gy + rows * PITCH then
			local hov, left = hot(gui, 1000 + i, cx, cy, on and ART.box or ART.box_off, 1, 20)
			if hov then GuiTooltip(gui, e.name, item_tooltip(e, on)) end
			box_icon(gui, 1500 + i, cx, cy, e.v.ic, on and 1 or 0.3, 19, e.v.c)
			if e.v.s == "banned" then
				image(gui, 2000 + i, cx + 13, cy, ART.banned, 1, 0.5, 18)
			elseif e.v.s == "off" then
				image(gui, 2000 + i, cx + 13, cy, ART.excluded, 1, 0.5, 18)
			end
			if hov then image(gui, 3000 + i, cx, cy, ART.hover, 1, 1, 17) end
			if left and not blocked() and editable() then
				if e.v.s == "banned" then
					say(e.name .. " is banned: " .. (e.v.why or "?"))
				else
					pools.set_on(M.io, e.id, def, not on)
					save_items()
					say(string.format("%s %s the item pool", e.name, on and "taken out of" or "added to"))
				end
			end
		end
	end
	local fy = gy + rows * PITCH + 3
	local counts = string.format("Items: %d of %d in the pool", n_on, #list)
	GuiText(gui, gx, fy, counts, 0.9)
	if n_on < offers.OFFER_COUNT + 1 then
		GuiColorSetForNextWidget(gui, 1, 0.6, 0.4, 1)
		GuiText(gui, gx + GuiGetTextDimensions(gui, counts, 0.9) + 10, fy, "Few items in the pool (picks may show fewer)", 0.8)
	end
	local by = fy + 13
	if not M.read_only then
		local button = button_row(gui, gx, by)
		if button(80, "[All in]") then
			for _, e in ipairs(list) do
				if e.v.s ~= "banned" then pools.set_on(M.io, e.id, pools.item_default(e.v), true) end
			end
			save_items()
			say("Every item is in the pool (banned ones stay out)")
		end
		if button(81, "[All out]") then
			for _, e in ipairs(list) do pools.set_on(M.io, e.id, pools.item_default(e.v), false) end
			save_items()
			say("Every item is out of the pool - the item pick will offer nothing")
		end
		reset_all_button(button, now, function() M.io = pools.parse(""); save_items() end,
			"The item pool follows the rules file again")
	end
	help_line(gui, gx, by + 12, "Left click: in / out of the item pool    Marked: banned or out by default (useless or game-breaking)")
	return by
end

-- ------------------------------------------------------------------------------------------- Upgrades tab
local function upgrade_tooltip(u, on)
	local lines = { u.desc }
	if u.kind == "player" then
		table.insert(lines, "Player upgrade: stacks, kept for the whole match (a new game resets it).")
	else
		table.insert(lines, "Wand upgrade: changes every wand you carry; stacks.")
	end
	local status = on and "In the upgrade pool" or "Not in the upgrade pool"
	if not u.default_on then status = status .. "  -  out by default" .. (u.why and (": " .. u.why) or "") end
	table.insert(lines, status)
	table.insert(lines, M.read_only and "The host's pool (view only)." or "Left click: in / out of the pool.")
	return table.concat(lines, "\n")
end

-- one list of upgrades (kind "wand" or "player") as rows: icon box + name; returns how many are on
local function upgrade_list(gui, kind, x, y, id_base)
	local n_on = 0
	local i = 0
	for _, u in ipairs(upgrades.LIST) do
		if u.kind == kind then
			local on = pools.is_on(M.uo, u.id, u.default_on)
			if on then n_on = n_on + 1 end
			local cy = y + i * 24
			local hov, left = hot(gui, id_base + i, x, cy, on and ART.box or ART.box_off, 1, 20)
			if hov then GuiTooltip(gui, u.name, upgrade_tooltip(u, on)) end
			box_icon(gui, id_base + 50 + i, x, cy, u.icon, on and 1 or 0.3, 19)
			if not u.default_on then image(gui, id_base + 100 + i, x + 13, cy, ART.excluded, 1, 0.5, 18) end
			if hov then image(gui, id_base + 150 + i, x, cy, ART.hover, 1, 1, 17) end
			if on then GuiColorSetForNextWidget(gui, 0.85, 1, 0.85, 1) else GuiColorSetForNextWidget(gui, 0.55, 0.55, 0.55, 1) end
			local clicked = GuiButton(gui, id_base + 200 + i, x + 26, cy + 6, u.name, 0.9)
			GuiTooltip(gui, u.name, upgrade_tooltip(u, on))
			if (left or clicked) and not blocked() and editable() then
				pools.set_on(M.uo, u.id, u.default_on, not on)
				save_upgrades()
				say(string.format("%s %s the upgrade pool", u.name, on and "taken out of" or "added to"))
			end
			i = i + 1
		end
	end
	return n_on
end

local function draw_upgrades(gui, app, now, px, py, w, rows)
	local gx, gy = px + PAD, py + 22
	local col_w = math.floor((w - PAD * 2) / 2)
	GuiColorSetForNextWidget(gui, 1, 0.9, 0.6, 1)
	GuiText(gui, gx, gy, "Wand upgrades - every wand you carry", 0.9)
	GuiColorSetForNextWidget(gui, 1, 0.9, 0.6, 1)
	GuiText(gui, gx + col_w, gy, "Player upgrades - you, for the whole match", 0.9)
	local n_on = upgrade_list(gui, "wand", gx, gy + 14, 4000) + upgrade_list(gui, "player", gx + col_w, gy + 14, 4300)
	local fy = gy + rows * PITCH + 11
	local counts = string.format("Upgrades: %d of %d in the pool (3 per pick, +1 for round losers)", n_on, #upgrades.LIST)
	GuiText(gui, gx, fy, counts, 0.9)
	if n_on < offers.OFFER_COUNT + 1 then
		GuiColorSetForNextWidget(gui, 1, 0.6, 0.4, 1)
		GuiText(gui, gx + GuiGetTextDimensions(gui, counts, 0.9) + 10, fy, "Few upgrades in the pool", 0.8)
	end
	local by = fy + 13
	if not M.read_only then
		local button = button_row(gui, gx, by)
		if button(80, "[All in]") then
			for _, u in ipairs(upgrades.LIST) do pools.set_on(M.uo, u.id, u.default_on, true) end
			save_upgrades()
			say("Every upgrade is in the pool")
		end
		if button(81, "[All out]") then
			for _, u in ipairs(upgrades.LIST) do pools.set_on(M.uo, u.id, u.default_on, false) end
			save_upgrades()
			say("Every upgrade is out of the pool")
		end
		reset_all_button(button, now, function() M.uo = pools.parse(""); save_upgrades() end,
			"The upgrade pool is back to the defaults (spread out)")
	end
	help_line(gui, gx, by + 12, "Left click: in / out of the upgrade pool    Marked: out by default")
	return by
end

-- ------------------------------------------------------------------------------------------- custom perk settings (0.3.20)
-- The settings window over the editor. Drawn with the widget kit at depths in front of everything the editor draws
-- (larger z is deeper; the editor's grid sits at 17-20, its frame at 40, its plain text at 0 - 0.3.21: the window was
-- at 4-8, so the editor's text showed through it, screenshot noita_dev_BmudhboVMH).
local OVERLAY_Z = { panel = -30, hit = -31, button = -32, text = -34 }

local function setting_key(id) return "noita_kilpakentta." .. id end

local function set_setting(id, v)
	ModSettingSetNextValue(setting_key(id), v, false)
	ModSettingSet(setting_key(id), v)
	changed()
end

-- the host's numbers as this game knows them: its own settings, or (a guest) the host's last pools message
local function perk_numbers()
	if M.read_only then
		local src = host_pools.host_strings(true)
		local p = src and src.perks
		if type(p) == "table" then
			return { speed = math.floor((p.aquatic_speed or 1) * 100 + 0.5), range = p.aquatic_range or 90,
				every = math.floor((p.aquatic_every or 72) / 6 + 0.5), damage = math.floor((p.aquatic_damage or 1) * 100 + 0.5),
				still = math.floor((p.stillness_frames or 480) / 60 + 0.5),
				dv_dmg = math.floor((p.divine_damage or 8) * 25 + 0.5), dv_r = p.divine_radius or 180,
				dv_hp = math.floor((p.divine_hp or 0.5) * 100 + 0.5), dv_fuse = math.floor((p.divine_fuse or 120) / 6 + 0.5),
				dk_cd = math.floor((p.ducks_cooldown or 420) / 60 + 0.5), dk_dmg = math.floor((p.ducks_damage or 1) * 100 + 0.5),
				rf_every = math.floor((p.reflux_every or 600) / 60 + 0.5), rf_secs = math.floor((p.reflux_frames or 180) / 60 + 0.5),
				rf_rate = p.reflux_rate or 5,
				cb_secs = math.floor((p.comeback_frames or 1800) / 60 + 0.5), cb_kill = math.floor((p.comeback_bonus or 1800) / 60 + 0.5) }
		end
	end
	local d = config.defaults
	return {
		speed = tonumber(config.setting("aquatic_speed_pct", d.aquatic_speed_pct)) or d.aquatic_speed_pct,
		range = tonumber(config.setting("aquatic_range", d.aquatic_range)) or d.aquatic_range,
		every = tonumber(config.setting("aquatic_every_ds", math.floor(d.aquatic_every * 10 + 0.5))) or 12,
		damage = tonumber(config.setting("aquatic_damage_pct", d.aquatic_damage_pct)) or d.aquatic_damage_pct,
		still = tonumber(config.setting("stillness_seconds", d.stillness_seconds)) or d.stillness_seconds,
		dv_dmg = tonumber(config.setting("divine_damage", d.divine_damage)) or d.divine_damage,
		dv_r = tonumber(config.setting("divine_radius", d.divine_radius)) or d.divine_radius,
		dv_hp = tonumber(config.setting("divine_hp_pct", d.divine_hp_pct)) or d.divine_hp_pct,
		dv_fuse = tonumber(config.setting("divine_fuse_ds", math.floor(d.divine_fuse * 10 + 0.5))) or 20,
		dk_cd = tonumber(config.setting("ducks_cooldown", d.ducks_cooldown)) or d.ducks_cooldown,
		dk_dmg = tonumber(config.setting("ducks_damage_pct", d.ducks_damage_pct)) or d.ducks_damage_pct,
		rf_every = tonumber(config.setting("reflux_every", d.reflux_every)) or d.reflux_every,
		rf_secs = tonumber(config.setting("reflux_seconds", d.reflux_seconds)) or d.reflux_seconds,
		rf_rate = tonumber(config.setting("reflux_rate", d.reflux_rate)) or d.reflux_rate,
		cb_secs = tonumber(config.setting("comeback_seconds", d.comeback_seconds)) or d.comeback_seconds,            -- 0.3.31
		cb_kill = tonumber(config.setting("comeback_kill_seconds", d.comeback_kill_seconds)) or d.comeback_kill_seconds,
	}
end

-- one stepper row of a settings window; returns the next y
local function number_row(gui, id, x, y, label, value, lo, hi, step, shown, setting_id, tip)
	local v = W.stepper(gui, id, x, y, label, value, lo, hi, { step = step, shown = shown, label_w = 120,
		disabled = M.read_only, tooltip = { label, tip } })
	if v ~= value then set_setting(setting_id, v) end
	return y + W.BUTTON_H + 4
end

-- Monstrous Return: its creatures as cards - the creature itself (its own animated sprite), name, HP; click = in / out
-- of the pool, [Try] = become it for the normal polymorph time, here in the waiting room.
-- 0.3.21 (user: "the images of the enemies in the monstrous return perk edit window are small and hard to see, so make
-- those larger"): the creature is drawn from our own copy of its sprite file (data/creature_catalog.lua gs: the game's
-- picture by path, its standing animation, the pivot at the top left) at a whole-number scale that fills its box
-- (2x for most), standing on the box's floor. They used to be scaled to their whole sprite sheet - a few pixels.
local CARD_W, CARD_H, CARD_GAP = 64, 86, 4
local SPRITE_BOX_W, SPRITE_BOX_H = 58, 50
local function creature_scale(gw, gh)
	if not gw or not gh or gw <= 0 or gh <= 0 then return 1 end
	return math.max(1, math.min(4, math.floor(math.min(SPRITE_BOX_W / gw, SPRITE_BOX_H / gh))))
end

local function draw_creatures(gui, app, x, y, w, h)
	local list = creature_entries()
	local cols = math.max(1, math.floor((w + CARD_GAP) / (CARD_W + CARD_GAP)))
	local rows = math.max(1, math.floor((h - 28) / (CARD_H + CARD_GAP)))
	local per_page = cols * rows
	local pages = math.max(1, math.ceil(#list / per_page))
	if M.overlay_page > pages then M.overlay_page = pages end
	local first = (M.overlay_page - 1) * per_page + 1
	local n_on = 0
	for _, e in ipairs(list) do
		if pools.is_on(M.co, e.id, pools.creature_default(e.v)) then n_on = n_on + 1 end
	end
	local x0 = x + math.floor((w - (cols * (CARD_W + CARD_GAP) - CARD_GAP)) / 2)
	for k = first, math.min(#list, first + per_page - 1) do
		local e = list[k]
		local i = k - first
		local cx = x0 + (i % cols) * (CARD_W + CARD_GAP)
		local cy = y + math.floor(i / cols) * (CARD_H + CARD_GAP)
		local def = pools.creature_default(e.v)
		local on = pools.is_on(M.co, e.id, def)
		local hov, left = W.hit(gui, 6000 + i * 2, cx, cy, CARD_W, CARD_H - 15)
		if hov then
			GuiTooltip(gui, e.name, string.format("%d HP, %s%s\n%s\n%s", e.v.hp or 0,
				e.v.fl and "flies freely" or "walks (normal levitation)",
				(e.v.s == "off") and ("  -  out by default: " .. (e.v.why or "?")) or "",
				on and "Monstrous Return can bring a player back as this." or "Not in Monstrous Return's pool.",
				M.read_only and "The host's pool (view only). Try: become it for 10 s." or "Left click: in / out.   Try: become it for 10 s."))
		end
		W.frame(gui, 6001 + i * 2, cx, cy, CARD_W, CARD_H, on and 1 or 0.6, hov, OVERLAY_Z.panel - 1)
		-- the creature, standing on the floor of its box, as big as fits in whole steps
		if e.v.gs and e.v.gs ~= "" then
			local scale = creature_scale(e.v.gw, e.v.gh)
			local iw, ih = (e.v.gw or 16) * scale, (e.v.gh or 16) * scale
			GuiZSetForNextWidget(gui, OVERLAY_Z.text + 1)
			GuiOptionsAddForNextWidget(gui, 2)               -- GUI_OPTION.NonInteractive: the card's hit area takes the click
			GuiImage(gui, 6500 + i, cx + math.floor((CARD_W - iw) / 2), cy + 3 + (SPRITE_BOX_H - ih), e.v.gs,
				on and 1 or 0.45, scale, scale, 0, LOOP, "stand")
		end
		W.text(gui, cx + 3, cy + SPRITE_BOX_H + 5, W.fit(gui, e.name, CARD_W - 6, 0.7), on and W.C.good or W.C.off, 0.7, OVERLAY_Z.text)
		-- 0.3.23: how a player who is it moves (player/polymorph.lua: flies freely, or the normal levitation)
		W.text(gui, cx + 3, cy + SPRITE_BOX_H + 13, W.fit(gui, string.format("%d HP, %s", e.v.hp or 0,
			e.v.fl and "flies" or "walks"), CARD_W - 6, 0.7), W.C.dim, 0.7, OVERLAY_Z.text)
		if W.button(gui, 6800 + i * 2, cx + 3, cy + CARD_H - 14, "Try", { w = CARD_W - 6, h = 11, scale = 0.8,
			tooltip = { "Try " .. e.name, "Become it for the normal polymorph time (10 s), here in the waiting room.\nThe editor closes so you can move." } }) then
			-- 0.3.23 (user: "After trying out the enemy in the lobby then transforming back, you're unable to move"): the
			-- editor (which froze you) closes FIRST - closing it after the polymorph unfroze the creature, and the body
			-- stored away meanwhile came back frozen
			M.close()
			local ok, why = custom_perks.preview(app, e.id)
			if ok then
				log.screen("You are %s for 10 s (a preview)", e.name)
			else
				log.screen("Try: %s", why or "not possible now")
			end
			return
		end
		if left and editable() then
			pools.set_on(M.co, e.id, def, not on)
			save_creatures()
			say(string.format("%s %s Monstrous Return's pool", e.name, on and "taken out of" or "added to"))
		end
	end
	local fy = y + rows * (CARD_H + CARD_GAP) + 2
	W.text(gui, x, fy, string.format("%d of %d creatures in the pool", n_on, #list), n_on > 0 and W.C.text or W.C.bad, 1, OVERLAY_Z.text)
	if pages > 1 then
		local label = string.format("Page %d/%d", M.overlay_page, pages)
		local lw = W.size(gui, label)
		local lx = x + w - lw - 40
		if W.button(gui, 6990, lx - 18, fy - 2, "<", { w = 15, disabled = M.overlay_page <= 1 }) then M.overlay_page = M.overlay_page - 1 end
		W.text(gui, lx, fy, label, W.C.dim, 1, OVERLAY_Z.text)
		if W.button(gui, 6992, lx + lw + 4, fy - 2, ">", { w = 15, disabled = M.overlay_page >= pages }) then M.overlay_page = M.overlay_page + 1 end
	end
end

local function draw_aquatic(gui, x, y)
	local n = perk_numbers()
	y = number_row(gui, 7000, x, y, "Speed in water", n.speed, 0, 300, 25, "+" .. n.speed .. " %", "aquatic_speed_pct",
		"How much faster a player with Child of the Deep moves in water (a push on top of the lower drag).")
	y = number_row(gui, 7010, x, y, "Tentacle reach", n.range, 30, 250, 10, n.range .. " px", "aquatic_range",
		"Enemies this close to a player in water get lashed.")
	y = number_row(gui, 7020, x, y, "Lash every", n.every, 3, 50, 1, string.format("%.1f s", n.every / 10), "aquatic_every_ds",
		"Time between two lashes at the same enemy.")
	y = number_row(gui, 7030, x, y, "Tentacle damage", n.damage, 25, 400, 25, n.damage .. " %", "aquatic_damage_pct",
		"Of the game's own Tentacles perk tentacle (25 a hit).")
	return y
end

local function draw_stillness(gui, x, y)
	local n = perk_numbers()
	return number_row(gui, 7100, x, y, "Time to heal", n.still, 2, 30, 1, n.still .. " s", "stillness_seconds",
		"How long a player stands still (the sigil being drawn) before healing to full. Your choice: 8 s.")
end

-- 0.3.24 Divine Intervention (perks/divine.lua): the holy bomb's damage and reach, the health a kill brings you back with
local function draw_divine(gui, x, y)
	local n = perk_numbers()
	y = number_row(gui, 7200, x, y, "Bomb damage", n.dv_dmg, 25, 1000, 25, tostring(n.dv_dmg), "divine_damage",
		"The holy bomb left where the player fell. The game's own holy bomb: 200 (players start with 100 HP).")
	y = number_row(gui, 7210, x, y, "Blast radius", n.dv_r, 40, 300, 10, n.dv_r .. " px", "divine_radius",
		"How far the blast reaches. The game's own holy bomb: 180 px. A ring of sparks shows it while the fuse burns.")
	y = number_row(gui, 7220, x, y, "Health on return", n.dv_hp, 10, 100, 10, n.dv_hp .. " %", "divine_hp_pct",
		"Of the player's max health, when the bomb's kill brings them back. Your choice: 50 %.")
	y = number_row(gui, 7230, x, y, "Fuse", n.dv_fuse, 5, 50, 5, string.format("%.1f s", n.dv_fuse / 10), "divine_fuse_ds",
		"From the fall to the blast. Your choice: 2 s.")
	return y
end

-- 0.3.25 "Duck you!" (perks/ducks.lua): the cooldown and the ducks' damage
local function draw_ducks(gui, x, y)
	local n = perk_numbers()
	y = number_row(gui, 7300, x, y, "Cooldown", n.dk_cd, 1, 30, 1, n.dk_cd .. " s", "ducks_cooldown",
		"After a flock of ducks, this long before an enemy's hit sends the next. Your choice: 7 s.")
	y = number_row(gui, 7310, x, y, "Duck damage", n.dk_dmg, 10, 300, 10, n.dk_dmg .. " %", "ducks_damage_pct",
		"Of the Flock of Ducks spell's own ducks. Each of the three does 40 on the hit, 30 fire and a 60 burst\n(all three scaled). Applies from the next fight.")
	return y
end

-- 0.3.29 "Acid Reflux" (perks/reflux.lua): how often, how long, how much
local function draw_reflux(gui, x, y)
	local n = perk_numbers()
	y = number_row(gui, 7400, x, y, "Every", n.rf_every, 3, 60, 1, n.rf_every .. " s", "reflux_every",
		"Seconds between the starts of two acid streams, counted from FIGHT!. Your choice: 10 s.")
	y = number_row(gui, 7410, x, y, "Stream length", n.rf_secs, 1, 10, 1, n.rf_secs .. " s", "reflux_seconds",
		"How long each stream lasts. Your choice: 3 s.")
	y = number_row(gui, 7420, x, y, "Amount", n.rf_rate, 1, 20, 1, n.rf_rate .. " a frame", "reflux_rate",
		"Drops of acid a frame (the game's own vomit: 1-2). Your choice: a strong jet, 5.")
	return y
end

local function draw_overlay(gui, app, px, py, w, h)
	local id = M.overlay
	local p = offers.all_perks()[id]
	if not p then M.overlay = nil return end
	local saved = W.Z
	W.Z = OVERLAY_Z
	local ow, oh, ox, oy
	if p.cfg == "creatures" then
		-- 0.3.21: as big as the screen allows (bigger cards: three rows of up to nine)
		local sw, sh = GuiGetScreenDimensions(gui)
		ow, oh = math.min(sw - 16, 620), math.min(sh - 12, 3 * (CARD_H + CARD_GAP) + 70 + W.BUTTON_H + 4)
		ox, oy = math.floor((sw - ow) / 2), math.floor((sh - oh) / 2)
	else
		ow, oh = 300, (p.cfg == "aquatic" or p.cfg == "divine") and 140 or (p.cfg == "reflux") and 115
			or (p.cfg == "ducks") and 90 or 80
		ox, oy = px + math.floor((w - ow) / 2), py + math.floor((h - oh) / 2) + 6
	end
	-- the window takes the mouse: nothing under it reacts
	W.hit(gui, 5000, ox, oy, ow, oh)
	W.frame(gui, 5001, ox, oy, ow, oh, 1, true, OVERLAY_Z.panel)
	local x, y = ox + W.PAD, oy + W.PAD
	local iw = ow - 2 * W.PAD
	if p.ic then
		GuiZSetForNextWidget(gui, OVERLAY_Z.text)
		GuiImage(gui, 5002, x, y - 2, p.ic, 1, 1, 1)
	end
	W.text(gui, x + 20, y, offers.translate(p.n, id) .. (M.read_only and "  (the host's settings - view only)" or "  - settings"), W.C.title, 1, OVERLAY_Z.text)
	if W.button(gui, 5004, x + iw - 50, y - 3, "Close", { w = 50 }) then M.overlay = nil end
	W.rule(gui, 5006, x, y + 13, iw)
	y = y + 18
	if p.cfg == "creatures" then
		-- 0.3.31: the creature's clock - how long it has to take a life, and the time each one adds
		local n = perk_numbers()
		number_row(gui, 7500, x, y, "Time to kill", n.cb_secs, 10, 120, 5, n.cb_secs .. " s", "comeback_seconds",
			"How long a player's creature has to knock another player out of the fight.\nWhen it runs out, the player is out. Your choice: 30 s.")
		y = number_row(gui, 7520, x + math.floor(iw / 2), y, "Time per kill", n.cb_kill, 0, 120, 5, "+" .. n.cb_kill .. " s",
			"comeback_kill_seconds", "Added to the creature's time for every player it knocks out of the fight. Your choice: 30 s.")
		W.text(gui, x, y, "The creatures a player can come back as (once per fight, until its time runs out or it dies). Try one here first.", W.C.dim, 0.8, OVERLAY_Z.text)
		draw_creatures(gui, app, x, y + 11, iw, oh - (y + 11 - oy) - W.PAD)
	elseif p.cfg == "aquatic" then
		draw_aquatic(gui, x, y)
	elseif p.cfg == "stillness" then
		draw_stillness(gui, x, y)
	elseif p.cfg == "divine" then
		draw_divine(gui, x, y)
	elseif p.cfg == "ducks" then
		draw_ducks(gui, x, y)
	elseif p.cfg == "reflux" then
		draw_reflux(gui, x, y)
	end
	W.Z = saved
end

-- ------------------------------------------------------------------------------------------- the window
function M.draw(gui, app, now)
	if not M.open then return end
	if not M.cache then rebuild() end
	local sw, sh = GuiGetScreenDimensions(gui)
	local rows = math.max(4, math.min(11, math.floor((sh - 110) / PITCH)))
	local w = COLS * PITCH + PAD * 2
	local h = 46 + rows * PITCH + 46
	local px, py = math.floor((sw - w) / 2), math.max(4, math.floor((sh - h) / 2))
	GuiZSetForNextWidget(gui, 40)
	GuiImageNinePiece(gui, 1, px, py, w, h, 1, ART.frame, ART.frame)

	-- title + the tabs (Spells / Perks / Items / Upgrades)
	GuiColorSetForNextWidget(gui, 1, 0.9, 0.6, 1)
	GuiText(gui, px + PAD, py + 5, "Draft pools:")
	local mx = px + PAD + GuiGetTextDimensions(gui, "Draft pools:") + 8
	for i, m in ipairs(MODES) do
		local selected = M.mode == m.id
		local label = selected and ("[" .. m.label .. "]") or m.label
		if selected then GuiColorSetForNextWidget(gui, 1, 0.9, 0.6, 1) else GuiColorSetForNextWidget(gui, 0.7, 0.8, 1, 1) end
		if GuiButton(gui, 100 + i, mx, py + 5, label) and not selected and not blocked() then
			M.mode, M.page, M.reset_armed_until = m.id, 1, 0
		end
		mx = mx + GuiGetTextDimensions(gui, label) + 10
	end
	local note
	if M.read_only then
		note = M.no_host_data and "The host's pools haven't arrived yet - the defaults (view only)"
			or "The HOST's pools - view only"
	else
		note = app.net.is_host() and "Picks use these pools (you are the host)" or "Picks use these pools"
	end
	local nw = GuiGetTextDimensions(gui, note, 0.8)
	if M.read_only then GuiColorSetForNextWidget(gui, 1, 0.8, 0.45, 1) else GuiColorSetForNextWidget(gui, 0.75, 0.75, 0.75, 1) end
	GuiText(gui, px + w - PAD - nw, py + 6, note, 0.8)

	local by
	if M.mode == "perks" then
		by = draw_perks(gui, app, now, px, py, w, rows)
	elseif M.mode == "items" then
		by = draw_items(gui, app, now, px, py, w, rows)
	elseif M.mode == "upgrades" then
		by = draw_upgrades(gui, app, now, px, py, w, rows)
	else
		by = draw_spells(gui, app, now, px, py, w, rows)
	end

	GuiColorSetForNextWidget(gui, 0.5, 1, 0.5, 1)
	if GuiButton(gui, 84, px + w - PAD - GuiGetTextDimensions(gui, "[Close]"), by, "[Close]") and not blocked() then
		M.close()
		return
	end
	if M.msg and now < M.msg_until then
		GuiColorSetForNextWidget(gui, 1, 0.9, 0.6, 1)
		local mw = GuiGetTextDimensions(gui, M.msg, 0.85)
		GuiText(gui, px + (w - mw) / 2, py + h + 3, M.msg, 0.85)
	end
	if M.menu then draw_column_menu(gui) end
	if M.overlay and M.mode == "perks" then
		draw_overlay(gui, app, px, py, w, h)
	else
		M.overlay = nil
	end
end

return M
