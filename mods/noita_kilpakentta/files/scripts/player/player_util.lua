-- Small, dependable helpers for the LOCAL player entity. (Each client only ever moves/heals its own player;
-- under Entangled Worlds remote players are avatars driven by the network.)
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")

local M = {}

M.DAMAGE_HOOK = "mods/noita_kilpakentta/files/scripts/player/damage_hook.lua"

function M.get_local_player()
	local list = EntityGetWithTag("player_unit")
	return list and list[1] or nil
end

-- 0.3.14 (CR-046, polymorph on Flooding Grounds): the creature the local player has been polymorphed into, or nil.
-- The game keeps the player inside the polymorph effect meanwhile (no player_unit entity) and tags the creature
-- polymorphed_player; Entangled Worlds' copies of the OTHER players' creatures carry ew_client.
function M.get_polymorphed()
	for _, e in ipairs(EntityGetWithTag("polymorphed_player") or {}) do
		if EntityGetIsAlive(e) and not EntityHasTag(e, "ew_client") and EntityGetRootEntity(e) == e then return e end
	end
	return nil
end

-- the body the local player controls right now: the player, or his creature while polymorphed
function M.get_controlled()
	return M.get_local_player() or M.get_polymorphed()
end

function M.alive(e)
	return e ~= nil and e ~= 0 and EntityGetIsAlive(e)
end

-- NOTE: Noita's API rejects an explicit nil for an optional string argument ("param 3 wasn't a string"), so the
-- tag is only passed when given. Same rule for every optional API argument: omit it, never pass nil.
local function comp(e, name, tag)
	if not M.alive(e) then return nil end
	if tag then return EntityGetFirstComponentIncludingDisabled(e, name, tag) end
	return EntityGetFirstComponentIncludingDisabled(e, name)
end
M.comp = comp

