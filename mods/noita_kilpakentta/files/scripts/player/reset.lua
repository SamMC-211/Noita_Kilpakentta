-- A new game for this game's own player (0.3.17, user 2026-12-06: "this new game option should reset perks, health,
-- wands, spells etc."): every perk and player upgrade comes off. The match loadout that runs right after
-- (player/loadout.lua match_loadout) replaces the inventory and sets max HP and levitation to the match's values.
--
-- Perks: what the game itself does when it takes perks away (data/scripts/perks/perk.lua, IMPL_remove_all_perks) - the
-- picked flags and counts, each perk's own func_remove, its effects, entities and components - but only on THIS player.
-- The game's version also kills every perk entity anywhere in the world, and under Entangled Worlds those include the
-- perks EW puts on its copies of the other players.
-- The others: EW only ever adds perks to its copies (a perk that disappears from a player's list is never taken off
-- them), so after a reset every game rebuilds its copy of that player (protocol "player_reset" -> the net layer's
-- rebuild_peer_later: EW makes a fresh copy and gives it the perks the player has now).
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local upgrades = dofile_once("mods/noita_kilpakentta/files/scripts/progression/upgrades.lua")

local M = {}

-- every perk of `player` off; returns the list of perk ids that were removed
function M.remove_perks(player)
	if not putil.alive(player) then return {} end
	dofile_once("data/scripts/perks/perk.lua")          -- perk_list, get_perk_picked_flag_name (and perk_utilities)
	local removed = {}
	for _, perk in ipairs(perk_list or {}) do
		local flag = get_perk_picked_flag_name(perk.id)
		local count = tonumber(GlobalsGetValue(flag .. "_PICKUP_COUNT", "0")) or 0
		if (GameHasFlagRun(flag) or count > 0) and not perk.do_not_remove then
			GameRemoveFlagRun(flag)
			GlobalsSetValue(flag .. "_PICKUP_COUNT", "0")
			for _, field in ipairs({ "game_effect", "game_effect2" }) do
				if perk[field] then
					local c = GameGetGameEffect(player, perk[field])
					if c and c ~= 0 then ComponentSetValue2(c, "frames", 1) end
				end
			end
			if perk.func_remove then
				local ok, err = pcall(perk.func_remove, player)
				if not ok then log.warn("perk %s: removing it failed: %s", perk.id, tostring(err)) end
			end
			for _, other in ipairs(perk.remove_other_perks or {}) do GameRemoveFlagRun(get_perk_picked_flag_name(other)) end
			table.insert(removed, perk.id)
		end
	end
	-- the perks' own pieces on this player: their entities (HUD icons, effects, particles) and components
	for _, child in ipairs(EntityGetAllChildren(player) or {}) do
		if EntityHasTag(child, "perk_entity") then
			local ik = EntityGetFirstComponent(child, "IKLimbWalkerComponent")
			if ik then ComponentSetValue2(ik, "affect_flying", false) end
			EntityKill(child)
		end
	end
	for _, c in ipairs(EntityGetAllComponents(player) or {}) do
		if ComponentHasTag(c, "perk_component") then EntityRemoveComponent(player, c) end
	end
	-- the looks some perks leave (halo, rat / fungus / ghost / lukki levels), as the game resets them
	if add_halo_level then pcall(add_halo_level, player, 0, 0) end
	for _, name in ipairs({ "PLAYER_RATTINESS_LEVEL", "PLAYER_FUNGAL_LEVEL", "PLAYER_GHOSTNESS_LEVEL",
		"PLAYER_LUKKINESS_LEVEL", "PLAYER_HALO_LEVEL" }) do
		GlobalsSetValue(name, "0")
	end
	EntitySetComponentsWithTagEnabled(player, "lukki_enable", false)
	EntitySetComponentsWithTagEnabled(player, "player_hat", false)
	if EntityGetComponent(player, "SpriteComponent", "player_hat2") then
		EntitySetComponentsWithTagEnabled(player, "player_hat2_shadow", true)
	end
	return removed
end

-- the whole reset; the caller replaces the inventory and sets HP / levitation next (loadout.match_loadout)
function M.new_game(app, player)
	if not putil.alive(player) then return end
	local removed = M.remove_perks(player)
	upgrades.reset(player)
	local dm = putil.comp(player, "DamageModelComponent")
	if dm then ComponentSetValue2(dm, "max_hp_cap", 0) end      -- Glass Cannon's cap, if its removal left one
	putil.cleanse(player)
	log.info("new game: %d perk(s) removed (%s), upgrades reset", #removed, table.concat(removed, ","))
	-- every other game rebuilds its copy of this player once our perk list (sent by EW every 2 s) is empty
	if app and app.net then app.net.send(protocol.PLAYER_RESET, { n = #removed }) end
end

return M
