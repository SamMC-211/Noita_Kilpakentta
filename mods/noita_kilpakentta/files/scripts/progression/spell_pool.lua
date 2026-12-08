-- The draft's spell pool as the host set it up in the spell-pool editor (ui/pool_editor.lua). Stored in the Mod Setting
-- "noita_kilpakentta.draft_pool" as overrides against the rules file (tools/data/spell_rules.json -> spell catalog):
--   +ID          on, although the rules ban or exclude it
--   -ID          off, although the rules allow it
--   ID>column    offered in another draft column (damage | digging | modifier | combo | support | world)
-- comma separated. The host sends the string with every spell draft (PHASE payload "pool"), so everyone drafts from
-- the same pool, and edits apply from the next draft on. Only overrides are stored, so the rules file still decides
-- everything nobody touched.
local M = {}

M.SETTING = "noita_kilpakentta.draft_pool"
M.COLUMNS = { "damage", "digging", "modifier", "combo", "support", "world" }   -- same order as offers.CATEGORY_ORDER

local VALID = {}
for _, c in ipairs(M.COLUMNS) do VALID[c] = true end

local function trim(s) return (string.gsub(s, "^%s*(.-)%s*$", "%1")) end

-- "..." -> { on = { ID = true|false }, col = { ID = column } }
function M.parse(str)
	local o = { on = {}, col = {} }
	for tok in string.gmatch(tostring(str or ""), "[^,]+") do
		tok = trim(tok)
		local sign, id = string.match(tok, "^([%+%-])([%w_]+)$")
		if sign then
			o.on[id] = (sign == "+")
		else
			local cid, col = string.match(tok, "^([%w_]+)>(%a+)$")
			if cid and VALID[col] then o.col[cid] = col end
		end
	end
	return o
end

local function sorted_keys(t)
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	table.sort(keys)
	return keys
end

function M.serialize(o)
	local toks = {}
	for _, id in ipairs(sorted_keys(o.on)) do toks[#toks + 1] = (o.on[id] and "+" or "-") .. id end
	for _, id in ipairs(sorted_keys(o.col)) do toks[#toks + 1] = id .. ">" .. o.col[id] end
	return table.concat(toks, ",")
end

function M.load_string()
	local v = ModSettingGet(M.SETTING)
	return type(v) == "string" and v or ""
end

function M.load() return M.parse(M.load_string()) end
function M.save(o) ModSettingSet(M.SETTING, M.serialize(o)) end

-- catalog entry s (spell_catalog.lua): what the rules say
function M.default_on(s) return s.s == nil or s.s == "ok" end

function M.is_on(id, s, o)
	local v = o and o.on[id]
	if v ~= nil then return v end
	return M.default_on(s)
end

function M.column(id, s, o)
	return (o and o.col[id]) or s.c
end

-- setters keep the stored string short: an override equal to the rules is dropped
function M.set_on(o, id, s, on)
	if on == M.default_on(s) then o.on[id] = nil else o.on[id] = on end
end

function M.set_column(o, id, s, col)
	if col == s.c then o.col[id] = nil else o.col[id] = col end
end

-- back to the rules for one spell
function M.reset(o, id)
	o.on[id], o.col[id] = nil, nil
end

return M
