-- Heal fountains (0.3.8; user design 2026-12-03: "a raining fountain of heal bolts for the players to fight over").
-- An arena lists them in `fountains` (arena.lua, tools op "fountain"): a nozzle point under which the game's own healing
-- bolt (data/entities/projectiles/deck/heal_bullet.xml, loaded by path) rains down from FIGHT! until sudden death.
--   * Every client rains its own bolts and each game heals only its own player - the same rule as damage under
--     Entangled Worlds (local health). The bolts are never sent anywhere; they carry the net adapter's "keep local"
--     tag so Entangled Worlds leaves them alone.
--   * A bolt heals the first creature it touches, so whoever is higher up in the stream catches more. Bolts dig nothing.
--   * Strength: Mod Settings > Match & fights > Healing fountain = HP per second for a player standing in the middle
--     of the stream (the host's value travels with the fight; 0 = off). The heal per bolt follows from it (CATCH).
--   * User choice "steady, stops at sudden death": the last SPUTTER frames it sputters, then it runs dry - the
--     closing zone squeezes everyone onto it, and a healing stalemate must not decide the fight.
--   * 0.3.13 (CR-045, "my friend couldn't see the healing bolts"): the rain waited until DoesWorldExistAt() said the
--     nozzle's area was ready - and that is false while ANY pixel scene there is still loading. The Healing Nexus's
--     nozzle sits right on the seam of two of the arena's stamped pieces, each 462 px wide, so a game had to have
--     streamed in a wide stretch around the font - and with the clean-up stamps going in, that can lag in one game
--     and not another. Now each game rains whenever its own camera is close enough to see the stream (that area is
--     always streamed in), and an anchor keeps the nozzle's area streamed in from the fight's start anyway.
-- Players are never touched here: the bolts do the healing, as in the game.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local anchors = dofile_once("mods/noita_kilpakentta/files/scripts/arena/anchors.lua")

local F = {
	list = {},            -- { i, x, y, rate, spread, speed, acc, n } (x, y = world position of the nozzle)
	flowing = false,
	until_frame = nil,    -- sudden death (fight) or nil (dev preview: endless)
	in_fight = false,
	heal = 8,             -- HP/s in the middle of the stream
	per_bolt = 0,         -- internal HP healed by one bolt (1.0 = 25 displayed)
	local_tag = nil,      -- net adapter's tag for entities that must stay on this client (nil standalone)
	label = "",
}
F.BOLT = "data/entities/projectiles/deck/heal_bullet.xml"
F.TAG = "nk_fountain_bolt"   -- the shield doesn't reflect these
F.RATE = 6                   -- bolts per second (an arena's fountain may set its own)
F.SPREAD = 40                -- px/s: largest sideways speed at the nozzle (triangular - most bolts near the middle)
F.SPEED = 60                 -- px/s straight down at the nozzle
F.JITTER = 3                 -- px: the nozzle's width
F.LIFETIME = 150             -- frames (the game's 60 ends a bolt before a 120+ px fall)
F.CATCH = 0.3                -- share of the bolts a player standing in the middle of the stream catches (6 px hitbox,
                             -- ~2 s of falling: the spread grows to ~±23 px by the floor)
F.SPUTTER = 180              -- frames of sputtering before it runs dry
F.NEAR_X, F.NEAR_UP, F.NEAR_DOWN = 320, 200, 420   -- camera this close to the nozzle = this game can see the stream
F.WAIT_NOTE = 600            -- frames flowing without a single bolt before the log says why

local function set(comp, field, ...)
	if not comp or comp == 0 then return end
	local ok = pcall(ComponentSetValue2, comp, field, ...)
	if not ok then log.debug("fountains: could not set %s", field) end
end

local function set_obj(comp, object, field, value)
	if not comp or comp == 0 then return end
	local ok = pcall(ComponentObjectSetValue2, comp, object, field, value)
	if not ok then log.debug("fountains: could not set %s.%s", object, field) end
end

-- arena = registry entry, ox/oy = the stamped area's world position, t = fight tuning (host's), local_tag = see above,
-- n = fight number (nil in the dev preview). Nothing flows until open().
function F.prepare(arena, ox, oy, t, local_tag, n)
	F.stop()
	F.local_tag = local_tag
	F.heal = math.max(0, tonumber(t and t.fountain_heal) or 8)
	for i, s in ipairs(arena.fountains or {}) do
		local rate = math.max(0.5, s.rate or F.RATE)
		local x, y = ox + s.x + 0.5, oy + s.y + 0.5
		table.insert(F.list, {
			i = i, x = x, y = y, rate = rate, spread = s.spread or F.SPREAD,
			speed = s.speed or F.SPEED, acc = 0, n = 0, per_bolt = F.heal / (rate * F.CATCH) / 25,
			anchor = anchors.place(x, y + 40, n),   -- the nozzle and the top of the stream stay streamed in
			blocked = 0,                            -- frames it couldn't rain while flowing (log)
		})
	end
	F.per_bolt = (#F.list > 0) and F.list[1].per_bolt or 0
	F.label = arena.id or ""
	if #F.list > 0 then
		log.info("fountains: %d in %s, %.1f HP/s in the stream (%.2f HP per bolt)", #F.list, F.label, F.heal, F.per_bolt * 25)
	end
end

-- start flowing; until_frame = when it runs dry (sudden death), nil = endless (dev preview)
function F.open(until_frame, in_fight)
	if #F.list == 0 or F.heal <= 0 then return end
	F.flowing, F.until_frame, F.in_fight = true, until_frame, in_fight == true
	for _, f in ipairs(F.list) do f.acc = 0 end
end

function F.stop()
	for _, f in ipairs(F.list) do anchors.drop(f.anchor) end
	F.list, F.flowing, F.until_frame, F.in_fight = {}, false, nil, false
end

-- for the dev panel
function F.status()
	if #F.list == 0 then return nil end
	if F.heal <= 0 then return "heal fountain: off (Mod Settings: 0 HP/s)" end
	return string.format("heal fountain: %s - %.0f HP/s in the stream, %.1f HP per bolt", F.flowing and "flowing" or "dry",
		F.heal, F.per_bolt * 25)
end

local function spawn(f, now)
	f.n = f.n + 1
	SetRandomSeed(now * 13 + f.i, f.n)
	local vx = (Randomf() + Randomf() - 1) * f.spread
	local x = f.x + Randomf(-F.JITTER, F.JITTER)
	local e = EntityLoad(F.BOLT, x, f.y)
	if not e or e == 0 then return end
	EntityAddTag(e, F.TAG)
	if F.local_tag then EntityAddTag(e, F.local_tag) end
	local pc = EntityGetFirstComponentIncludingDisabled(e, "ProjectileComponent")
	set(pc, "lifetime", F.LIFETIME)
	set_obj(pc, "damage_by_type", "healing", -f.per_bolt)
	set_obj(pc, "config_explosion", "hole_enabled", false)     -- a steady rain would dig a crater into the floor
	set(EntityGetFirstComponentIncludingDisabled(e, "VelocityComponent"), "mVelocity", vx, f.speed)
end

-- every frame, every client
function F.update(now)
	if not F.flowing then return end
	local share = 1
	if F.until_frame then
		local left = F.until_frame - now
		if left <= 0 then
			F.flowing = false
			if F.in_fight then GamePrint("The healing fountain runs dry") end
			log.info("fountains: dry (sudden death)")
			return
		end
		if left < F.SPUTTER then
			share = left / F.SPUTTER
			if math.floor(now / 20) % 3 == 0 then share = 0 end   -- sputters: short dry gaps before the end
		end
	end
	local cx, cy = GameGetCameraPos()
	for _, f in ipairs(F.list) do
		-- never into an area that isn't streamed in (bolts there would wait frozen and all fall at once later): rain
		-- when this game's camera can see the stream (always streamed in), or when the area is ready anyway
		local dy = (cy or 0) - f.y
		local near = cx ~= nil and math.abs(cx - f.x) <= F.NEAR_X and dy >= -F.NEAR_UP and dy <= F.NEAR_DOWN
		if near or DoesWorldExistAt(math.floor(f.x) - 16, math.floor(f.y) - 16, math.floor(f.x) + 16, math.floor(f.y) + 48) then
			f.acc = f.acc + f.rate / 60 * share
			while f.acc >= 1 do
				f.acc = f.acc - 1
				spawn(f, now)
				if f.n == 1 then log.info("fountains: #%d raining (%s)", f.i, near and "camera near" or "area loaded") end
			end
		else
			f.acc = 0
			f.blocked = f.blocked + 1
			if f.blocked == F.WAIT_NOTE then
				log.info("fountains: #%d not raining yet - its area isn't streamed in here (camera %d px away)", f.i,
					math.floor(math.sqrt((cx - f.x) ^ 2 + (cy - f.y) ^ 2)))
			end
		end
	end
end

return F
