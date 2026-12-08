-- The perk and upgrade draft pools as the host set them up in the pool editor (ui/pool_editor.lua, tabs Perks and
-- Upgrades; 0.3.17, user 2026-12-06: "UI for adjusting the draft pool for perk AND upgrades ... similar to the existing
-- pool for adjusting spells"). Stored like the spell pool (progression/spell_pool.lua): only overrides against the
-- defaults, comma separated, in one Mod Setting per pool:
--   +ID   in the pool, although the default is out
--   -ID   out of the pool, although the default is in
-- Defaults: perks = the perk catalog's status 'ok' (tools/data/perk_rules.json; Glass Cannon is 'off' by default);
-- upgrades = progression/upgrades.lua (default_on; the spread upgrade is off by default).
-- The host's string travels with the perk / upgrade pick (PHASE payload "pool"), so everyone picks from the host's pool
-- and edits apply from the next pick on.
-- 0.3.20: also the item pick's pool (item_pool; defaults = the item catalog's status 'ok', tools/data/item_rules.json)
-- and the creatures of the custom perk Monstrous Return (comeback_pool; the creature catalog, creature_rules.json).
-- Only the host changes them (ui/pool_editor.lua; progression/host_pools.lua sends them to the guests' editors).
local M = {}

M.PERKS = "noita_kilpakentta.perk_pool"
M.UPGRADES = "noita_kilpakentta.upgrade_pool"
M.ITEMS = "noita_kilpakentta.item_pool"           -- 0.3.20
M.CREATURES = "noita_kilpakentta.comeback_pool"   -- 0.3.20

local function trim(s) return (string.gsub(s, "^%s*(.-)%s*$", "%1")) end

-- "..." -> { on = { ID = true|false } }
function M.parse(str)
	local o = { on = {} }
	for tok in string.gmatch(tostring(str or ""), "[^,]+") do
		local sign, id = string.match(trim(tok), "^([%+%-])([%w_]+)$")
		if sign then o.on[id] = (sign == "+") end
	end
	return o
end

function M.serialize(o)
	local keys = {}
	for id in pairs(o.on) do keys[#keys + 1] = id end
	table.sort(keys)
	local toks = {}
	for _, id in ipairs(keys) do toks[#toks + 1] = (o.on[id] and "+" or "-") .. id end
	return table.concat(toks, ",")
end

function M.load_string(setting)
	local v = ModSettingGet(setting)
	return type(v) == "string" and v or ""
end

function M.load(setting) return M.parse(M.load_string(setting)) end
function M.save(setting, o) ModSettingSet(setting, M.serialize(o)) end

function M.is_on(o, id, default_on)
	local v = o and o.on[id]
	if v ~= nil then return v end
	return default_on == true
end

-- an override equal to the default is dropped (the stored string stays short)
function M.set_on(o, id, default_on, on)
	if on == (default_on == true) then o.on[id] = nil else o.on[id] = on end
end

function M.reset(o, id) o.on[id] = nil end

-- perk catalog entry -> in the pool by default?
function M.perk_default(p) return p ~= nil and p.s == "ok" end

-- 0.3.20: item / creature catalog entries -> in the pool by default? (same rule)
M.item_default = M.perk_default
M.creature_default = M.perk_default

return M
