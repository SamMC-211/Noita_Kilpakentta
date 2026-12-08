-- Saw spawners (0.3.13; user design 2026-12-05, "Bouncing Saw Prism": "spawn a Giga disc saw projectile that has an
-- infinite lifetime for the duration of rounds in this arena and bounces infinitely around the map at its normal
-- speed ... every 30 seconds spawn in another"). An arena lists them in `saws` (arena.lua, tools op "saw").
--
-- The disc is the game's own Giga disc (data/entities/projectiles/deck/disc_bullet_big.xml, loaded by path), changed
-- on the spot into an endless bouncer:
--   * no lifetime, 100 000 000 bounces, no energy lost per bounce, no friction, a fake bounce when a real one fails;
--   * flies through creatures (it doesn't stop at the first one); its saw blade - the disc's own area damage, on from
--     the start - cuts whoever it passes, every time;
--   * its boomerang script is removed (the game's Giga disc slows down and flies back), and its speed is held at
--     the Giga disc's own 250 px/s;
--   * it never eats terrain (the game's disc nibbles walls: bouncing for minutes it would gnaw through the arena);
--   * the shield doesn't reflect it (player/shield.lua); clean-ups spare it (arena_loader KEEP_TAGS).
--
-- Multiplayer (the pattern of D85, plus position sync): every game runs its OWN discs (the net adapter's "keep local"
-- tag: Entangled Worlds ships nothing), and each player takes damage only from the discs in his own game (local
-- health). The HOST decides: it launches each disc ("saw_spawn" { n, k, x, y, vx, vy }) and, every SYNC frames, sends
-- where its discs are ("saw_state", unreliable). Every other game puts a disc back on the host's track when it has
-- drifted more than DRIFT px or flies another way (a bounce that went differently), and creates any disc it missed
-- (a lost message, arriving late). Both games run the same disc from the same start, so between bounces they agree;
-- the other game's copy simply runs one network delay behind, and so do the host's reports of it.
-- An anchor keeps the whole arena streamed in during the fight, in every game, so the discs always have their walls.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local anchors = dofile_once("mods/noita_kilpakentta/files/scripts/arena/anchors.lua")

local S = {
	spawners = {},        -- { i, x, y, every, first, speed, max } (world positions)
	discs = {},           -- k -> { id, k, speed, last = { x, y, vx, vy } }
	fight = nil,          -- fight number
	local_tag = nil,      -- net adapter's tag for entities that must stay in this game (nil standalone)
	anchor = nil,         -- keeps the arena streamed in
	host = nil,           -- host only: { next = { [spawner i] = frame }, k = discs launched, sync = frame }
	launched = 0,         -- discs created in this game this fight (dev panel)
	corrections = 0,      -- times this game put a disc back on the host's track (dev panel / log)
}
S.DISC = "data/entities/projectiles/deck/disc_bullet_big.xml"
S.TAG = "nk_saw"
S.SPEED = 250                 -- px/s: the Giga disc's own (speed_min = speed_max = 250)
S.EVERY = 30                  -- s between discs
S.FIRST = 1                   -- s after FIGHT! for the first disc
S.MAX = 12                    -- discs at once
S.SYNC = 10                   -- frames between the host's position reports
S.DRIFT = 12                  -- px: a disc further than this from the host's report is put back on its track
S.TURN = 0.9                  -- cos of the largest direction difference tolerated (~25 deg)
S.GONE = 60                   -- frames a host disc must be missing before the host launches it again
S.TRAJECTORY = "data/scripts/projectiles/disc_bullet_big_trajectory.lua"   -- the boomerang
S.DAMAGE_ON = "data/scripts/projectiles/disc_bullet_big_damage.lua"        -- switches the blade on after 8 frames

local function set(comp, field, ...)
	if not comp or comp == 0 then return end
	local ok = pcall(ComponentSetValue2, comp, field, ...)
	if not ok then log.debug("saws: could not set %s", field) end
end

local function alive(d)
	return d and d.id and EntityGetIsAlive(d.id)
end

-- every game, when a fight starts: arena = registry entry, ox/oy = the stamped area's world position, n = fight
-- number, local_tag = the net adapter's "keep local" tag
function S.prepare(arena, ox, oy, n, local_tag)
	S.stop()
	if not arena.saws or #arena.saws == 0 then return end
	S.fight, S.local_tag = n, local_tag
	for i, q in ipairs(arena.saws) do
		table.insert(S.spawners, { i = i, x = ox + q.x, y = oy + q.y, every = q.every or S.EVERY, first = q.first or S.FIRST,
			speed = q.speed or S.SPEED, max = q.max or S.MAX })
	end
	-- the whole playable area stays streamed in for the fight (the anchor's hitbox is the area)
	local p = arena.play or { x = 0, y = 0, w = arena.width, h = arena.height }
	S.anchor = anchors.place(ox + p.x + p.w / 2, oy + p.y + p.h / 2, n, p.w / 2, p.h / 2)
	log.info("saws: %d spawner(s) in fight %s", #S.spawners, tostring(n))
end

-- the game's Giga disc, made endless (see the header); returns the entity or nil
local function make_disc(x, y, vx, vy)
	local e = EntityLoad(S.DISC, x, y)
	if not e or e == 0 then return nil end
	-- tags first, in the same frame: EW looks at new entities after this script has run
	EntityAddTag(e, S.TAG)
	if S.local_tag then EntityAddTag(e, S.local_tag) end
	local pc = EntityGetFirstComponentIncludingDisabled(e, "ProjectileComponent")
	set(pc, "lifetime", -1)
	set(pc, "bounces_left", 100000000)
	set(pc, "bounce_energy", 1)
	set(pc, "bounce_always", true)
	set(pc, "bounce_at_any_angle", true)
	set(pc, "friction", 0)
	set(pc, "penetrate_entities", true)
	set(pc, "die_on_low_velocity", false)
	for _, c in ipairs(EntityGetComponentIncludingDisabled(e, "CellEaterComponent") or {}) do EntityRemoveComponent(e, c) end
	for _, c in ipairs(EntityGetComponentIncludingDisabled(e, "LifetimeComponent") or {}) do EntityRemoveComponent(e, c) end
	for _, c in ipairs(EntityGetComponentIncludingDisabled(e, "LuaComponent") or {}) do
		local src = ComponentGetValue2(c, "script_source_file")
		if src == S.TRAJECTORY or src == S.DAMAGE_ON then EntityRemoveComponent(e, c) end
	end
	EntitySetComponentsWithTagEnabled(e, "area_damage", true)   -- the blade cuts from the start
	set(EntityGetFirstComponentIncludingDisabled(e, "VelocityComponent"), "mVelocity", vx, vy)
	return e
end

local function create(k, x, y, vx, vy, speed)
	local d = S.discs[k]
	if alive(d) then EntityKill(d.id) end
	local e = make_disc(x, y, vx, vy)
	if not e then return nil end
	d = { id = e, k = k, speed = speed or S.SPEED, last = { x = x, y = y, vx = vx, vy = vy }, gone = nil }
	S.discs[k] = d
	S.launched = S.launched + 1
	return d
end

-- every game (the host too: EW delivers to the sender): a new disc
function S.on_spawn(p)
	if type(p) ~= "table" or p.n ~= S.fight or not p.k then return end
	-- already here: a position report (unreliable, so it can overtake this message) created it - that one is newer
	if alive(S.discs[p.k]) then return end
	if create(p.k, p.x, p.y, p.vx, p.vy, p.speed) then
		log.info("saws: disc %d launched at %d,%d", p.k, p.x, p.y)
	end
end

-- every game but the host's: back on the host's track (or created, if this game missed its launch)
function S.on_state(p, is_host)
	if is_host or type(p) ~= "table" or p.n ~= S.fight or type(p.d) ~= "table" then return end
	for _, q in ipairs(p.d) do
		local k, x, y, vx, vy = q[1], q[2], q[3], q[4], q[5]
		local d = S.discs[k]
		if not alive(d) then
			if create(k, x, y, vx, vy, q[6]) then log.info("saws: disc %d joined from the host's report", k) end
		else
			local ex, ey = EntityGetTransform(d.id)
			local vc = EntityGetFirstComponentIncludingDisabled(d.id, "VelocityComponent")
			local cvx, cvy = 0, 0
			if vc then cvx, cvy = ComponentGetValue2(vc, "mVelocity") end
			local off = math.sqrt((ex - x) ^ 2 + (ey - y) ^ 2)
			local n1 = math.sqrt(cvx * cvx + cvy * cvy) * math.sqrt(vx * vx + vy * vy)
			local same_way = n1 > 0 and (cvx * vx + cvy * vy) / n1 >= S.TURN
			if off > S.DRIFT or not same_way then
				local _, _, rot, sx, sy = EntityGetTransform(d.id)
				EntitySetTransform(d.id, x, y, rot, sx, sy)
				set(vc, "mVelocity", vx, vy)
				S.corrections = S.corrections + 1
			end
		end
	end
end

-- every game, every frame of a fight: hold each disc at its speed; the host also brings back a disc that vanished
function S.update(now, is_host)
	if not S.fight then return end
	for k, d in pairs(S.discs) do
		if alive(d) then
			d.gone = nil
			local vc = EntityGetFirstComponentIncludingDisabled(d.id, "VelocityComponent")
			if vc then
				local vx, vy = ComponentGetValue2(vc, "mVelocity")
				local sp = math.sqrt(vx * vx + vy * vy)
				if sp > 1 then
					if math.abs(sp - d.speed) > 0.5 then
						vx, vy = vx / sp * d.speed, vy / sp * d.speed
						ComponentSetValue2(vc, "mVelocity", vx, vy)
					end
				elseif is_host then                    -- stopped dead (wedged somewhere): off again, another way
					SetRandomSeed(now + k * 131, k * 17)
					local a = Randomf(0, math.pi * 2)
					vx, vy = math.cos(a) * d.speed, math.sin(a) * d.speed
					ComponentSetValue2(vc, "mVelocity", vx, vy)
				end
				local x, y = EntityGetTransform(d.id)
				d.last = { x = x, y = y, vx = vx, vy = vy }
			end
		elseif is_host and d.last then
			d.gone = d.gone or now
			if now - d.gone >= S.GONE then
				log.warn("saws: disc %d vanished - launched again where it was", k)
				create(k, d.last.x, d.last.y, d.last.vx, d.last.vy, d.speed)
			end
		end
	end
end

-- host: from FIGHT! on
function S.start_host(n, now)
	if #S.spawners == 0 or n ~= S.fight then return end
	S.host = { next = {}, k = 0, sync = now }
	for _, sp in ipairs(S.spawners) do S.host.next[sp.i] = now + math.floor(sp.first * 60) end
end

function S.stop_host()
	S.host = nil
end

-- a launch direction: anything but (nearly) straight along a wall or a diagonal, where a disc could settle into
-- bouncing back and forth on one line
local function direction(now, k)
	SetRandomSeed(now * 7 + k * 101, 4507 + k)
	local deg = Randomf(0, 360)
	local m = deg % 45
	if m < 8 or m > 37 then deg = deg + 15 end
	local a = math.rad(deg)
	return math.cos(a), math.sin(a)
end

-- host, every frame of a live fight
function S.host_update(app, now)
	local h = S.host
	if not h then return end
	local count = 0
	for _, d in pairs(S.discs) do
		if alive(d) then count = count + 1 end
	end
	for _, sp in ipairs(S.spawners) do
		if now >= (h.next[sp.i] or math.huge) then
			h.next[sp.i] = now + math.floor(sp.every * 60)
			if count < sp.max then
				h.k = h.k + 1
				count = count + 1
				local dx, dy = direction(now, h.k)
				app.net.send(protocol.SAW_SPAWN, { n = S.fight, k = h.k, x = sp.x, y = sp.y, vx = dx * sp.speed,
					vy = dy * sp.speed, speed = sp.speed })
			end
		end
	end
	if now - h.sync >= S.SYNC then
		h.sync = now
		local list = {}
		for k, d in pairs(S.discs) do
			if alive(d) and d.last then
				local l = d.last
				table.insert(list, { k, math.floor(l.x * 10 + 0.5) / 10, math.floor(l.y * 10 + 0.5) / 10,
					math.floor(l.vx * 10 + 0.5) / 10, math.floor(l.vy * 10 + 0.5) / 10, d.speed })
			end
		end
		if #list > 0 then app.net.send_fast(protocol.SAW_STATE, { n = S.fight, d = list }) end
	end
end

-- every game: the fight ended or was dropped - every disc goes, and the anchor
function S.stop()
	for _, d in pairs(S.discs) do
		if alive(d) then EntityKill(d.id) end
	end
	for _, e in ipairs(EntityGetWithTag(S.TAG) or {}) do EntityKill(e) end   -- strays of earlier fights
	anchors.drop(S.anchor)
	if S.corrections > 0 then log.info("saws: %d corrections from the host this fight", S.corrections) end
	S.spawners, S.discs, S.fight, S.anchor, S.host, S.launched, S.corrections = {}, {}, nil, nil, nil, 0, 0
end

function S.status()
	if #S.spawners == 0 then return nil end
	local n = 0
	for _, d in pairs(S.discs) do
		if alive(d) then n = n + 1 end
	end
	return string.format("saws: %d disc(s) bouncing, %d launched here, %d corrections%s", n, S.launched, S.corrections,
		S.host and " (host)" or "")
end

return S
