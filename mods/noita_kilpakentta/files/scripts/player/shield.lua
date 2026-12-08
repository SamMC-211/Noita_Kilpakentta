-- The shield (block / parry, user design 2026-12-02), on every player:
--   * in a fight, the shield key (default: Q since 0.3.28 - E in 0.3.27, the right mouse button before) raises the Shield perk's
--     full-circle shield for
--     shield_window seconds (default 0.5 since 0.3.20; 0.75 in 0.3.18-19, 0.3 before), then it is on cooldown for
--     shield_cooldown seconds (default 3 since 0.3.18, was 4; counted from the press). Shield upgrades change both
--     (progression/upgrades.lua: +0.6 s up per Duration pick, cooldown picks that take off less each time, always a gap
--     between blocks - since 0.3.20 all four numbers are host settings, Mod Settings > Shield (block));
--   * a projectile that reaches the raised shield flies straight back along the line it came in on and becomes
--     yours: it can hurt whoever shot it (players, the sparring shotgunners...), never you;
--   * while it is up you take no damage at all (player/damage_hook.lua reads Globals nk_shield_until);
--   * with the right mouse button as the key (a player's own choice since 0.3.27), throwing is off during fights: a
--     throw that is winding up is
--     cancelled (Inventory2Component.mThrowItem cleared) and anything that leaves the hotbar anyway comes straight
--     back. (0.3.2 marked the hotbar items "permanently attached" instead - the game then treats a wand like an
--     always-cast card and stops drawing it in the hotbar; repair_items() clears that flag from old saves.)
--   * only the block takes shots over (0.3.30): a shot the game's own shields bounce (Energy Shield spells, the Shield
--     perk) keeps its shooter - M.keep_owners.
-- Networking: Entangled Worlds replays every shot on every client and each client decides its own player's damage,
-- so a reflection has to happen in every simulation. A block is therefore broadcast (message "shield") and EVERY
-- client raises that player's shield on its own copy of the player and reflects the projectiles it simulates.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local upgrades = dofile_once("mods/noita_kilpakentta/files/scripts/progression/upgrades.lua")

local M = {
	shields = {},           -- peer -> { entity, visual, until_frame, flash_until, done = { projectile -> true } }
	up_until = -1,          -- local player: shield up until this frame
	cooldown_until = -1,    -- local player: next block allowed from this frame
	cooldown_total = 1,
	fight_n = nil,
	throw_lock = false, tracked = {},  -- hotbar items seen during the fight (thrown ones are put back)
	reflected = 0,          -- local stats for the HUD flash
	last_reflect_frame = -100,
}

