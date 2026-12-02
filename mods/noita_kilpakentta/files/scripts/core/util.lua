-- Small pure helpers. Randomness: ALWAYS seed explicitly (SetRandomSeed) from a host-broadcast seed so every
-- client computes the same offers. Never rely on frame-number seeding for anything that must match across peers.
local M = {}

function M.shallow_copy(t)
	local out = {}
	for k, v in pairs(t) do out[k] = v end
	return out
end

function M.contains(list, value)
	for _, v in ipairs(list) do
		if v == value then return true end
	end
	return false
end

-- Deterministic Fisher-Yates shuffle (in place). seed_a/seed_b feed SetRandomSeed.
function M.shuffle(list, seed_a, seed_b)
	SetRandomSeed(seed_a, seed_b)
	for i = #list, 2, -1 do
		local j = Random(1, i)
		list[i], list[j] = list[j], list[i]
	end
	return list
end

-- Weighted pick of `count` distinct items. items = { {value=..., weight=...}, ... }. Deterministic per seed.
function M.weighted_sample(items, count, seed_a, seed_b)
	SetRandomSeed(seed_a, seed_b)
	local pool = {}
	for _, it in ipairs(items) do
		if (it.weight or 0) > 0 then table.insert(pool, it) end
	end
	local out = {}
	while #out < count and #pool > 0 do
		local total = 0
		for _, it in ipairs(pool) do total = total + it.weight end
		local r = Randomf(0, total)
		local acc, chosen = 0, #pool
		for i, it in ipairs(pool) do
			acc = acc + it.weight
			if r <= acc then chosen = i; break end
		end
		table.insert(out, pool[chosen].value)
		table.remove(pool, chosen)
	end
	return out
end

-- Simple string hash for building seeds from ids (stable across clients).
function M.hash(str)
	local h = 5381
	for i = 1, #str do h = (h * 33 + string.byte(str, i)) % 2147483647 end
	return h
end

return M
