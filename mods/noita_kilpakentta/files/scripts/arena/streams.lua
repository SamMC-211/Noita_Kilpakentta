-- Liquid inflows (0.3.14, CR-046 Flooding Grounds; user design 2026-12-05: "a stream of polymorphine to begin flowing
-- ... around 10 seconds into the match, eventually flooding the bottom portion of the arena"). An arena lists them in
-- `streams` (arena.lua, tools op "stream"): a mouth point, a velocity, a material, when it starts (s after FIGHT!), how
-- long it runs and how many pixels per frame - the tools work the rate out from the basin it has to fill.
--   * Every game pours its own, the same amount at the same spots from its own FIGHT!. Liquids are world pixels and
--     Entangled Worlds' world sync keeps them in step: in each 128-px chunk the game in charge of it has the say, so
--     the liquid is there whichever game is in charge. (The same as the hazard orbs: every game breaks its own.)
--   * An anchor keeps the whole play area streamed in from the fight's start (scripts/arena/anchors.lua): a pipe at
--     the far edge keeps flowing while nobody is near it.
--   * It pours only into a loaded area (real particles via GameCreateParticle become liquid pixels where they land, as
--     in the game's own oil-tank puzzle); a mouth that isn't streamed in pours nothing meanwhile (no lump later).
-- Players are never touched here: the liquid does what it does in the game (chaotic polymorphine: a random creature).
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local anchors = dofile_once("mods/noita_kilpakentta/files/scripts/arena/anchors.lua")

local S = {
	list = {},            -- { i, x, y, vx, vy, material, start, frames, rate, acc, poured, blocked, state }
	live_frame = nil,     -- this game's FIGHT! frame (nil = not flowing: before FIGHT!, or no streams)
	anchor = nil,
	announced = false,
	label = "",
}
S.JITTER = 2                  -- px: the mouth's width
S.SPEED_JITTER = 0.12         -- share of the speed each particle may differ by (a gush, not a laser)
S.WAIT_NOTE = 300             -- frames a mouth may wait for its area before the log says why

-- arena = registry entry, ox/oy = the stamped area's world position, n = fight number. Nothing flows until open().
function S.prepare(arena, ox, oy, n)
	S.stop()
	for i, s in ipairs(arena.streams or {}) do
		table.insert(S.list, {
			i = i, x = ox + s.x + 0.5, y = oy + s.y + 0.5, vx = s.vx or 0, vy = s.vy or 0, material = s.material,
			start = math.floor((s.start or 10) * 60), frames = math.floor((s.seconds or 60) * 60),
			rate = s.rate or 0, acc = 0, poured = 0, blocked = 0, state = "waiting",
		})
	end
	S.label = arena.id or ""
	if #S.list > 0 then
		local p = arena.play or { x = 0, y = 0, w = arena.width, h = arena.height }
		S.anchor = anchors.place(ox + p.x + p.w / 2, oy + p.y + p.h / 2, n, p.w / 2, p.h / 2)
		log.info("streams: %d in %s (%s, %.1f px/frame each)", #S.list, S.label, S.list[1].material, S.list[1].rate)
	end
end

-- FIGHT!: the clock of every stream starts now (in this game)
function S.open(live_frame)
	if #S.list == 0 then return end
	S.live_frame = live_frame
	S.announced = false
end

function S.stop()
	anchors.drop(S.anchor)
	S.anchor = nil
	S.list, S.live_frame, S.announced = {}, nil, false
end

-- for the dev panel
function S.status(now)
	if #S.list == 0 then return nil end
	local s = S.list[1]
	if not S.live_frame then return string.format("streams: %d, waiting for FIGHT!", #S.list) end
	local t = (now - S.live_frame) / 60
	local total = 0
	for _, q in ipairs(S.list) do total = total + q.poured end
	return string.format("streams: %d %s - %s, %d px poured here (t %.0f s, starts %.0f s, runs %.0f s)", #S.list,
		s.material, s.state, total, t, s.start / 60, s.frames / 60)
end

-- one particle per call, each a little off the mouth's centre and speed: a gush, not a single stacked dot
local function pour(s, n, now)
	SetRandomSeed(now * 7 + s.i, s.poured)
	for _ = 1, n do
		local sp = 1 + Randomf(-S.SPEED_JITTER, S.SPEED_JITTER)
		GameCreateParticle(s.material, s.x + Randomf(-S.JITTER, S.JITTER), s.y + Randomf(-S.JITTER * 2, S.JITTER * 2),
			1, s.vx * sp, s.vy * sp + Randomf(-8, 8), false, false, false)
	end
	s.poured = s.poured + n
end

-- every frame, every game, while a fight runs
function S.update(now)
	if not S.live_frame then return end
	local t = now - S.live_frame
	for _, s in ipairs(S.list) do
		if s.state == "waiting" and t >= s.start then
			s.state = "pouring"
			if not S.announced then
				S.announced = true
				GamePrint("The pipes burst - chaotic polymorphine floods the grounds!")
			end
			log.info("streams: #%d starts pouring %s", s.i, s.material)
		end
		if s.state == "pouring" then
			if t >= s.start + s.frames then
				s.state = "done"
				log.info("streams: #%d done - %d px poured in this game", s.i, s.poured)
			elseif DoesWorldExistAt(math.floor(s.x) - 8, math.floor(s.y) - 8, math.floor(s.x) + 8, math.floor(s.y) + 8) then
				s.acc = s.acc + s.rate
				local n = math.floor(s.acc)
				if n > 0 then
					s.acc = s.acc - n
					pour(s, n, now)
				end
			else
				s.blocked = s.blocked + 1
				if s.blocked == S.WAIT_NOTE then
					log.info("streams: #%d waits - its mouth's area isn't streamed in here", s.i)
				end
			end
		end
	end
end

return S
