-- Arena turrets (0.3.7; user design 2026-12-03, "an enemy in the middle shooting homing rockets for the players to
-- dodge while fighting"). An arena lists them in `turrets` (arena.lua, tools op "turret").
--
-- 0.3.12 (CR-044, "on the Warden's Bowl my friend could not be damaged by the missile enemy"): every game now runs
-- its OWN copy of the turret and the HOST says when it fires and at whom. Until 0.3.11 only the host spawned it and
-- Entangled Worlds' enemy sync carried it to the others. EW's copy on another player's game is a puppet that never
-- fires: each rocket reached that game only as a separate copy, made only when everything lined up - EW tracking the
-- turret, its copy surviving there, EW's interest radius, and the turret staying with the host (EW hands an enemy to
-- another player once the host's camera is 640 px from it, and rebuilds it from the game's own file - without our
-- setup). And a player only takes damage from a rocket in his own game (local health). Same model as the heal
-- fountains and the player shots under EW: every game simulates the hazard itself, each player's own game decides
-- his damage.
--   * every game (host included) places its copy when its platform has streamed in and the clean-up stamps are
--     done; an anchor keeps the platform streamed in meanwhile. The copy carries the net adapter's "keep local" tag:
--     EW neither ships it nor its rockets to anyone;
--   * the copy is pinned on its platform (no walking; put back if pushed), immune (the game's PROTECTION_ALL effect),
--     never explodes, drops nothing, and never attacks on its own (its AIAttackComponent is off);
--   * the HOST picks a target every FRAMES_BETWEEN frames per turret: the nearest fighter still in the fight within
--     RANGE that the muzzle can see (no terrain in between), and broadcasts "turret_fire" { n, i, tx, ty };
--   * every game then launches files/entities/nk_turret_rocket.xml (the game's own IT-Tankki rocket, homing, ~5 s
--     flight) from its copy's muzzle towards that point. The blasts dig terrain as in the game.
-- This is the pattern for any future NPC hazard: a local copy everywhere, the host decides, everyone replays.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local anchors = dofile_once("mods/noita_kilpakentta/files/scripts/arena/anchors.lua")

local T = {
	list = {},            -- this game's turrets: { i, file, x, y, id, anchor, gone_since }
	fight = nil,          -- fight number they belong to
	local_tag = nil,      -- net adapter's tag for entities that must stay in this game (nil standalone)
	firing = false,       -- host: picking targets (from FIGHT! to the end of the fight)
	next_fire = {},       -- host: turret index -> frame of its next shot
	shots = 0,            -- rockets launched in this game this fight (dev panel / log)
}
T.ROCKET = "mods/noita_kilpakentta/files/entities/nk_turret_rocket.xml"
T.FRAMES_BETWEEN = 120      -- one rocket every 2 s per turret
T.RETRY = 15                -- frames: nobody in sight -> look again this soon
T.RANGE = 720               -- px it sees and shoots across
T.MUZZLE_DY = -8            -- the rocket leaves the gun, above the tank's feet (vanilla: root offset -5, then -3)
T.AIM_DY = -4               -- aim at the middle of a player's body, not his feet
T.PIN_DRIFT = 6             -- px it may be pushed before it is put back
T.RESPAWN_AFTER = 300       -- frames: gone without being removed by us (shouldn't happen) -> placed again
T.TAG = "nk_turret"

-- one field write; a field the engine can't set costs that one setting only, never the whole setup
local function set(comp, field, ...)
	if not comp or comp == 0 then return end
	local ok = pcall(ComponentSetValue2, comp, field, ...)
	if not ok then log.debug("turrets: could not set %s", field) end
end

local function remove_all(e, ctype)
	for _, c in ipairs(EntityGetComponentIncludingDisabled(e, ctype) or {}) do EntityRemoveComponent(e, c) end
end

local function configure(e)
	set(GetGameEffectLoadTo(e, "PROTECTION_ALL", true), "frames", -1)        -- immune for the whole fight
	remove_all(e, "ExplodeOnDamageComponent")                                -- never blows up
	remove_all(e, "ItemChestComponent")                                      -- drops nothing when we remove it
	-- it never attacks by itself: the host's "turret_fire" messages are its only shots. Belt and braces: the attack is
	-- switched off AND would launch nothing (0 projectiles - how Entangled Worlds silences its puppet copies)
	for _, atk in ipairs(EntityGetComponentIncludingDisabled(e, "AIAttackComponent") or {}) do
		set(atk, "attack_ranged_entity_count_min", 0)
		set(atk, "attack_ranged_entity_count_max", 0)
		EntitySetComponentIsEnabled(e, atk, false)
	end
	local ai = EntityGetFirstComponentIncludingDisabled(e, "AnimalAIComponent")
	set(ai, "attack_ranged_entity_count_min", 0)
	set(ai, "attack_ranged_entity_count_max", 0)
	set(ai, "attack_ranged_enabled", false)
	set(ai, "attack_melee_enabled", false)
	set(ai, "can_walk", false)
	set(EntityGetFirstComponentIncludingDisabled(e, "PathFindingComponent"), "can_walk", false)
	local cp = EntityGetFirstComponentIncludingDisabled(e, "CharacterPlatformingComponent")
	set(cp, "run_velocity", 0)
	set(cp, "velocity_min_x", 0)
	set(cp, "velocity_max_x", 0)
	EntityAddComponent2(e, "StreamingKeepAliveComponent", {})    -- its surroundings stay loaded for the fight
end

local function drop_anchor(t)
	anchors.drop(t.anchor)
	t.anchor = nil
end

-- every game, when a fight starts: arena = registry entry, ox/oy = the stamped area's world position, n = fight
-- number, local_tag = the net adapter's "keep local" tag. The copies are placed by update().
function T.prepare(arena, ox, oy, n, local_tag)
	T.kill_all()
	T.fight, T.local_tag = n, local_tag
	for i, t in ipairs(arena.turrets or {}) do
		local x, y = ox + t.x, oy + t.y - 4
		local anchor = anchors.place(x, y, n)                  -- the platform streams in even if nobody is near
		table.insert(T.list, { i = i, file = t.file, x = x, y = y, anchor = anchor })
	end
	if #T.list > 0 then log.info("turrets: %d in fight %s", #T.list, tostring(n)) end
end

local function spot_ready(t)
	return DoesWorldExistAt(t.x - 24, t.y - 32, t.x + 24, t.y + 24)
		and RaytraceSurfacesAndLiquiform(t.x, t.y - 2, t.x, t.y + 24) == true      -- its platform is really there
end

local function spawn(t)
	local e = EntityLoad(t.file, t.x, t.y)
	if not e or e == 0 then return end
	-- tags first, in the same frame: EW looks at new entities after this script has run
	EntityAddTag(e, T.TAG)
	if T.local_tag then EntityAddTag(e, T.local_tag) end
	t.id, t.gone_since = e, nil                         -- recorded first: whatever happens below, it is spawned once
	local ok, err = pcall(configure, e)
	if ok then
		log.info("turrets: #%d placed at %d,%d", t.i, t.x, t.y)
	else
		log.warn("turrets: #%d placed, but its setup failed: %s", t.i, tostring(err))
	end
	drop_anchor(t)
end

-- every game, every frame of a fight; may_place = the clean-up stamps are done (scripts/match/fight_client.lua)
function T.update(now, may_place)
	if #T.list == 0 or now % 10 ~= 0 then return end
	for _, t in ipairs(T.list) do
		if t.id and EntityGetIsAlive(t.id) then
			local x, y = EntityGetTransform(t.id)
			if math.abs(x - t.x) > T.PIN_DRIFT or math.abs(y - t.y) > T.PIN_DRIFT * 2 then
				EntitySetTransform(t.id, t.x, t.y)
				local ch = EntityGetFirstComponentIncludingDisabled(t.id, "CharacterDataComponent")
				if ch then ComponentSetValue2(ch, "mVelocity", 0, 0) end
			end
		elseif t.id then
			t.gone_since = t.gone_since or now
			if now - t.gone_since > T.RESPAWN_AFTER and spot_ready(t) then
				log.warn("turrets: #%d vanished - placed again", t.i)
				spawn(t)
			end
		elseif may_place and spot_ready(t) then
			spawn(t)
		end
	end
end

-- host: from FIGHT! on, pick targets and broadcast the shots
function T.start_firing(n, now)
	if #T.list == 0 or n ~= T.fight then return end
	T.firing, T.next_fire = true, {}
	for _, t in ipairs(T.list) do T.next_fire[t.i] = now + 30 + (t.i - 1) * 20 end   -- a breath after FIGHT!
end

function T.stop_firing()
	T.firing, T.next_fire = false, {}
end

-- the nearest target the muzzle can see within RANGE: targets = { {x, y}, ... } (world positions of the fighters)
local function pick(mx, my, targets)
	local best, best_d = nil, T.RANGE * T.RANGE
	for _, p in ipairs(targets) do
		local tx, ty = p[1], p[2] + T.AIM_DY
		local d = (tx - mx) ^ 2 + (ty - my) ^ 2
		if d < best_d and not RaytraceSurfaces(mx, my, tx, ty) then best, best_d = { tx, ty }, d end
	end
	return best
end

-- host, every frame of a live fight: targets = positions of the fighters still in the fight (match/fight_controller)
function T.host_update(app, now, targets)
	if not T.firing then return end
	for _, t in ipairs(T.list) do
		if now >= (T.next_fire[t.i] or 0) then
			local aim = nil
			if t.id and EntityGetIsAlive(t.id) then
				local x, y = EntityGetTransform(t.id)
				aim = pick(x, y + T.MUZZLE_DY, targets)
			end
			if aim then
				T.next_fire[t.i] = now + T.FRAMES_BETWEEN
				app.net.send(protocol.TURRET_FIRE, { n = T.fight, i = t.i, tx = math.floor(aim[1]), ty = math.floor(aim[2]) })
			else
				T.next_fire[t.i] = now + T.RETRY
			end
		end
	end
end

-- every game (host included, EW delivers to the sender too): launch the rocket from this game's copy
function T.on_fire(p)
	if type(p) ~= "table" or p.n ~= T.fight then return end
	local t = T.list[p.i or 0]
	if not t or not t.id or not EntityGetIsAlive(t.id) then
		log.debug("turrets: shot of #%s missed - no turret here yet", tostring(p.i))
		return
	end
	local x, y = EntityGetTransform(t.id)
	local mx, my = x, y + T.MUZZLE_DY
	local r = EntityLoad(T.ROCKET, mx, my)
	if not r or r == 0 then return end
	if T.local_tag then EntityAddTag(r, T.local_tag) end
	GameShootProjectile(t.id, mx, my, p.tx or mx, p.ty or my, r, false)
	T.shots = T.shots + 1
end

-- every game: the fight ended or was dropped - its turrets go (also strays of earlier fights that are loaded)
function T.kill_all()
	for _, t in ipairs(T.list) do
		if t.id and EntityGetIsAlive(t.id) then EntityKill(t.id) end
		drop_anchor(t)
	end
	for _, e in ipairs(EntityGetWithTag(T.TAG) or {}) do EntityKill(e) end
	T.list, T.fight, T.firing, T.next_fire, T.shots = {}, nil, false, {}, 0
end

function T.count()
	return #T.list
end

function T.status()
	if #T.list == 0 then return nil end
	local up = 0
	for _, t in ipairs(T.list) do
		if t.id and EntityGetIsAlive(t.id) then up = up + 1 end
	end
	return string.format("turrets: %d/%d placed, %d rockets here%s", up, #T.list, T.shots, T.firing and " (firing)" or "")
end

return T