-- Teleport + snap the camera + kill momentum (pattern from EW's pvp.lua tp()).
function M.teleport(player, x, y)
	if not M.alive(player) then return end
	EntityApplyTransform(player, x, y)
	local shooter = comp(player, "PlatformShooterPlayerComponent")
	if shooter then ComponentSetValue2(shooter, "mDesiredCameraPos", x, y) end
	local chardata = comp(player, "CharacterDataComponent")
	if chardata then ComponentSetValue2(chardata, "mVelocity", 0, 0) end
end

-- Hold the player at a point (call every frame): used during countdowns and for spectators.
function M.pin(player, x, y)
	if not M.alive(player) then return end
	EntitySetTransform(player, x, y)
	local chardata = comp(player, "CharacterDataComponent")
	if chardata then ComponentSetValue2(chardata, "mVelocity", 0, 0) end
end

-- Temporary invulnerability. Returns the effect entity (kill it to end the protection early).
function M.protect(player, frames)
	if not M.alive(player) then return nil end
	local c, e = GetGameEffectLoadTo(player, "PROTECTION_ALL", true)
	if c and c ~= 0 then ComponentSetValue2(c, "frames", frames) end
	return e
end

function M.end_effect(effect_entity)
	if effect_entity and effect_entity ~= 0 and EntityGetIsAlive(effect_entity) then EntityKill(effect_entity) end
end

-- internal HP units (1.0 = 25 displayed)
function M.get_hp(player)
	local dm = comp(player, "DamageModelComponent")
	if not dm then return 0, 0 end
	return ComponentGetValue2(dm, "hp"), ComponentGetValue2(dm, "max_hp")
end

function M.heal_full(player)
	local dm = comp(player, "DamageModelComponent")
	if dm then ComponentSetValue2(dm, "hp", ComponentGetValue2(dm, "max_hp")) end
end

-- displayed HP -> max and current HP
function M.set_hp(player, displayed_hp)
	local dm = comp(player, "DamageModelComponent")
	if dm then
		local v = displayed_hp / 25
		if ComponentGetValue2(dm, "max_hp_cap") > 0 and ComponentGetValue2(dm, "max_hp_cap") < v then
			v = ComponentGetValue2(dm, "max_hp_cap") -- e.g. Glass Cannon caps max HP
		end
		ComponentSetValue2(dm, "max_hp", v)
		ComponentSetValue2(dm, "hp", v)
	end
end

function M.set_levitation(player, seconds)
	local cd = comp(player, "CharacterDataComponent")
	if cd then
		ComponentSetValue2(cd, "fly_time_max", seconds)
		ComponentSetValue2(cd, "mFlyingTimeLeft", seconds)
	end
end

local BUTTONS = { "mButtonDownFire", "mButtonDownFire2", "mButtonDownKick", "mButtonDownThrow", "mButtonDownLeft",
	"mButtonDownRight", "mButtonDownUp", "mButtonDownDown", "mButtonDownJump", "mButtonDownFly" }

-- Lock/unlock player input (countdowns, spectating, menus).
function M.lock(player, locked)
	local controls = comp(player, "ControlsComponent")
	if not controls then return end
	ComponentSetValue2(controls, "enabled", not locked)
	if locked then
		for _, field in ipairs(BUTTONS) do ComponentSetValue2(controls, field, false) end
	end
end

function M.is_locked(player)
	local controls = comp(player, "ControlsComponent")
	return controls ~= nil and not ComponentGetValue2(controls, "enabled")
end

-- Remove timed effects, stains, ingestion and fire (keeps perks and permanent effects). Pattern from EW remove_stuff.
function M.cleanse(player)
	if not M.alive(player) then return end
	for _, child in ipairs(EntityGetAllChildren(player) or {}) do
		if not EntityHasTag(child, "perk_entity") then
			local ge = EntityGetFirstComponentIncludingDisabled(child, "GameEffectComponent")
			local lt = EntityGetFirstComponentIncludingDisabled(child, "LifetimeComponent")
			if (ge and ComponentGetValue2(ge, "frames") ~= -1 and ComponentGetValue2(ge, "frames") < 216000)
				or (lt and ComponentGetValue2(lt, "lifetime") ~= -1 and ComponentGetValue2(lt, "lifetime") < 216000)
				or EntityHasTag(child, "projectile") then
				EntityKill(child)
			end
		end
	end
	if EntityGetFirstComponent(player, "StatusEffectDataComponent") then
		dofile_once("data/scripts/status_effects/status_list.lua")
		for _, effect in ipairs(status_effects or {}) do
			EntityRemoveStainStatusEffect(player, effect.id)
			EntityRemoveIngestionStatusEffect(player, effect.id)
		end
	end
	local dm = comp(player, "DamageModelComponent")
	if dm then
		ComponentSetValue2(dm, "mFireProbability", 0)
		ComponentSetValue2(dm, "mFireFramesLeft", 0)
		ComponentSetValue2(dm, "air_in_lungs", ComponentGetValue2(dm, "air_in_lungs_max"))
	end
end

-- Permanent polymorph protection (polymorph is unsafe in PvP and under EW) - everywhere except in the fights of an
-- arena that allows polymorph (arena.polymorph, 0.3.14: Flooding Grounds' chaotic polymorphine).
function M.ensure_polymorph_protection(player)
	if not M.alive(player) then return end
	if GameGetGameEffectCount(player, "PROTECTION_POLYMORPH") == 0 then
		local c = GetGameEffectLoadTo(player, "PROTECTION_POLYMORPH", true)
		if c and c ~= 0 then ComponentSetValue2(c, "frames", -1) end
	end
end

-- 0.3.14: lift our protection (every PROTECTION_POLYMORPH effect on the player except a drafted perk's: a perk that
-- protects is the player's own pick). Returns how many went.
-- 0.3.23 (user: "After dying in a test match I still did not come back as the polymorphed enemy"): gone AT ONCE - the
-- effect component is removed and its entity taken off the player before it is killed. EntityKill alone only takes
-- effect at the end of the frame, so a polymorph loaded right after it (Monstrous Return, the Try button) met the
-- protection still in place and the game refused it.
-- Every effect component counts (a child may hold more than one), and so does one sitting on the player itself.
function M.remove_polymorph_protection(player)
	if not M.alive(player) then return 0 end
	local n = 0
	local function strip(e)
		local hit = false
		for _, ge in ipairs(EntityGetComponentIncludingDisabled(e, "GameEffectComponent") or {}) do
			if ComponentGetValue2(ge, "effect") == "PROTECTION_POLYMORPH" then
				EntityRemoveComponent(e, ge)
				n, hit = n + 1, true
			end
		end
		return hit
	end
	for _, child in ipairs(EntityGetAllChildren(player) or {}) do
		if not EntityHasTag(child, "perk_entity") and strip(child) then
			EntityRemoveFromParent(child)
			EntityKill(child)
		end
	end
	strip(player)
	return n
end

-- 0.3.23: what still protects the player from polymorph after remove_polymorph_protection: a drafted perk (its own
-- pick - left alone), or anything else (a bug: logged by the callers). Returns perk count, other count.
function M.polymorph_protection_left(player)
	local perk, other = 0, 0
	if not M.alive(player) then return 0, 0 end
	local function count(e, is_perk)
		for _, ge in ipairs(EntityGetComponentIncludingDisabled(e, "GameEffectComponent") or {}) do
			if ComponentGetValue2(ge, "effect") == "PROTECTION_POLYMORPH" then
				if is_perk then perk = perk + 1 else other = other + 1 end
			end
		end
	end
	for _, child in ipairs(EntityGetAllChildren(player) or {}) do count(child, EntityHasTag(child, "perk_entity")) end
	count(player, false)
	return perk, other
end

-- 0.3.23: the input lock and the inventory back on (a body frozen by a panel - e.g. the pool editor - and then stored
-- away by a polymorph comes back still frozen)
function M.unfreeze(player)
	if not M.alive(player) then return end
	M.lock(player, false)
	local inv = EntityGetFirstComponentIncludingDisabled(player, "InventoryGuiComponent")
	if inv then EntitySetComponentIsEnabled(player, inv, true) end
end

-- Our damage LuaComponent: scales incoming damage (nk_damage_mult) and records the last attacker.
function M.ensure_damage_hook(player)
	if not M.alive(player) then return end
	if EntityGetFirstComponentIncludingDisabled(player, "LuaComponent", "nk_damage_hook") then return end
	EntityAddComponent2(player, "LuaComponent", {
		_tags = "nk_damage_hook",
		script_damage_about_to_be_received = M.DAMAGE_HOOK,
		script_damage_received = M.DAMAGE_HOOK,
		execute_every_n_frame = -1,
	})
end

-- Wand editing anywhere (dev toggle + Phase 9 edit window). Returns the effect entity.
function M.set_wand_editing(player, enabled, effect_entity)
	if enabled then
		local c, e = GetGameEffectLoadTo(player, "EDIT_WANDS_EVERYWHERE", true)
		if c and c ~= 0 then ComponentSetValue2(c, "frames", -1) end
		return e
	end
	M.end_effect(effect_entity)
	return nil
end

function M.herd_name(entity)
	local g = comp(entity, "GenomeDataComponent")
	if not g then return "?" end
	return HerdIdToString(ComponentGetValue2(g, "herd_id"))
end

-- 0.3.10 (user: "homing spells don't home to other player characters"): every player is a homing target in every game.
-- The game's homing (Homing, Accelerative homing...) only seeks entities tagged homing_target - monsters have it, the
-- player doesn't. Entangled Worlds tags the OTHER players' bodies only with its home_on_players lobby option, and never
-- your own player - yet a shot is replayed in every game and the victim's own game decides his damage: there the shot
-- had nothing to home on and flew past him. A homing shot never seeks the one who fired it (the game skips the shooter:
-- its own humanoid enemies carry the tag and fire homing_target-seeking shots; EW gives its "notplayer" body the tag
-- too), so tagging your own player is safe. Re-checked twice a second: EW rebuilds other players' bodies now and then.
local HOMING_TAG = "homing_target"
function M.ensure_homing_targets(app)
	local function tag(e)
		if e and e ~= 0 and EntityGetIsAlive(e) and not EntityHasTag(e, HOMING_TAG) then EntityAddTag(e, HOMING_TAG) end
	end
	tag(M.get_controlled())
	for _, peer in ipairs(app.net.roster()) do tag(app.net.peer_entity(peer)) end
end

-- 0.3.14: a polymorphed player (his creature) is a player too - clean-ups must never remove it
function M.is_player_like(e)
	return EntityHasTag(e, "player_unit") or EntityHasTag(e, "ew_peer") or EntityHasTag(e, "ew_client")
		or EntityHasTag(e, "nk_keep") or EntityHasTag(e, "polymorphed_player")
end

-- 0.3.12 (CR-044): remove without a bang. EntityKill is a death: an explosive barrel, tank, crate, sea mine or acid
-- mushroom - or a creature that blows up when it dies - goes off. A clean-up must never set anything off.
function M.kill_quietly(e)
	for _, c in ipairs(EntityGetComponentIncludingDisabled(e, "ExplodeOnDamageComponent") or {}) do
		EntityRemoveComponent(e, c)
	end
	-- a projectile (a bomb, a rocket) explodes when it dies, too
	for _, c in ipairs(EntityGetComponentIncludingDisabled(e, "ProjectileComponent") or {}) do
		ComponentSetValue2(c, "on_death_explode", false)
		ComponentSetValue2(c, "on_lifetime_out_explode", false)
	end
	-- 0.3.14: nor spill what it holds (a hanging sea mine's 300 px of burning liquid, a barrel's oil)
	for _, c in ipairs(EntityGetComponentIncludingDisabled(e, "MaterialInventoryComponent") or {}) do
		ComponentSetValue2(c, "on_death_spill", false)
	end
	EntityKill(e)
end

-- Kill everything of the given tags inside a rectangle (root entities only, never players), quietly (kill_quietly).
-- Entities with any of `keep_tags` are spared.
-- keep_files (optional): set of entity files to spare - e.g. an arena turret (0.3.7-0.3.11: Entangled Worlds' copy of
-- the host's turret didn't carry our tag; since 0.3.12 every game has its own tagged copy)
function M.kill_in_rect(x1, y1, x2, y2, tags, keep_tags, keep_files)
	local cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
	local r = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) / 2 + 32
	local killed = 0
	for _, e in ipairs(EntityGetInRadius(cx, cy, r) or {}) do
		local keep = M.is_player_like(e)
		for _, t in ipairs(keep_tags or {}) do
			if EntityHasTag(e, t) then keep = true end
		end
		if not keep and keep_files and keep_files[EntityGetFilename(e)] then keep = true end
		if EntityGetRootEntity(e) == e and not keep then
			local x, y = EntityGetTransform(e)
			if x >= x1 - 32 and x <= x2 + 32 and y >= y1 - 32 and y <= y2 + 32 then
				for _, t in ipairs(tags) do
					if EntityHasTag(e, t) then
						M.kill_quietly(e)
						killed = killed + 1
						break
					end
				end
			end
		end
	end
	if killed > 0 then log.debug("killed %s entities in rect", killed) end
	return killed
end

return M
