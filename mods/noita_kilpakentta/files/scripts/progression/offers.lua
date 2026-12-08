-- What a player is offered in each pick sub-phase.
--   spells (GAME_DESIGN.md §6.1, Phase 6 rules): draft_categories spells PER CATEGORY (2 each = 10), weighted by the
--          vanilla spawn probability at the highest allowed tier; tier = tier_start + (phase-1)*tier_step (max
--          tier_max; levels above 6 count as 4); a frozen spell is guaranteed in its category; a freeze costs
--          freeze_penalty fewer spells, taken from the largest categories, never below spell_picks + 1.
--   perk:  OFFER_COUNT perks from the host's perk pool (progression/pools.lua; defaults: perk catalog status ok -
--          Glass Cannon is off by default since 0.3.17), honouring the game's stacking rules for this player
--   card:  OFFER_COUNT upgrades from the host's upgrade pool: wand upgrades (every wand you carry) and, since 0.3.17,
--          player upgrades (progression/upgrades.lua)
-- Names and icons come from the generated catalogs (name keys translated at runtime, icons drawn by path).
-- Offers are deterministic per (phase seed, player). The host's pools (edited in the pool editor) travel with each
-- pick: which spells are in the draft and in which column, which perks and which upgrades can be offered.
local util = dofile_once("mods/noita_kilpakentta/files/scripts/core/util.lua")
local pool = dofile_once("mods/noita_kilpakentta/files/scripts/progression/spell_pool.lua")
local pools = dofile_once("mods/noita_kilpakentta/files/scripts/progression/pools.lua")
local upgrades = dofile_once("mods/noita_kilpakentta/files/scripts/progression/upgrades.lua")

local M = {}

M.OFFER_COUNT = 3
M.CATEGORY_ORDER = { "damage", "digging", "modifier", "combo", "support", "world" }
M.CATEGORY_SHORT = { damage = "Damage", digging = "Digging", modifier = "Modifiers", combo = "Combo", support = "Support",
	world = "World", items = "Items" }   -- combo = triggers, timers, expiration triggers and multicasts (user 2026-12-03);
	                                     -- items: 0.3.21, the spell draft's item column
M.DEFAULT_PER_CATEGORY = 2
M.FORCED_WEIGHT = 0.25   -- a spell switched on in the pool editor that the game itself never spawns at this tier

local function catalog(path, key)
	local ok, data = pcall(dofile_once, path)
	return (ok and type(data) == "table" and data[key]) or {}
end

local function spells() return catalog("mods/noita_kilpakentta/files/data/spell_catalog.lua", "spells") end
M.all_spells = spells

-- 0.3.20: the game's perks (the catalog) + the mod's own (perks/custom_perk_defs.lua; custom = true, cfg = the kind of
-- settings its right click opens in the pool editor), one table
local all_perks_cache = nil
local function perks()
	if all_perks_cache then return all_perks_cache end
	local out = {}
	for id, p in pairs(catalog("mods/noita_kilpakentta/files/data/perk_catalog.lua", "perks")) do out[id] = p end
	local ok, defs = pcall(dofile_once, "mods/noita_kilpakentta/files/scripts/perks/custom_perk_defs.lua")
	if ok and type(defs) == "table" then
		for _, d in ipairs(defs.LIST or {}) do
			out[d.id] = { s = d.status or "ok", n = d.name, d = d.desc, ic = d.icon, custom = true, cfg = d.cfg, o = d.order }
		end
	end
	all_perks_cache = out
	return out
end
M.all_perks = perks

-- 0.3.20: the item pick (tools/data/item_rules.json) and the creatures of Monstrous Return (creature_rules.json)
function M.all_items() return catalog("mods/noita_kilpakentta/files/data/item_catalog.lua", "items") end
function M.all_creatures() return catalog("mods/noita_kilpakentta/files/data/creature_catalog.lua", "creatures") end

local function numbers(csv)
	local out = {}
	for part in string.gmatch(tostring(csv or ""), "[^,]+") do table.insert(out, tonumber(part) or 0) end
	return out
end

local function translate(key, fallback)
	if not key or key == "" then return fallback end
	if string.sub(key, 1, 1) ~= "$" then return key end      -- 0.3.20: the mod's own perks have plain English names
	local s = GameTextGetTranslatedOrNot(key)
	if not s or s == "" or s == key then return fallback end
	return s
end

M.translate = translate

-- 0.3.20: an item's name and description in the player's language (flasks: "Flask of <material>")
function M.item_name(id)
	local it = M.all_items()[id]
	if not it then return id end
	if it.m then
		local mat = translate(it.mu, it.m)
		return "Flask of " .. string.lower(mat)
	end
	return translate(it.n, it.en or id)