M.VISUAL = "data/entities/misc/perks/shield.xml"   -- the Shield perk's full-circle look, loaded by path
M.RADIUS = 16                                       -- px from the shield centre (the perk's own is 10 + 2.5 per stack)
M.CENTER_DY = -4                                    -- the perk sits 4 px above the player's origin
M.REACH = 48                                        -- search margin for fast projectiles (predicted below)
M.SOUND_BANK = "data/audio/Desktop/projectiles.bank"
M.SOUND_UP = "projectiles/magic/create"
M.SOUND_REFLECT = "player_projectiles/swapper/swap"
-- 0.3.27 (user: "revert the key bindings for shielding to allow you to right click again to throw items and potions,
-- rebind the shield to E by default but allow players to rebind the key for using the shield within the mod settings"):
-- 0.3.28 (user: "Ok make it Q instead"): Q by default, and a choice of keys and mouse buttons - Mod Settings > Shield
-- (block) > Shield key, every player their
-- own (settings.lua lists the same ids: keep the two in step). Codes: data/scripts/debug/keycodes.lua.
M.DEFAULT_KEY = "q"
M.KEYS = {
	e = { label = "E", key = 8 },                   -- Key_e (also the game's interact key)
	q = { label = "Q", key = 20 },                  -- Key_q
	r = { label = "R", key = 21 },                  -- Key_r
	f = { label = "F", key = 9 },                   -- Key_f (also the game's kick)
	g = { label = "G", key = 10 },                  -- Key_g
	t = { label = "T", key = 23 },                  -- Key_t
	z = { label = "Z", key = 29 },                  -- Key_z
	x = { label = "X", key = 27 },                  -- Key_x
	c = { label = "C", key = 6 },                   -- Key_c
	v = { label = "V", key = 25 },                  -- Key_v
	left_shift = { label = "LShift", key = 225 },   -- Key_LSHIFT
	left_ctrl = { label = "LCtrl", key = 224 },     -- Key_LCTRL
	left_alt = { label = "LAlt", key = 226 },       -- Key_LALT
	space = { label = "Space", key = 44 },          -- Key_SPACE
	caps_lock = { label = "Caps", key = 57 },       -- Key_CAPSLOCK
	middle_mouse = { label = "MMB", mouse = 3 },    -- Mouse_middle
	mouse_4 = { label = "M4", mouse = 6 },          -- Mouse_x1 (the back side button)
	mouse_5 = { label = "M5", mouse = 7 },          -- Mouse_x2 (the forward side button)
	right_mouse = { label = "RMB", mouse = 2 },     -- Mouse_right (throwing is off in fights then)
}

function M.key()
	local k = ModSettingGet("noita_kilpakentta.shield_key")
	if not M.KEYS[k] then k = M.DEFAULT_KEY end
	return k
end

function M.key_label() return M.KEYS[M.key()].label end

local function pressed()
	local k = M.KEYS[M.key()]
	if k.mouse then return InputIsMouseButtonJustDown(k.mouse) end
	return InputIsKeyJustDown(k.key)
end

local function frames(seconds, default)
	return math.max(1, math.floor((tonumber(seconds) or default) * 60 + 0.5))
end

-- ------------------------------------------------------------------------------------------- the visual
local function spawn_visual(x, y)
	local v = EntityLoad(M.VISUAL, x, y)
	if not v or v == 0 then return nil end
	-- keep the look (particle rings, light), drop the behaviour: no energy absorption, no hitbox, no parenting
	for _, name in ipairs({ "EnergyShieldComponent", "HitboxComponent", "InheritTransformComponent" }) do
		for _, c in ipairs(EntityGetComponentIncludingDisabled(v, name) or {}) do EntityRemoveComponent(v, c) end
	end
	EntityRemoveTag(v, "energy_shield")
	EntityAddTag(v, "nk_shield")
	-- size the rings like the perk does for bigger shields
	for _, c in ipairs(EntityGetComponentIncludingDisabled(v, "ParticleEmitterComponent") or {}) do
		local minr = ComponentGetValue2(c, "area_circle_radius")
		if minr == 0 then
			ComponentSetValue2(c, "area_circle_radius", 0, M.RADIUS)
		elseif minr ~= nil then
			ComponentSetValue2(c, "area_circle_radius", M.RADIUS, M.RADIUS)
		end
	end
	return v
end
M.spawn_visual = spawn_visual   -- 0.3.23: the grace bubble has the same look (player/grace.lua)

local function flash(st, on)
	if not (st.visual and EntityGetIsAlive(st.visual)) then return end
	local c = EntityGetFirstComponentIncludingDisabled(st.visual, "ParticleEmitterComponent", "shield_hit")
	if c then ComponentSetValue2(c, "is_emitting", on) end
end

local function drop(peer)
	local st = M.shields[peer]
	if st and st.visual and EntityGetIsAlive(st.visual) then EntityKill(st.visual) end
	M.shields[peer] = nil
end

-- raise `peer`'s shield on this client's copy of that player (entity) for dur frames
function M.raise(peer, entity, dur, now)
	if not entity or not EntityGetIsAlive(entity) then return end
	local st = M.shields[peer]
	local x, y = EntityGetTransform(entity)
	if st and st.entity == entity and st.visual and EntityGetIsAlive(st.visual) then
		st.until_frame = now + dur
	else
		drop(peer)
		st = { entity = entity, visual = spawn_visual(x, y + M.CENTER_DY), until_frame = now + dur, flash_until = -1,
			done = {} }
		M.shields[peer] = st
	end
	GamePlaySound(M.SOUND_BANK, M.SOUND_UP, x, y)
end

-- ------------------------------------------------------------------------------------------- shots' owners
-- 0.3.30 (user: "the only shield that should reflect spells back towards the enemy, reverse homing, etc. should be the Q
-- shield itself. Make the shield spells function as normal"): the game's own shields (the Energy Shield spells, Projectile
-- Energy Shield, the Shield perk) bounce shots off, and the game engine then hands a bounced shot to the shield's bearer -
-- it homes on its own shooter and can hurt them, just like a block. Neither this mod nor Entangled Worlds does that. So
-- every shot's first shooter is remembered here, and a change of shooter that the block (reflect below) didn't make is put
-- back (M.keep_owners): the shot still bounces off a game shield, but it stays its shooter's.
M.owners = {}          -- projectile -> { pc, who, ent, herd, dont } as first seen (the block writes its new owner here)
M.kept = 0             -- shots given back to their shooter (this session)
M.kept_pending = 0     -- not logged yet
M.kept_log_at = -100

local function owner_of(pc)
	return {
		pc = pc,
		who = ComponentGetValue2(pc, "mWhoShot") or 0,
		ent = ComponentGetValue2(pc, "mEntityThatShot") or 0,
		herd = ComponentGetValue2(pc, "mShooterHerdId") or 0,
		dont = ComponentObjectGetValue2(pc, "config_explosion", "dont_damage_this") or 0,
	}
end

-- ------------------------------------------------------------------------------------------- reflection
local function herd_of(entity)
	local g = EntityGetFirstComponentIncludingDisabled(entity, "GenomeDataComponent")
	return g and ComponentGetValue2(g, "herd_id") or nil
end

-- every projectile about to reach the shield goes straight back and becomes the shield owner's
local function reflect(st, ox, oy, now, is_local)
	local owner = st.entity
	local herd = herd_of(owner)
	local hits = 0
	for _, p in ipairs(EntityGetInRadiusWithTag(ox, oy, M.RADIUS + M.REACH, "projectile") or {}) do
		-- a heal fountain's rain falls through; an arena saw (arena/saws.lua) is a hazard of the arena, not a shot -
		-- it keeps its course (the raised shield still stops its damage)
		if not st.done[p] and not EntityHasTag(p, "nk_fountain_bolt") and not EntityHasTag(p, "nk_saw") then
			local pc = EntityGetFirstComponent(p, "ProjectileComponent")
			local vc = EntityGetFirstComponent(p, "VelocityComponent")
			if pc and vc and ComponentGetValue2(pc, "mWhoShot") ~= owner then
				local px, py = EntityGetTransform(p)
				local vx, vy = ComponentGetValue2(vc, "mVelocity")
				local dx, dy = ox - px, oy - py
				local dist = math.sqrt(dx * dx + dy * dy)
				local step = math.sqrt(vx * vx + vy * vy) / 60     -- px per frame
				-- coming at us and inside the shield by the next frame (fast shots are caught a frame early)
				if vx * dx + vy * dy > 0 and dist <= M.RADIUS + 2 * step + 2 then
					st.done[p] = true
					ComponentSetValue2(vc, "mVelocity", -vx, -vy)
					if dist < M.RADIUS and dist > 0.01 then         -- already inside: back to the shield's edge
						local _, _, rot, sx, sy = EntityGetTransform(p)
						EntitySetTransform(p, ox - dx / dist * M.RADIUS, oy - dy / dist * M.RADIUS, rot, sx, sy)
					end
					ComponentSetValue2(pc, "mWhoShot", owner)
					ComponentSetValue2(pc, "mEntityThatShot", owner)
					if herd then ComponentSetValue2(pc, "mShooterHerdId", herd) end
					ComponentSetValue2(pc, "collide_with_shooter_frames", -1)   -- never hits its new owner
					ComponentObjectSetValue2(pc, "config_explosion", "dont_damage_this", owner)
					-- time to fly back as far as it came
					local life = ComponentGetValue2(pc, "lifetime")
					if life and life > 0 then
						local start = ComponentGetValue2(pc, "mStartingLifetime") or life
						ComponentSetValue2(pc, "lifetime", life + math.max(0, start - life) + 10)
					end
					M.owners[p] = owner_of(pc)   -- the block's take-over stands (M.keep_owners)
					hits = hits + 1
				end
			end
		end
	end
	if hits > 0 then
		st.flash_until = now + 4
		flash(st, true)
		GamePlaySound(M.SOUND_BANK, M.SOUND_REFLECT, ox, oy)
		if is_local then
			M.reflected = M.reflected + hits
			M.last_reflect_frame = now
		end
	end
end

-- Every frame, everywhere (fights, the waiting room, sparring): a shot whose shooter changed since it was first seen,
-- and not by the block, gets its shooter back. A shot first seen without one (0) takes the first it gets.
function M.keep_owners(now)
	local seen, kept = {}, 0
	for _, p in ipairs(EntityGetWithTag("projectile") or {}) do
		local o = M.owners[p]
		if not o then
			local pc = EntityGetFirstComponentIncludingDisabled(p, "ProjectileComponent")
			if pc then o = owner_of(pc) end
		elseif o.who == 0 then
			if (ComponentGetValue2(o.pc, "mWhoShot") or 0) ~= 0 then o = owner_of(o.pc) end
		else
			local pc = o.pc
			if ComponentGetValue2(pc, "mWhoShot") ~= o.who or ComponentGetValue2(pc, "mShooterHerdId") ~= o.herd then
				ComponentSetValue2(pc, "mWhoShot", o.who)
				ComponentSetValue2(pc, "mEntityThatShot", o.ent)
				ComponentSetValue2(pc, "mShooterHerdId", o.herd)
				ComponentObjectSetValue2(pc, "config_explosion", "dont_damage_this", o.dont)
				kept = kept + 1
			end
		end
		if o then seen[p] = o end
	end
	M.owners = seen
	if kept > 0 then M.kept, M.kept_pending = M.kept + kept, M.kept_pending + kept end
	if M.kept_pending > 0 and now - M.kept_log_at >= 60 then
		log.info("shields: %d shot(s) bounced off a game shield - they stay their shooter's (only the block takes shots over)",
			M.kept_pending)
		M.kept_pending, M.kept_log_at = 0, now
	end
end

-- ------------------------------------------------------------------------------------------- throw lock
local function hotbar_items(player)
	for _, c in ipairs(EntityGetAllChildren(player) or {}) do
		if EntityGetName(c) == "inventory_quick" then return EntityGetAllChildren(c) or {} end
	end
	return {}
end

-- 0.3.2 left ItemComponent.permanently_attached on hotbar items (wands then vanish from the hotbar like always-cast
-- cards): clear it. Only the hotbar's own items - spells inside wands keep theirs (real always-cast spells).
function M.repair_items(player)
	if not putil.alive(player) then return end
	for _, item in ipairs(hotbar_items(player)) do
		local ic = EntityGetFirstComponentIncludingDisabled(item, "ItemComponent")
		if ic and ComponentGetValue2(ic, "permanently_attached") then
			ComponentSetValue2(ic, "permanently_attached", false)
			log.info("shield: repaired hotbar item %s (permanently attached flag from 0.3.2)", item)
		end
	end
end

local function set_throw_lock(player, on)
	if not on then
		M.tracked, M.throw_lock = {}, false
		return
	end
	-- a throw winding up (the item waits in mThrowItem during the throw animation): cancel it
	local inv = EntityGetFirstComponentIncludingDisabled(player, "Inventory2Component")
	if inv and (ComponentGetValue2(inv, "mThrowItem") or 0) ~= 0 then ComponentSetValue2(inv, "mThrowItem", 0) end
	-- remember what is in the hotbar, put back whatever got thrown anyway
	for _, item in ipairs(hotbar_items(player)) do M.tracked[item] = true end
	for item in pairs(M.tracked) do
		if not EntityGetIsAlive(item) then
			M.tracked[item] = nil
		elseif EntityGetRootEntity(item) ~= player then
			GamePickUpInventoryItem(player, item, false)
			log.info("shield: right-click threw an item in a fight - put it back (%s)", item)
		end
	end
	M.throw_lock = true
end

-- ------------------------------------------------------------------------------------------- per frame
-- Everything off (end of a fight, back in the waiting room): no shields, no immunity, cooldown ready.
function M.reset(player)
	for peer in pairs(M.shields) do drop(peer) end
	M.up_until, M.cooldown_until = -1, -1
	GlobalsSetValue("nk_shield_until", "-1")
	if putil.alive(player) then
		set_throw_lock(player, false)
		M.repair_items(player)
	end
end

-- ctx: { fight = fight_client.fight or nil, can_block = bool, t = fight tuning }
function M.update(app, player, now, ctx)
	local fight = ctx.fight
	local enabled = fight ~= nil and (fight.t == nil or fight.t.shield_enabled ~= false)
	if not enabled then
		if M.fight_n ~= nil or M.throw_lock then
			M.reset(player)
			M.fight_n = nil
		end
	else
		if M.fight_n ~= fight.n then                -- a new fight: shields down, cooldown ready
			M.reset(player)
			M.fight_n = fight.n
		end
		-- throwing is off for the whole fight when the shield is on the right mouse button
		if putil.alive(player) then set_throw_lock(player, M.key() == "right_mouse") end
		if ctx.can_block and now >= M.cooldown_until and pressed() then
			local t = fight.t or {}
			-- 0.3.17: this player's shield upgrades on top of the host's values (the message carries the duration, so
			-- every game raises it as long; the cooldown is this game's own business)
			-- 0.3.20: + the host's upgrade step sizes (Mod Settings > Shield (block)); base up time 0.5 s
			local window, cooldown = upgrades.shield_times(t.shield_window, t.shield_cooldown, t)
			local dur = frames(window, 0.5)
			local cd = math.max(dur, frames(cooldown, 3))
			M.up_until, M.cooldown_until, M.cooldown_total = now + dur, now + cd, cd
			GlobalsSetValue("nk_shield_until", tostring(now + dur))
			M.raise(app.net.my_peer_id(), player, dur, now)
			app.net.send(protocol.SHIELD, { n = fight.n, dur = dur })
		end
	end
	-- every raised shield on this client: follow its player, reflect, expire
	local me = app.net.my_peer_id()
	for peer, st in pairs(M.shields) do
		if now >= st.until_frame or not (st.entity and EntityGetIsAlive(st.entity)) then
			drop(peer)
		else
			local x, y = EntityGetTransform(st.entity)
			local cy = y + M.CENTER_DY
			if st.visual and EntityGetIsAlive(st.visual) then EntitySetTransform(st.visual, x, cy) end
			if st.flash_until >= 0 and now >= st.flash_until then
				st.flash_until = -1
				flash(st, false)
			end
			reflect(st, x, cy, now, peer == me)
		end
	end
end

-- another player blocked (every client, sender included: the sender's own shield is already up)
function M.on_message(app, p, sender)
	if type(p) ~= "table" or sender == app.net.my_peer_id() then return end
	local entity = app.net.peer_entity(sender)
	if entity then M.raise(sender, entity, tonumber(p.dur) or 18, GameGetFrameNum()) end
end

-- for the HUD
function M.state(now)
	return {
		up = now < M.up_until,
		ready = now >= M.cooldown_until,
		left = math.max(0, M.cooldown_until - now),
		total = M.cooldown_total,
		reflected_recently = now - M.last_reflect_frame < 30,
		key = M.key_label(),
	}
end

return M
