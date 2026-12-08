-- Wand editing (0.3.19, user 2026-12-06: "make it so that all players can edit their wands all of the time").
-- Every player has the game's "edit wands everywhere" effect (EDIT_WANDS_EVERYWHERE - what the Tinker with Wands
-- Everywhere perk gives) at all times: in the waiting room, during fights, while spectating. Before 0.3.19 only the
-- waiting room gave it; the host's Mod Setting "Wand editing" = "Only in the waiting room" brings that rule back.
--   * Each game handles its own player. The effect is permanent (frames -1), so the fight-start cleanse keeps it; it
--     is checked every EVERY frames, so a new player body (an Entangled Worlds respawn, the end of a polymorph) gets
--     it again too.
--   * Closing the inventory sends this player's wands to the other games at once (EW's inventory sync), so a wand
--     edited mid-fight fires the new way on every screen straight away.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local access = dofile_once("mods/noita_kilpakentta/files/scripts/core/access.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local sync = dofile_once("mods/noita_kilpakentta/files/scripts/match/sync.lua")

local M = { allowed = nil, was_open = false }
M.EFFECT = "EDIT_WANDS_EVERYWHERE"
M.EVERY = 30

-- the host's rule: "anywhere" | "waiting_room". 0.3.20 (the host's switch in the dev panel, user: "the hosts option in
-- the dev menu should turn it on/off for everyone"): live, not frozen with the fight - the host and solo read their own
-- setting, a guest the host's state message (every 2 s); the fight's tuning only until the first state message.
function M.rule(fight)
	if access.is_guest() then
		if type(sync.last) == "table" and sync.last.wand_editing then return sync.last.wand_editing end
		local t = fight and fight.t
		if t and t.wand_editing then return t.wand_editing end
	end
	return M.host_rule()
end

-- this game's own setting (the host's rule when this game hosts)
function M.host_rule()
	return config.setting("wand_editing", config.defaults.wand_editing)
end

-- the dev panel's switch (host / solo): the Mod Setting now, and for the menu
function M.set_host_rule(v)
	if v ~= "anywhere" and v ~= "waiting_room" then return end
	ModSettingSetNextValue("noita_kilpakentta.wand_editing", v, false)
	ModSettingSet("noita_kilpakentta.wand_editing", v)
	log.info("wand editing (host's rule, for everyone): %s", v)
end

-- every editing effect on the player (ours, or one left in an older save by the waiting room)
local function remove_all(player)
	for _, child in ipairs(EntityGetAllChildren(player) or {}) do
		local ge = EntityGetFirstComponentIncludingDisabled(child, "GameEffectComponent")
		if ge and ComponentGetValue2(ge, "effect") == M.EFFECT then EntityKill(child) end
	end
end

-- every frame, every game. ctx = { fight = fight_client.fight, in_lobby = lobby.inside, inventory_open = bool }
function M.update(app, player, now, ctx)
	if not putil.alive(player) then return end
	local allowed = (M.rule(ctx.fight) ~= "waiting_room") or ctx.in_lobby == true
	if allowed ~= M.allowed or now % M.EVERY == 0 then
		if allowed then
			if GameGetGameEffectCount(player, M.EFFECT) <= 0 then putil.set_wand_editing(player, true) end
		elseif GameGetGameEffectCount(player, M.EFFECT) > 0 then
			remove_all(player)
		end
		if allowed ~= M.allowed then
			log.debug("wand editing: %s", allowed and "on" or "off (only in the waiting room)")
			M.allowed = allowed
		end
	end
	-- the inventory was just closed: the other games get this player's wands now (EW mode; a no-op solo)
	local open = ctx.inventory_open == true
	if M.was_open and not open then app.net.force_update_inventory() end
	M.was_open = open
end

-- dev panel
function M.status_line(fight)
	return string.format("Wand editing: %s (%s)", M.allowed and "on" or "off", M.rule(fight) == "waiting_room"
		and "only in the waiting room" or "anywhere, any time")
end

return M
