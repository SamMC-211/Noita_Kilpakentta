-- Stream anchors (0.3.12-0.3.13, D84): invisible entities that keep the world around a spot streamed in while nobody
-- is near it - a sparring enemy's spawn point, a turret's platform, a heal fountain's nozzle, a whole saw arena.
-- files/entities/nk_stream_anchor.xml: StreamingKeepAliveComponent + a HitboxComponent that gives the area (the pair
-- Noita Arena uses to stream in an arena); local to each game.
-- Every anchor carries the number of the fight it was placed for (VariableStorageComponent nk_fight). Each module
-- removes its own anchors; sweep() removes the strays of other fights (a game quit mid-fight saves its anchors).
local M = {}
M.FILE = "mods/noita_kilpakentta/files/entities/nk_stream_anchor.xml"
M.TAG = "nk_anchor"

-- an anchor at (x, y) for fight n; half_w/half_h (optional) = the area it keeps loaded, default the file's +-96 px
function M.place(x, y, n, half_w, half_h)
	local e = EntityLoad(M.FILE, x, y)
	if not e or e == 0 then return nil end
	EntityAddComponent2(e, "VariableStorageComponent", { _tags = "nk_fight", name = "nk_fight", value_int = n or -1 })
	if half_w then
		local hb = EntityGetFirstComponentIncludingDisabled(e, "HitboxComponent")
		if hb then
			ComponentSetValue2(hb, "aabb_min_x", -half_w)
			ComponentSetValue2(hb, "aabb_max_x", half_w)
			ComponentSetValue2(hb, "aabb_min_y", -(half_h or half_w))
			ComponentSetValue2(hb, "aabb_max_y", half_h or half_w)
		end
	end
	return e
end

function M.drop(e)
	if e and EntityGetIsAlive(e) then EntityKill(e) end
end

local function fight_of(e)
	local c = EntityGetFirstComponentIncludingDisabled(e, "VariableStorageComponent", "nk_fight")
	return c and ComponentGetValue2(c, "value_int") or nil
end

-- every anchor that doesn't belong to fight `keep_n` (nil = none) goes
function M.sweep(keep_n)
	local n = 0
	for _, e in ipairs(EntityGetWithTag(M.TAG) or {}) do
		if keep_n == nil or fight_of(e) ~= keep_n then
			EntityKill(e)
			n = n + 1
		end
	end
	return n
end

return M
