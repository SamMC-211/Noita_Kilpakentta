-- "Duck you!" (0.3.25, custom perk NK_DUCKS - perks/custom_perk_defs.lua). User 2026-12-07: "Create another custom perk
-- called "Duck you!" where upon taking damage, cast a "Flock of Ducks" spell towards the nearest enemy. The ducks should
-- home in on enemies but otherwise should behave as normal. The perk should have a cooldown of 7 seconds (editable in the
-- custom perk settings area)". Answers: hits from enemies (another player or their creature, a creature, a sparring
-- enemy - not yourself, not fire/poison ticks or falls, not the arena's turrets and saws); the nearest living opponent at
-- any distance (nobody: no ducks, the cooldown stays ready); the spell's three ducks at the spell's damage (the host can
-- scale it); the game's Homing modifier; from a Monstrous Return creature too.
--
-- How it travels (Entangled Worlds decides every hit on a player in that player's own game):
--   * the damage hook (player/damage_hook.lua - on the player and on the creature they are) counts the hits from enemies
--     (Globals nk_hurt_n). This game's frame loop sees a new one; in a live fight with the cooldown over it picks the
--     nearest opponent in the arena and sends protocol "ducks" { n, t = target peer|false, x, y, tx, ty, m }.
--   * EVERY game (this one too: handlers run on the sender) casts its own flock from the spot in the message at its own
--     view of the target: the game's Flock of Ducks projectile (EXPLODING_DUCKS: three of
--     data/entities/projectiles/deck/duck.xml) with the Homing modifier and its spark trail loaded into each duck, as
--     the Homing spell does. Each game's ducks only matter to that game's own player, like Child of the Deep's
--     tentacles; they are shot by the sender (or this game's copy of them), so a kill is theirs.
-- Hits during the cooldown are not saved up.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local custom_perks = dofile_once("mods/noita_kilpakentta/files/scripts/perks/custom_perks.lua")

local K = {
	seen = nil,            -- nk_hurt_n already handled (nil: not read yet - hits from before this session don't count)
	ready = 0,             -- frame the next flock may fly
	fight = nil,           -- fight_client's fight as of the last frame
	casts = 0, flocks_here = 0, last = "",   -- dev panel
	duck_line = "",        -- 0.3.28: the damage of the last flock cast here, as it really was (dev panel, log)
}
K.ID = "NK_DUCKS"
K.DUCK = "data/entities/projectiles/deck/duck.xml"          -- the spell's duck (by path)
K.HOMING = "data/entities/misc/homing.xml"                  -- what the Homing spell adds to a projectile
K.TRAIL = "data/entities/particles/tinyspark_white.xml"     -- ... and its spark trail
K.COUNT = 3                    -- EXPLODING_DUCKS: three ducks
K.SPEED_MIN, K.SPEED_MAX = 250, 280   -- the duck's own speed range (px/s)
K.SPREAD = 0.05                -- rad, the duck's own direction_random_rad
K.FAN = 0.08                   -- rad between the three
K.OUT = 20                     -- px out from the body along the aim: the duck must not start within 12 px of its
                               -- shooter (the game's duck script turns a duck that near a homing target into one that
                               -- bursts at the next touch - and in this mod every player is a homing target)
K.BODY_DY = -6                 -- the body's middle, above the entity's feet
K.FOE_TAGS = { "nk_sparring", "nk_dev_enemy" }   -- besides the players: what solo tests fight

local function perk_tuning(fight)
	local p = fight and fight.t and fight.t.perks
	if type(p) == "table" then return p end
	return config.read_perk_tuning()
end

local function alive(e)
	return e ~= nil and e ~= 0 and EntityGetIsAlive(e)
end

-- inside this fight's arena (the spectators' gallery is outside it)
local function in_arena(f, x, y)
	local a = f.arena
	if not a or not f.ox then return true end
	return x >= f.ox - 16 and x <= f.ox + a.width + 16 and y >= f.oy - 16 and y <= f.oy + a.height + 16
end

-- the nearest living opponent in the arena: entity, peer (false for a sparring enemy)
local function nearest(app, body, f, dead)
	local x, y = EntityGetTransform(body)
	local best, best_d, best_peer = nil, math.huge, false
	local function consider(e, peer)
		if not alive(e) or e == body then return end
		local ex, ey = EntityGetTransform(e)
		if not in_arena(f, ex, ey) then return end
		local d = (ex - x) * (ex - x) + (ey - y) * (ey - y)
		if d < best_d then best, best_d, best_peer = e, d, peer end
	end
	local me = app.net.my_peer_id()
	for _, peer in ipairs(app.net.roster()) do
		if peer ~= me and not (dead and dead[peer]) then consider(app.net.peer_entity(peer), peer) end
	end
	-- the others' creatures (Monstrous Return, Flooding Grounds): Entangled Worlds' copies
	for _, e in ipairs(EntityGetWithTag("polymorphed_player") or {}) do
		if EntityHasTag(e, "ew_client") then
			local peer = app.net.peer_of_entity(e)
			if not (peer and dead and dead[peer]) then consider(e, peer or false) end
		end
	end
	for _, tag in ipairs(K.FOE_TAGS) do
		for _, e in ipairs(EntityGetWithTag(tag) or {}) do consider(e, false) end
	end
	return best, best_peer
end

-- ------------------------------------------------------------------------------------------- this game's player
-- every frame. ctx = { fight, eliminated, spectating, dead = { peer -> true } }
function K.update(app, now, ctx)
	K.fight = ctx.fight
	local n = tonumber(GlobalsGetValue("nk_hurt_n", "0")) or 0
	if K.seen == nil or n < K.seen then K.seen = n end
	if n == K.seen then return end
	K.seen = n
	if not custom_perks.has(K.ID) then return end
	local f = ctx.fight
	if not f or f.phase ~= "live" or f.watching or ctx.eliminated or ctx.spectating then return end
	if now < K.ready then
		log.debug("Duck you!: hurt - still recharging (%.1f s)", (K.ready - now) / 60)
		return
	end
	local body = putil.get_controlled()                    -- the player, or the creature they are
	if not alive(body) then return end
	local target, peer = nearest(app, body, f, ctx.dead)
	if not target then
		K.last = "hurt, but no enemy to send ducks at"
		log.info("Duck you!: %s", K.last)
		return
	end
	local t = perk_tuning(f)
	K.ready = now + (t.ducks_cooldown or 420)
	K.casts = K.casts + 1
	local x, y = EntityGetTransform(body)
	local tx, ty = EntityGetTransform(target)
	local name = peer and app.net.peer_name(peer) or EntityGetName(target)
	K.last = "ducks at " .. tostring(name ~= "" and name or "an enemy")
	log.info("Duck you!: %s (%d px away), next in %.0f s", K.last, math.sqrt((tx - x) ^ 2 + (ty - y) ^ 2),
		(t.ducks_cooldown or 420) / 60)
	app.net.send(protocol.DUCKS, { n = f.n, t = peer or false, x = x, y = y + K.BODY_DY, tx = tx, ty = ty + K.BODY_DY,
		m = t.ducks_damage or 1 })
end

-- ------------------------------------------------------------------------------------------- every game: the flock
-- 0.3.28 (user: "make sure that the duck damage actually is nerfed when the setting is changed, they were way stronger
-- than I thought"): a duck does three kinds of damage - its hit (1.6 = 40), its hit's fire (damage_by_type fire 1.2 =
-- 30) and its burst (config_explosion 2.4 = 60) - and the host's setting scales all three (it used to miss the fire).
-- Returns the hit, the by-type extra and the burst as they are now (internal units).
K.DAMAGE_TYPES = { "melee", "projectile", "explosion", "electricity", "fire", "drill", "slice", "ice", "radioactive",
	"poison", "curse", "holy", "physics_hit", "overeating" }
local function scale_damage(pc, mult)
	local hit = (ComponentGetValue2(pc, "damage") or 0) * mult
	ComponentSetValue2(pc, "damage", hit)
	local extra = 0
	for _, ty in ipairs(K.DAMAGE_TYPES) do
		local ok, v = pcall(ComponentObjectGetValue2, pc, "damage_by_type", ty)
		if ok and type(v) == "number" and v ~= 0 then
			ComponentObjectSetValue2(pc, "damage_by_type", ty, v * mult)
			extra = extra + v * mult
		end
	end
	local boom = (ComponentObjectGetValue2(pc, "config_explosion", "damage") or 0) * mult
	ComponentObjectSetValue2(pc, "config_explosion", "damage", boom)
	return hit, extra, boom
end

local function cast(app, shooter, x, y, tx, ty, mult)
	local base = math.atan2(ty - y, tx - x)
	SetRandomSeed(GameGetFrameNum() + x, y + tx)
	for i = 1, K.COUNT do
		local a = base + (i - (K.COUNT + 1) / 2) * K.FAN + (Random() * 2 - 1) * K.SPREAD
		local speed = Random(K.SPEED_MIN, K.SPEED_MAX)
		local sx, sy = x + math.cos(a) * K.OUT, y + math.sin(a) * K.OUT
		local vx, vy = math.cos(a) * speed, math.sin(a) * speed
		local e = EntityLoad(K.DUCK, sx, sy)
		if e and e ~= 0 then
			EntityLoadToEntity(K.HOMING, e)                    -- what the Homing spell gives a projectile
			EntityLoadToEntity(K.TRAIL, e)
			if app.net.LOCAL_ONLY_TAG then EntityAddTag(e, app.net.LOCAL_ONLY_TAG) end   -- every game casts its own
			if shooter then GameShootProjectile(shooter, sx, sy, sx + vx, sy + vy, e, false) end
			local pc = EntityGetFirstComponentIncludingDisabled(e, "ProjectileComponent")
			if pc then
				if shooter then
					ComponentSetValue2(pc, "mWhoShot", shooter)
					ComponentSetValue2(pc, "mEntityThatShot", shooter)
					local gd = EntityGetFirstComponentIncludingDisabled(shooter, "GenomeDataComponent")
					if gd then ComponentSetValue2(pc, "mShooterHerdId", ComponentGetValue2(gd, "herd_id")) end
				end
				local hit, extra, boom = scale_damage(pc, mult)
				if i == 1 then K.duck_line = string.format("each duck %.0f hit + %.0f fire + %.0f burst (%d%%)", hit * 25,
					extra * 25, boom * 25, math.floor(mult * 100 + 0.5)) end
			end
			local vc = EntityGetFirstComponentIncludingDisabled(e, "VelocityComponent")
			if vc then ComponentSetValue2(vc, "mVelocity", vx, vy) end
		end
	end
end

function K.on_message(app, p, sender)
	if type(p) ~= "table" then return end
	local f = K.fight
	if not f or p.n ~= f.n or f.phase ~= "live" then return end
	local me = app.net.my_peer_id()
	local x, y = tonumber(p.x), tonumber(p.y)
	if not x or not y then return end
	-- the shooter: this game's player (or creature), or this game's copy of the sender
	local shooter = (sender == me) and putil.get_controlled() or app.net.peer_entity(sender)
	if not alive(shooter) then shooter = nil end
	-- the aim: this game's view of the target (the target's own game: its own body), else the sender's view
	local tx, ty = tonumber(p.tx) or x, tonumber(p.ty) or y
	if p.t then
		local e = (p.t == me) and putil.get_controlled() or app.net.peer_entity(p.t)
		if alive(e) then
			local ex, ey = EntityGetTransform(e)
			tx, ty = ex, ey + K.BODY_DY
		end
	end
	cast(app, shooter, x, y, tx, ty, tonumber(p.m) or 1)
	K.flocks_here = K.flocks_here + 1
	log.info("Duck you!: %s's flock - %s", app.net.peer_name(sender), K.duck_line)
	if sender ~= me then
		log.debug("Duck you!: %s's ducks%s", app.net.peer_name(sender), p.t == me and " - at you" or "")
	end
end

-- dev panel
function K.status(now)
	local has = custom_perks.has(K.ID)
	if not has and K.flocks_here == 0 then return nil end
	local state = not has and "-" or (now < K.ready and string.format("recharging %.1f s", (K.ready - now) / 60) or "ready")
	local f = K.fight
	local pct = math.floor(((f and f.t and type(f.t.perks) == "table" and f.t.perks.ducks_damage) or 1) * 100 + 0.5)
	return string.format("Duck you!: %s; this fight's duck damage %d%%; flocks sent %d, flown here %d%s%s", state, pct,
		K.casts, K.flocks_here, K.last ~= "" and ("; " .. K.last) or "", K.duck_line ~= "" and ("; last: " .. K.duck_line) or "")
end

return K