end

function M.item_desc(id)
	local it = M.all_items()[id]
	if not it then return "" end
	if it.m then return "A full flask - drink it, throw it, or pour it out." end
	return translate(it.d, "")
end

function M.creature_name(id)
	local c = M.all_creatures()[id]
	if not c then return id end
	return translate(c.n, c.en or id)
end

-- spell id -> display info (also used by the summary strip and the pool editor); col = the draft column it is
-- offered in (default: the rules' column)
function M.spell_info(id, col)
	local s = spells()[id] or {}
	return { id = id, name = translate(s.n, id), icon = s.sp, type = s.t or "projectile", cat = col or s.c,
		desc = translate(s.d, ""), uses = s.u, mana = s.m }
end

function M.tier_for(phase_no, t)
	return math.min(t.tier_max or 6, (t.tier_start or 1) + ((phase_no or 1) - 1) * (t.tier_step or 1))
end

-- weight of a spell at a tier: the vanilla probability at its highest level <= tier (levels > 6 count as 4).
-- forced = switched on in the pool editor: if the game would never spawn it by now, it still gets a small chance.
local function spell_weight(s, tier, forced)
	local lvs, prs = numbers(s.lv), numbers(s.pr)
	local best, w, lowest = -1, 0, nil
	for i, lv in ipairs(lvs) do
		local eff = (lv > 6) and 4 or lv
		if lowest == nil or eff < lowest then lowest = eff end
		if eff <= tier and eff >= best then best, w = eff, prs[i] or 0 end
	end
	if forced and w <= 0 and (lowest == nil or lowest <= tier) then w = M.FORCED_WEIGHT end
	return w
end

-- counts per category for this offer (freeze penalty applied)
local function category_counts(t, frozen_cat)
	local counts, total = {}, 0
	for _, cat in ipairs(M.CATEGORY_ORDER) do
		local n = (t.draft_categories and t.draft_categories[cat]) or M.DEFAULT_PER_CATEGORY
		counts[cat] = n
		total = total + n
	end
	if frozen_cat then
		local floor_total = (t.spell_picks or 2) + 1
		local remove = math.min(t.freeze_penalty or 2, math.max(0, total - floor_total))
		for _ = 1, remove do
			local best = nil
			for _, cat in ipairs(M.CATEGORY_ORDER) do
				local min_keep = (cat == frozen_cat) and 1 or 0
				if counts[cat] > min_keep and (best == nil or counts[cat] > counts[best]) then best = cat end
			end
			if not best then break end
			counts[best] = counts[best] - 1
		end
	end
	return counts
end

-- The spell offer: list of { id, name, icon, type, cat, frozen } grouped by category in CATEGORY_ORDER.
-- pool_str = the host's spell pool (spell_pool.lua format; "" = the rules file as it is).
-- 0.3.21 (user: "I want it to be another column in the spell select portion of the draft phase, not its own round"):
-- opts = { items = bool, item_pool = the host's item pool string, have = the item ids this player drafted already }:
-- after the spell columns, a column of items (as many as a spell column; type "item", cat "items", item = true).
function M.spell_offer(phase, peer, t, frozen_id, pool_str, opts)
	local tier = M.tier_for(phase.phase_no, t)
	local all = spells()
	local o = pool.parse(pool_str or "")
	local frozen_cat = frozen_id and all[frozen_id] and pool.column(frozen_id, all[frozen_id], o) or nil
	local counts = category_counts(t, frozen_cat)
	local by_cat = {}
	local ids = {}
	for id in pairs(all) do table.insert(ids, id) end
	table.sort(ids)                                    -- same order on every client
	for _, id in ipairs(ids) do
		local s = all[id]
		if id ~= frozen_id and pool.is_on(id, s, o) then
			local w = spell_weight(s, tier, o.on[id] == true)
			if w > 0 then
				local col = pool.column(id, s, o)
				by_cat[col] = by_cat[col] or {}
				table.insert(by_cat[col], { value = id, weight = w })
			end
		end
	end
	local out = {}
	local salt = util.hash(tostring(peer)) + (phase.phase_no or 1) * 97
	for ci, cat in ipairs(M.CATEGORY_ORDER) do
		local n = counts[cat] or 0
		if n > 0 then
			if frozen_cat == cat then
				local info = M.spell_info(frozen_id, cat)
				info.frozen = true
				table.insert(out, info)
				n = n - 1
			end
			for _, id in ipairs(util.weighted_sample(by_cat[cat] or {}, n, phase.seed or 1, salt + ci * 31)) do
				table.insert(out, M.spell_info(id, cat))
			end
		end
	end
	-- 0.3.21: the item column (the host's item pool; an item already drafted isn't offered again)
	if opts and opts.items then
		local io = pools.parse(opts.item_pool or "")
		local held = {}
		for _, id in ipairs(opts.have or {}) do held[id] = true end
		local cand = {}
		local all_items = M.all_items()
		local item_ids = {}
		for id in pairs(all_items) do table.insert(item_ids, id) end
		table.sort(item_ids)                           -- same order on every client
		for _, id in ipairs(item_ids) do
			local it = all_items[id]
			if it.s ~= "banned" and pools.is_on(io, id, pools.item_default(it)) and not held[id] then
				table.insert(cand, { value = id, weight = 1 })
			end
		end
		local n = (t.draft_categories and (t.draft_categories.items or t.draft_categories.damage)) or M.DEFAULT_PER_CATEGORY
		for _, id in ipairs(util.weighted_sample(cand, n, phase.seed or 1, salt + 977)) do
			local it = all_items[id]
			table.insert(out, { id = id, name = M.item_name(id), icon = it.ic, type = "item", cat = "items", item = true,
				color = it.c, desc = M.item_desc(id) .. "\nAn item: yours again, full, at the start of every fight (two at most)." })
		end
	end
	return out, tier
end

local function pick_n(list, n, seed, salt)
	table.sort(list)
	local idx = {}
	for i = 1, #list do idx[i] = i end
	util.shuffle(idx, seed, salt)
	local out = {}
	for i = 1, math.min(n, #idx) do out[i] = list[idx[i]] end
	return out
end

-- perk description key (catalog field d since 0.3.17; older catalogs: derived from the name key)
function M.perk_desc(p)
	return translate(p.d or (p.n and (string.gsub(p.n, "^%$perk_", "$perkdesc_"))), "")
end

-- the game's stacking rules for THIS game's player (GAME_DESIGN §6.2): a perk he has comes again only if it stacks,
-- and never past its stackable maximum
function M.perk_allowed(id, p)
	local flag = "PERK_PICKED_" .. id                      -- get_perk_picked_flag_name (data/scripts/perks/perk_list.lua)
	local count = tonumber(GlobalsGetValue(flag .. "_PICKUP_COUNT", "0")) or 0
	if count <= 0 and not GameHasFlagRun(flag) then return true end
	if not p.st then return false end
	return not (p.mx and count >= p.mx)
end

-- perk / upgrade offers (single pick): list of { id, name, icon, icon_scale, desc }.
-- pool_str = the host's pool for this pick (progression/pools.lua format; "" = the defaults); player = this game's
-- player (perk stacking, the upgrades' before -> after numbers). (0.3.20's item pick is the spell draft's item column
-- since 0.3.21 - spell_offer.)
function M.generate(kind, phase, peer, t, bonus, pool_str, player)
	local n = M.OFFER_COUNT + (bonus or 0)
	local salt = util.hash(tostring(peer)) + (phase.phase_no or 1) * 97
	local o = pools.parse(pool_str or "")
	local out = {}
	if kind == "perk" then
		local ids = {}
		local all = perks()
		for id, p in pairs(all) do
			if pools.is_on(o, id, pools.perk_default(p)) and M.perk_allowed(id, p) then table.insert(ids, id) end
		end
		for _, id in ipairs(pick_n(ids, n, phase.seed or 1, salt + 7)) do
			local p = all[id]
			table.insert(out, { id = id, name = translate(p.n, id), icon = p.ic, icon_scale = 2, desc = M.perk_desc(p) })
		end
	elseif kind == "card" then
		local ids = {}
		for _, u in ipairs(upgrades.LIST) do
			-- 0.3.18: an upgrade one more pick of which would change nothing (the shield cooldown at its floor) is left out
			if pools.is_on(o, u.id, u.default_on) and upgrades.useful(u.id, t) then table.insert(ids, u.id) end
		end
		for _, id in ipairs(pick_n(ids, n, phase.seed or 1, salt + 13)) do
			local u = upgrades.BY_ID[id]
			table.insert(out, { id = id, name = upgrades.title(id, t), icon = u.icon, icon_scale = u.icon_scale or 2,
				kind = u.kind, desc = upgrades.describe(id, player, t) })
		end
	end
	return out
end

-- "rrggbb" -> r, g, b (0..1), for tinting a flask icon; nil when there is no colour
function M.rgb(hex)
	if type(hex) ~= "string" or #hex ~= 6 then return nil end
	local r, g, b = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
	if not (r and g and b) then return nil end
	return r / 255, g / 255, b / 255
end

return M
