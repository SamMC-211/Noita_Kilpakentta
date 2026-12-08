-- LuaComponent script on the LOCAL player (added by player_util.ensure_damage_hook). Runs in its own Lua context,
-- so it only talks to the rest of the mod through Globals.
--   * scales incoming damage by the host's "Damage taken x" tuning (Globals nk_damage_mult); heals are untouched
--   * remembers the last attacker entity for kill credit in solo/standalone fights
--   * the lethal guard (0.3.9, moved to damage_received in 0.3.10): a blow that kills never does - the player is put
--     back on KEEP_HP and the mod is told (Globals nk_lethal_n, nk_lethal_by); player/death.lua eliminates them in a
--     fight, heals them outside one. Entangled Worlds therefore never sees a death: no "notplayer" ghost taking over
--     the body, no trip to a Holy Mountain, in any EW game mode (multiplayer session 2026-12-03).
--     It runs AFTER the hit: the game has applied immunities, resistances and critical hits and taken the HP off
--     (EW's own damage scripts rely on that: system/damage/cbs/host_adjust_received_damage.lua adds `damage` back).
--     0.3.9 judged the raw hit before that - a player immune to electricity (Electricity perk) was "killed" by
--     electricity that would have done nothing (second multiplayer session). The player can't die meanwhile: EW
--     (local health) and standalone death.arm set wait_for_kill_flag_on_death.

--   * 0.3.14 (CR-046, polymorph on Flooding Grounds): the hook also goes on the creature a player is polymorphed into
--     (scripts/player/polymorph.lua). Entangled Worlds sends that creature to the other games - hook included - and
--     tags those copies ew_client: on a copy the hook does nothing (its blows are the other player's business, decided
--     in his own game; here they would have "eliminated" the wrong player).

--   * 0.3.17 hit markers (ui/hit_markers.lua): every hit that took HP is queued in Globals nk_hitq as
--     "<entity responsible>:<damage>;" - the mod tells the shooter (EW decides hits in the victim's game only).

local KEEP_HP = 0.04   -- internal HP left after a lethal blow (1 displayed)
local HIT_QUEUE_MAX = 2000   -- characters; the mod empties the queue every frame

local function is_copy()
	local me = GetUpdatedEntityID()
	return me ~= nil and me ~= 0 and EntityHasTag(me, "ew_client")
end

function damage_about_to_be_received(damage, x, y, entity_thats_responsible, critical_hit_chance)
	if is_copy() then return damage, critical_hit_chance end
	-- the waiting room (world/lobby.lua): nobody can be hurt there - not by other players, not by their own spells
	if damage > 0 and GlobalsGetValue("nk_protect", "0") == "1" then
		return 0, 0
	end
	-- the shield is up (player/shield.lua): no damage of any kind
	if damage > 0 and GameGetFrameNum() <= (tonumber(GlobalsGetValue("nk_shield_until", "-1")) or -1) then
		return 0, 0
	end
	-- 0.3.23: a grace period (player/grace.lua - the arena's first seconds, a Monstrous Return creature's): none either
	if damage > 0 and GameGetFrameNum() <= (tonumber(GlobalsGetValue("nk_grace_until", "-1")) or -1) then
		return 0, 0
	end
	-- 0.3.26: Monstrous Return is turning the player into a creature (perks/custom_perks.lua): nothing lands meanwhile
	if damage > 0 and GameGetFrameNum() <= (tonumber(GlobalsGetValue("nk_turning_until", "-1")) or -1) then
		return 0, 0
	end
	if damage > 0 then
		local mult = tonumber(GlobalsGetValue("nk_damage_mult", "1")) or 1
		if mult ~= 1 then damage = damage * mult end
	end
	return damage, critical_hit_chance
end

-- 0.3.25 "Duck you!" (perks/ducks.lua): a hit from an enemy - another player (or their creature), a creature or a
-- sparring enemy. Not yourself, nothing without a culprit (fire and poison ticks, falls), not the arena's turrets and saws.
local FOE_TAGS = { "ew_peer", "ew_client", "player_unit", "polymorphed_player", "enemy", "nk_sparring", "nk_dev_enemy" }
local function is_foe(e, me)
	if e == nil or e == 0 or e == me or not EntityGetIsAlive(e) then return false end
	if EntityHasTag(e, "nk_turret") or EntityHasTag(e, "nk_saw") then return false end
	for _, t in ipairs(FOE_TAGS) do
		if EntityHasTag(e, t) then return true end
	end
	return false
end

function damage_received(damage, message, entity_thats_responsible, is_fatal, projectile_thats_responsible)
	if is_copy() then return end
	local me = GetUpdatedEntityID()
	if damage > 0 and is_foe(entity_thats_responsible, me) then
		GlobalsSetValue("nk_hurt_n", tostring((tonumber(GlobalsGetValue("nk_hurt_n", "0")) or 0) + 1))
		GlobalsSetValue("nk_hurt_by", tostring(entity_thats_responsible))
	end
	if damage > 0 and entity_thats_responsible ~= nil and entity_thats_responsible ~= 0 then
		GlobalsSetValue("nk_last_attacker", tostring(entity_thats_responsible))
		GlobalsSetValue("nk_last_attacker_frame", tostring(GameGetFrameNum()))
		if entity_thats_responsible ~= me then
			local q = GlobalsGetValue("nk_hitq", "")
			if #q < HIT_QUEUE_MAX then
				GlobalsSetValue("nk_hitq", q .. tostring(entity_thats_responsible) .. ":" .. tostring(damage) .. ";")
			end
		end
	end
	if damage <= 0 and not is_fatal then return end
	local dm = me and me ~= 0 and EntityGetFirstComponent(me, "DamageModelComponent")
	if not dm then return end
	-- the HP is already down by this hit: below the sliver (or the game calls it fatal) -> back to the sliver, eliminated
	if ComponentGetValue2(dm, "hp") < KEEP_HP or is_fatal then
		ComponentSetValue2(dm, "hp", math.max(KEEP_HP, ComponentGetValue2(dm, "hp")))
		GlobalsSetValue("nk_lethal_n", tostring((tonumber(GlobalsGetValue("nk_lethal_n", "0")) or 0) + 1))
		GlobalsSetValue("nk_lethal_by", tostring(entity_thats_responsible or 0))
		-- 0.3.25: which body took it (the player, or the creature they are) - a blow on the player's body in the moment a
		-- Monstrous Return creature replaces it must not end that creature (core/app.lua)
		GlobalsSetValue("nk_lethal_on", tostring(me))
	end
end
