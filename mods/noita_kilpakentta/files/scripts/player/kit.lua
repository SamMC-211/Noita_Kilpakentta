-- The items a player fights with (0.3.20). Every game handles its own player; Entangled Worlds sends the inventory to
-- the others (force_update_inventory).
--   * Two flasks at every fight start (user 2026-12-07: "The player should get a potion of water and a second random
--     potion using the list that you can have at the start of any noita game ... (you always get your water potion and
--     a new random potion)"; answers: every fight start, the starting-flask list): a full water flask, and a flask
--     rolled from the game's own starting-flask list (data/scripts/items/potion_starting.lua, the same odds).
--   * The drafted items (user: "An Item section to the draft round (you get items back at the start of each round)"):
--     every item this player took in the draft comes back, full, at every fight start. Noita has four item slots and
--     the flasks take two, so a player keeps two drafted items; taking more asks which go (answer "Pick which one to
--     drop", ui/pick_panel.lua). 0.3.21: the items are the spell draft's last column (an item counts as a pick).
--   * At a fight start the item slots hold exactly this kit: whatever else is there goes (a used-up flask, a stone
--     thrown away last fight...). Wands and spells are never touched.
-- Host setting Match & fights > Flasks each fight: water + random (default) | water only | none.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local util = dofile_once("mods/noita_kilpakentta/files/scripts/core/util.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")

local M = {
	drafted = {},          -- item ids this player drafted this match, oldest first (at most MAX_DRAFTED)
	last_random = nil,     -- the material of the last random flask (dev panel)
}
M.MAX_DRAFTED = 2
M.TAG = "nk_kit"                   -- every item the kit made
M.FLASK = "data/entities/items/pickup/potion_empty.xml"
M.FILL = 1000                      -- a full flask (potion.xml: barrel_size 1000)
M.GLOBAL = "nk_kit_items"          -- the drafted ids, comma separated (survives a reload of the mod's Lua)

local catalog = nil
local function items()
	if catalog == nil then
		local ok, data = pcall(dofile_once, "mods/noita_kilpakentta/files/data/item_catalog.lua")
		catalog = (ok and type(data) == "table" and data.items) or {}
	end
	return catalog
end

local function save()
	GlobalsSetValue(M.GLOBAL, table.concat(M.drafted, ","))
end

-- the drafted list from Globals (a fresh Lua state in the same run)
function M.load()
	M.drafted = {}
	for id in string.gmatch(GlobalsGetValue(M.GLOBAL, ""), "[^,]+") do
		if items()[id] then table.insert(M.drafted, id) end
	end
end

-- the game's starting-flask list (potion_a_materials in data/scripts/items/potion_starting.lua): mostly water and its
-- cousins, sometimes blood, acid, the polymorph liquids, berserkium, pheromone or hastium, rarely slime or powder
function M.random_material(seed_a, seed_b)
	SetRandomSeed(seed_a, seed_b)
	local r = Random(1, 100)
	if r <= 65 then
		r = Random(1, 100)
		if r <= 10 then return "mud" end
		if r <= 20 then return "water_swamp" end
		if r <= 30 then return "water_salt" end
		if r <= 40 then return "swamp" end
		if r <= 50 then return "snow" end
		return "water"
	elseif r <= 70 then
		return "blood"
	elseif r <= 99 then
		local list = { "acid", "magic_liquid_polymorph", "magic_liquid_random_polymorph", "magic_liquid_berserk",
			"magic_liquid_charm", "magic_liquid_movement_faster" }
		return list[Random(1, #list)]
	end
	local rare = { "slime", "gunpowder_unstable" }
	return rare[Random(1, #rare)]
end

local function flask(material, x, y)
	local e = EntityLoad(M.FLASK, x, y)
	if not e or e == 0 then return nil end
	AddMaterialInventoryMaterial(e, material, M.FILL)
	return e
end

-- a new entity for item `id` (catalog), or nil
function M.make_item(id, x, y)
	local it = items()[id]
	if not it then return nil end
	if it.m then return flask(it.m, x, y) end
	local e = EntityLoad(it.f, x, y)
	if not e or e == 0 then return nil end
	return e
end

local function is_spell_card(e)
	return EntityGetFirstComponentIncludingDisabled(e, "ItemActionComponent") ~= nil
end

local function is_wand(e)
	local ab = EntityGetFirstComponentIncludingDisabled(e, "AbilityComponent")
	return ab ~= nil and ComponentGetValue2(ab, "use_gun_script") == true
end

-- the item slots: every item that is neither a wand nor a spell card
local function held_items(player)
	local out = {}
	for _, e in ipairs(GameGetAllInventoryItems(player) or {}) do
		if not is_wand(e) and not is_spell_card(e) then table.insert(out, e) end
	end
	return out
end

local function pick_up(player, e)
	if not e then return false end
	EntityAddTag(e, M.TAG)
	GamePickUpInventoryItem(player, e, false)
	return true
end

-- Fight start: the item slots become exactly the kit. potions = "water_random" | "water" | "off"; seed = the fight's
-- number (with the player, it rolls the random flask). Returns how many items were given.
function M.give(app, player, potions, seed)
	if not putil.alive(player) then return 0 end
	local removed = 0
	for _, e in ipairs(held_items(player)) do
		GameKillInventoryItem(player, e)
		removed = removed + 1
	end
	local x, y = EntityGetTransform(player)
	local n = 0
	potions = potions or "water_random"
	if potions ~= "off" then
		if pick_up(player, flask("water", x, y)) then n = n + 1 end
		if potions == "water_random" then
			local mat = M.random_material((seed or GameGetFrameNum()) * 7919 + 13, util.hash(tostring(app.net.my_peer_id())))
			M.last_random = mat
			if pick_up(player, flask(mat, x, y)) then n = n + 1 end
		end
	end
	for _, id in ipairs(M.drafted) do
		if pick_up(player, M.make_item(id, x, y)) then n = n + 1 else log.warn("kit: item %s could not be made", id) end
	end
	app.net.force_update_inventory()
	log.info("kit: %d item(s) (%s%s), %d old item(s) removed", n, potions,
		(#M.drafted > 0) and (", drafted " .. table.concat(M.drafted, ",")) or "", removed)
	return n
end

-- the drafted item's entity the player carries (the first one made from that id), or nil
local function carried(player, id)
	local it = items()[id]
	if not it then return nil end
	for _, e in ipairs(held_items(player)) do
		if EntityHasTag(e, M.TAG) and EntityGetFilename(e) == (it.f or M.FLASK) then
			if not it.m then return e end
			local main = GetMaterialInventoryMainMaterial(e, false)
			if main ~= 0 and CellFactory_GetName(main) == it.m then return e end
		end
	end
	return nil
end

-- 0.3.21 (items in the spell draft): the drafted items become `keep` (ids already drafted, oldest first) + `new` (ids
-- taken now). Whatever was drafted and is not kept goes from the inventory now; the new ones are given now (to try in
-- the test window) - and all of them come back, full, at every fight start. At most MAX_DRAFTED are kept (the newest).
function M.set_drafted(app, player, keep, new)
	local final = {}
	for _, id in ipairs(keep or {}) do if items()[id] then table.insert(final, id) end end
	for _, id in ipairs(new or {}) do if items()[id] then table.insert(final, id) end end
	while #final > M.MAX_DRAFTED do table.remove(final, 1) end
	local kept = {}
	for _, id in ipairs(final) do kept[id] = (kept[id] or 0) + 1 end
	local dropped = {}
	if putil.alive(player) then
		for _, id in ipairs(M.drafted) do
			if (kept[id] or 0) > 0 then
				kept[id] = kept[id] - 1
			else
				local e = carried(player, id)
				if e then GameKillInventoryItem(player, e) end
				table.insert(dropped, id)
			end
		end
		local x, y = EntityGetTransform(player)
		local had = {}
		for _, id in ipairs(M.drafted) do had[id] = (had[id] or 0) + 1 end
		for _, id in ipairs(final) do
			if (had[id] or 0) > 0 then
				had[id] = had[id] - 1
			else
				pick_up(player, M.make_item(id, x, y))
			end
		end
		app.net.force_update_inventory()
	end
	M.drafted = final
	save()
	log.info("kit: drafted items now %s%s", (#final > 0) and table.concat(final, ",") or "none",
		(#dropped > 0) and (" (gave up " .. table.concat(dropped, ",") .. ")") or "")
	return dropped
end

function M.full() return #M.drafted >= M.MAX_DRAFTED end

-- a new game: no drafted items
function M.reset()
	M.drafted = {}
	save()
end

-- dev panel
function M.status_line()
	local names = {}
	for _, id in ipairs(M.drafted) do table.insert(names, id) end
	return string.format("Kit: water + %s; drafted: %s", tostring(M.last_random or "random"),
		(#names > 0) and table.concat(names, ", ") or "none")
end

return M
