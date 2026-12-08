-- Hazard orbs: glass shells (material nk_orb_glass) full of acid or lava, painted into some arenas by the arena tools
-- (op "orb"; positions in arena.orbs, relative to the stamped area like spawns). The glass is brittle: any shot that
-- touches terrain chips it. This module makes an orb SHATTER as soon as anything breaks through its shell anywhere:
-- the whole shell turns into falling broken glass and the liquid pours out at once.
--
-- Detection: short raycasts across the glass ring all around the orb. RaytraceSurfaces passes liquids and stops on
-- glass, so a probe that finds nothing is a hole. The probes stay inside the ring (from just inside the liquid to just
-- inside the outer edge), so terrain around an orb sunk into a wall can't hide a hole.
-- An orb arms itself only once it has been seen whole (arenas stream in piece by piece), so a half-stamped orb never
-- counts as broken.
--
-- Every client watches the orbs of the arena it stamped itself (no messages): every client simulates the same shot
-- (Entangled Worlds replays it) and so the same hole, and Entangled Worlds' terrain sync brings the result to anyone
-- who missed it.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")

local M = {
	list = {},            -- { i, x, y, r, t, liquid, n, state = "wait" | "armed" | "broken" } (x, y = world centre)
	cursor = 1,           -- round robin over the list
	PER_FRAME = 2,        -- orbs probed per frame (8 orbs -> each one every 4 frames)
	PROBE_SPACING = 1.5,  -- px between probes along the ring (a spark bolt's hole is ~3 px wide at the inner edge)
	label = "",
}

local function material_ids()
	if M.glass_id == nil then
		M.glass_id = CellFactory_GetType("nk_orb_glass")
		M.broken_id = CellFactory_GetType("glass_broken")
	end
	return M.glass_id, M.broken_id
end

-- arena = registry entry (arena.lua), ox/oy = world position of its stamped area
function M.start(arena, ox, oy)
	M.list, M.cursor = {}, 1
	for i, o in ipairs(arena.orbs or {}) do
		local t = o.t or 2
		table.insert(M.list, {
			i = i, x = ox + o.x + 0.5, y = oy + o.y + 0.5, r = o.r, t = t, liquid = o.liquid or "?",
			n = math.max(16, math.ceil(2 * math.pi * (o.r + 0.5) / M.PROBE_SPACING)), state = "wait",
		})
	end
	M.label = arena.id or ""
	if #M.list > 0 then log.info("orbs: watching %d in %s", #M.list, M.label) end
end

function M.stop()
	M.list, M.cursor = {}, 1
end

-- for the dev panel: "8 orbs: 6 whole, 2 broken, 0 loading"
function M.status()
	if #M.list == 0 then return nil end
	local armed, broken, wait = 0, 0, 0
	for _, o in ipairs(M.list) do
		if o.state == "armed" then armed = armed + 1 elseif o.state == "broken" then broken = broken + 1 else wait = wait + 1 end
	end
	return string.format("%d orbs: %d whole, %d broken, %d loading", #M.list, armed, broken, wait)
end

local function loaded(o)
	local R = o.r + o.t + 2
	return DoesWorldExistAt(math.floor(o.x - R), math.floor(o.y - R), math.ceil(o.x + R), math.ceil(o.y + R))
end

-- probes that found no glass (0 = the shell is whole)
local function open_probes(o)
	local a0, a1 = o.r - 0.5, o.r + o.t - 0.5
	local open = 0
	for k = 0, o.n - 1 do
		local ang = (k + 0.5) * 2 * math.pi / o.n
		local c, s = math.cos(ang), math.sin(ang)
		if not RaytraceSurfaces(o.x + c * a0, o.y + s * a0, o.x + c * a1, o.y + s * a1) then open = open + 1 end
	end
	return open
end

local function shatter(o, open)
	o.state = "broken"
	local glass, broken = material_ids()
	local R = o.r + o.t + 1
	local cx, cy = math.floor(o.x), math.floor(o.y)
	ConvertMaterialOnAreaInstantly(cx - R, cy - R, 2 * R + 1, 2 * R + 1, glass, broken, false, false)
	-- a burst of shards (visual only) and the sound of a breaking flask
	for k = 1, 12 do
		local ang = k * math.pi / 6
		local c, s = math.cos(ang), math.sin(ang)
		GameCreateParticle("glass_broken", o.x + c * R, o.y + s * R, 3, c * 70, s * 70 - 30, true, false)
	end
	GamePlaySound("data/audio/Desktop/materials.bank", "collision/glass_potion/destroy", o.x, o.y)
	log.info("orbs: #%d (%s) shattered at %d,%d (%d of %d probes open)", o.i, o.liquid, cx, cy, open, o.n)
end

-- every frame, every client
function M.update()
	local count = #M.list
	if count == 0 then return end
	for _ = 1, math.min(M.PER_FRAME, count) do
		if M.cursor > count then M.cursor = 1 end
		local o = M.list[M.cursor]
		M.cursor = M.cursor + 1
		if o.state ~= "broken" and loaded(o) then
			local open = open_probes(o)
			if o.state == "wait" then
				if open == 0 then o.state = "armed" end
			elseif open > 0 then
				shatter(o, open)
			end
		end
	end
end

return M
