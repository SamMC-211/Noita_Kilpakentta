-- Sparring enemies for solo fights (HOST): one vanilla enemy on every spawn point no player uses.
-- The arena streams in piece by piece (Noita keeps only ~12 chunks of 512 px loaded), so every placement is checked
-- (user report 2026-12-03: enemies missing, or turning up outside the arena):
--   * an enemy spawns only where the world has loaded AND there is floor under the spot and room above it (i.e. the
--     arena's pixels are really there). A spot that stays unusable is swapped for another usable spawn point - an
--     enemy is never dropped into unloaded space;
--   * StreamingKeepAliveComponent keeps every enemy - and the ground around it - loaded for the whole fight, so the
--     game can't store it away (it would come back later with a new entity id, wherever it was stored);
--   * each enemy carries its fight number (VariableStorageComponent tagged nk_fight); any sparring enemy of another
--     fight - or from an old save - that shows up is removed;
--   * an enemy that leaves the arena (fell out, pushed through a wall) is put back on its spawn point;
--   * deaths are recorded by the enemy itself (sparring_death.lua -> Globals nk_sparring_dead), so an enemy that
--     merely vanished is respawned instead of counting as a kill.
--   * 0.3.12 (CR-044: "spawning 1 at a time, another one when I kill one"): Noita streams in only the world around
--     the camera, so the spawn points far from the player never became usable and their enemies waited - until a kill
--     freed a spot that had loaded. Now every enemy's spawn point is kept streamed in from the start of the countdown
--     by an invisible anchor (files/entities/nk_stream_anchor.xml), removed once its enemy stands there.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local loader = dofile_once("mods/noita_kilpakentta/files/scripts/arena/arena_loader.lua")
local anchors = dofile_once("mods/noita_kilpakentta/files/scripts/arena/anchors.lua")

local S = {
	fight = nil,          -- fight number these enemies belong to
	list = {},            -- { kind, spot = {x, y}, id = entity|nil, since = frame queued, dead = bool }
	spots = {},           -- every usable-candidate spawn spot {x, y}, farthest from the player first
	rect = nil,           -- arena play rect + margin: x1, y1, x2, y2
}

S.DEATH_SCRIPT = "mods/noita_kilpakentta/files/scripts/match/sparring_death.lua"
S.anchors = {}           -- { spot = {x, y}, id } keeping the spawn points of this fight's enemies streamed in
S.SWAP_AFTER = 180       -- frames a spot may stay unusable before another spawn point is used
S.GIVE_UP_AFTER = 1800   -- frames: nowhere usable at all -> drop this enemy (logged)
S.MARGIN = 24            -- px outside the play rect before an enemy counts as "out"

local function dead_list() return GlobalsGetValue("nk_sparring_dead", "") end

local function recorded_dead(id)
	return string.find(dead_list(), "," .. tostring(id) .. ",", 1, true) ~= nil
end

-- the world exists around the spot, there is floor under it and room for a body above it
function S.spot_ok(x, y)
	if not DoesWorldExistAt(x - 32, y - 48, x + 32, y + 40) then return false end
	if not RaytraceSurfacesAndLiquiform(x, y, x, y + 40) then return false end      -- floor within 40 px
	return not RaytraceSurfaces(x, y - 2, x, y - 16)                               -- body space is free
end

local function in_rect(x, y)
	local r = S.rect
	return r and x >= r[1] and x <= r[3] and y >= r[2] and y <= r[4]
end

local function fight_of(e)
	local c = EntityGetFirstComponentIncludingDisabled(e, "VariableStorageComponent", "nk_fight")
	return c and ComponentGetValue2(c, "value_int") or nil
end

-- anchors at a spot (nil = all of them) go
function S.drop_anchors(spot)
	local keep = {}
	for _, a in ipairs(S.anchors) do
		if spot == nil or (a.spot.x == spot.x and a.spot.y == spot.y) then
			anchors.drop(a.id)
		else
			table.insert(keep, a)
		end
	end
	S.anchors = keep
end

-- 0.3.12: host, when the fight starts (countdown): keep these spawn points streamed in until their enemies stand there
function S.preload(n, spots)
	S.drop_anchors()
	for _, spot in ipairs(spots) do
		local e = anchors.place(spot.x, spot.y, n)
		if e then table.insert(S.anchors, { spot = { x = spot.x, y = spot.y }, id = e }) end
	end
	if #S.anchors > 0 then log.info("sparring: %d spawn points kept streamed in for fight %s", #S.anchors, tostring(n)) end
end

local function spawn_one(s, spot)
	local e = EntityLoad("data/entities/animals/" .. s.kind .. ".xml", spot.x, spot.y - 4)
	if not e or e == 0 then return false end
	EntityAddTag(e, "nk_sparring")
	EntityAddComponent2(e, "VariableStorageComponent", { _tags = "nk_fight", name = "nk_fight", value_int = S.fight })
	EntityAddComponent2(e, "StreamingKeepAliveComponent", {})
	EntityAddComponent2(e, "LuaComponent", { script_death = S.DEATH_SCRIPT, execute_every_n_frame = -1 })
	-- 0.3.14 (CR-046): a polymorph liquid (Flooding Grounds) would swap it for a creature without our tags - the fight
	-- would lose count of it. Sparring enemies stay themselves.
	local pp = GetGameEffectLoadTo(e, "PROTECTION_POLYMORPH", true)
	if pp and pp ~= 0 then ComponentSetValue2(pp, "frames", -1) end
	s.id, s.spot = e, spot
	S.drop_anchors(spot)                -- the enemy keeps its surroundings loaded itself from here
	return true
end

local function kill_enemies()
	for _, s in ipairs(S.list) do
		if s.id and EntityGetIsAlive(s.id) then EntityKill(s.id) end
	end
	S.fight, S.list = nil, {}
end

-- spots in use by living / queued enemies (so two enemies don't share one)
local function taken(except)
	local t = {}
	for _, s in ipairs(S.list) do
		if s ~= except and not s.dead and s.spot then t[s.spot] = true end
	end
	return t
end

-- spots: every free spawn point as {x, y} (farthest from the player first); kinds: enemy file names, one per enemy
function S.start(n, arena, ox, oy, spots, kinds)
	kill_enemies()                      -- not the anchors: S.preload placed them for this fight
	S.fight, S.list, S.spots = n, {}, spots
	local x1, y1, x2, y2 = loader.play_rect(arena, ox, oy)
	S.rect = { x1 - S.MARGIN, y1 - S.MARGIN, x2 + S.MARGIN, y2 + S.MARGIN }
	GlobalsSetValue("nk_sparring_dead", ",")
	local now = GameGetFrameNum()
	for k, kind in ipairs(kinds) do
		table.insert(S.list, { kind = kind, spot = spots[k], since = now, dead = false })
	end
	S.update(now)
end

-- host, every frame of a live fight
function S.update(now)
	if not S.fight then return end
	for _, s in ipairs(S.list) do
		if not s.dead then
			if s.id and EntityGetIsAlive(s.id) then
				-- out of the arena (fell out, pushed through a wall): back to its spawn point
				local x, y = EntityGetTransform(s.id)
				if not in_rect(x, y) and S.spot_ok(s.spot.x, s.spot.y) then
					EntitySetTransform(s.id, s.spot.x, s.spot.y - 4)
					local cd = EntityGetFirstComponentIncludingDisabled(s.id, "CharacterDataComponent")
					if cd then ComponentSetValue2(cd, "mVelocity", 0, 0) end
					log.info("sparring: %s left the arena at %d,%d - put back on its spawn point", s.kind, x, y)
				end
			elseif s.id then
				if recorded_dead(s.id) then
					s.dead = true
				else
					log.info("sparring: %s vanished without dying - spawning it again", s.kind)
					s.id, s.since = nil, now
				end
			else
				-- queued: its own spot, another free usable spawn point after a while, never the void
				local spot = nil
				if S.spot_ok(s.spot.x, s.spot.y) and not taken(s)[s.spot] then
					spot = s.spot
				elseif now - s.since > S.SWAP_AFTER then
					local busy = taken(s)
					for _, c in ipairs(S.spots) do
						if not busy[c] and S.spot_ok(c.x, c.y) then spot = c break end
					end
				end
				if spot then
					if spawn_one(s, spot) then log.info("sparring: %s spawned at %d,%d", s.kind, spot.x, spot.y) end
				elseif now - s.since > S.GIVE_UP_AFTER then
					s.dead = true
					log.warn("sparring: no usable spawn point for a %s after %d s - left out of this fight", s.kind,
						S.GIVE_UP_AFTER / 60)
				end
			end
		end
	end
end

-- enemies still to beat: alive, queued, or respawning
function S.remaining()
	local n = 0
	for _, s in ipairs(S.list) do
		if not s.dead then n = n + 1 end
	end
	return n
end

function S.total() return #S.list end

-- 0.3.24: this sparring enemy really died (its own death script said so) - Divine Intervention's kill check
function S.died(id)
	return id ~= nil and recorded_dead(id)
end

function S.alive()
	local n = 0
	for _, s in ipairs(S.list) do
		if not s.dead and s.id and EntityGetIsAlive(s.id) then n = n + 1 end
	end
	return n
end

-- this fight's enemies and anchors
function S.kill_all()
	kill_enemies()
	S.drop_anchors()
end

-- every loaded sparring enemy that doesn't belong to fight `keep_n` (nil = none) - old fights, old saves - and every
-- anchor that doesn't belong to fight `anchor_n` (anchors stand from the countdown on, enemies only from FIGHT!)
function S.sweep(keep_n, anchor_n)
	for _, e in ipairs(EntityGetWithTag("nk_sparring") or {}) do
		if keep_n == nil or fight_of(e) ~= keep_n then
			EntityKill(e)
			log.debug("sparring: removed a stray sparring enemy (%s)", e)
		end
	end
	anchors.sweep(anchor_n)
end

return S
