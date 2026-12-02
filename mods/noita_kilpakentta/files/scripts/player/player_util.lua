-- Small, dependable helpers for the LOCAL player entity. (Each client only ever moves/heals its own player;
-- under Entangled Worlds remote players are avatars driven by the network.)
local M = {}

function M.get_local_player()
	local list = EntityGetWithTag("player_unit")
	return list and list[1] or nil
end

-- Teleport + snap the camera + kill momentum (pattern from EW's pvp.lua tp()).
-- TODO(Phase 1): EW re-applies the transform 4 frames later to beat its own position sync; do the same in matches.
function M.teleport(player, x, y)
	EntityApplyTransform(player, x, y)
	local shooter = EntityGetFirstComponentIncludingDisabled(player, "PlatformShooterPlayerComponent")
	if shooter then ComponentSetValue2(shooter, "mDesiredCameraPos", x, y) end
	local chardata = EntityGetFirstComponentIncludingDisabled(player, "CharacterDataComponent")
	if chardata then ComponentSetValue2(chardata, "mVelocity", 0, 0) end
end

-- Temporary invulnerability (PROTECTION_ALL game effect).
function M.protect(player, frames)
	local comp = GetGameEffectLoadTo(player, "PROTECTION_ALL", true)
	if comp and comp ~= 0 then ComponentSetValue2(comp, "frames", frames) end
end

function M.heal_full(player)
	local dm = EntityGetFirstComponentIncludingDisabled(player, "DamageModelComponent")
	if dm then ComponentSetValue2(dm, "hp", ComponentGetValue2(dm, "max_hp")) end
end

-- displayed HP -> internal units (1.0 internal = 25 displayed)
function M.set_max_hp(player, displayed_hp)
	local dm = EntityGetFirstComponentIncludingDisabled(player, "DamageModelComponent")
	if dm then
		ComponentSetValue2(dm, "max_hp", displayed_hp / 25)
		ComponentSetValue2(dm, "hp", displayed_hp / 25)
	end
end

-- TODO(Phase 1): lock/unlock controls (ControlsComponent.enabled etc.), cleanse (status_list), kill projectiles,
-- prepare_for_match (wait_for_kill_flag_on_death + damage LuaComponent, PROTECTION_POLYMORPH, levitation cap).

return M
