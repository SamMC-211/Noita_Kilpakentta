-- Death interception and elimination (GAME_DESIGN.md §7.4). The real player entity must never die: in Noita that
-- means Game Over. Two detection paths:
--   * EW mode (Entangled Worlds PvP + our takeover): EW's local_health keeps the player alive at 0 HP, restores a
--     little HP and calls pvp.move_next_hm(true) -> ew_adapter redirects that to M.on_ew_pvp_death(killer_peer).
--   * standalone mode: while "armed" we set wait_for_kill_flag_on_death and check hp <= 0 every frame ourselves.
-- Elimination itself (spectator, messages) is handled by match/fight_client.lua via M.on_eliminated.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")

local M = {
	armed = false,        -- standalone interception active
	eliminated = false,
	on_eliminated = nil,  -- function(killer_peer_or_false, description)
	describe_entity = nil,-- optional function(entity) -> name, peer (set by app)
	deaths = 0,
	-- 0.3.20: function(player, killer_peer, description) -> true when the death became something else (the custom perk
	-- Monstrous Return: the player comes back as a creature - perks/custom_perks.lua); set by app
	intercept = nil,
	-- 0.3.24: function(player, killer_peer, description) -> killer_peer, description: who the blow is really credited to
	-- (Divine Intervention: another player's holy bomb - perks/divine.lua, which tells the host). Runs before intercept,
	-- so a blow that turns the player into a creature counts too (user: "Yes, it counts"); set by app
	blame = nil,
}

local function restore_low_hp(player)
	local hp, max_hp = putil.get_hp(player)
	if hp <= 0 then
		local dm = putil.comp(player, "DamageModelComponent")
		-- same formula as EW local_health so both paths feel identical
		if dm then ComponentSetValue2(dm, "hp", math.max(3 * max_hp / 20, math.min(2 / 5, max_hp))) end
	end
end

function M.arm(player)
	local dm = putil.comp(player, "DamageModelComponent")
	if not dm then return end
	ComponentSetValue2(dm, "wait_for_kill_flag_on_death", true)
	putil.ensure_damage_hook(player)
	if not M.armed then log.debug("death interception armed") end
	M.armed = true
end

function M.disarm(player, is_ew)
	if M.armed and not is_ew then
		local dm = putil.comp(player, "DamageModelComponent")
		if dm then ComponentSetValue2(dm, "wait_for_kill_flag_on_death", false) end
	end
	M.armed = false
end

local function last_attacker()
	local frame = tonumber(GlobalsGetValue("nk_last_attacker_frame", "-99999")) or -99999
	if GameGetFrameNum() - frame > 300 then return nil end
	local e = tonumber(GlobalsGetValue("nk_last_attacker", "0")) or 0
	return e ~= 0 and e or nil
end

function M.eliminate(player, killer_peer, description)
	if M.eliminated then return end
	if M.blame then killer_peer, description = M.blame(player, killer_peer, description) end
	if M.intercept and M.intercept(player, killer_peer, description) then
		log.info("death turned into a comeback (killer: %s, %s)", killer_peer or "-", description or "")
		return
	end
	M.eliminated = true
	M.deaths = M.deaths + 1
	restore_low_hp(player)
	log.info("eliminated (killer: %s, %s)", killer_peer or "-", description or "")
	if M.on_eliminated then M.on_eliminated(killer_peer or false, description or "") end
end

-- standalone path: call every frame
function M.update(player)
	if not M.armed or M.eliminated or not putil.alive(player) then return end
	local hp = putil.get_hp(player)
	if hp <= 0 then
		local attacker = last_attacker()
		local name, peer = "unknown", false
		if attacker and M.describe_entity then name, peer = M.describe_entity(attacker) end
		if attacker == player then name, peer = "yourself", false end
		M.eliminate(player, peer, "killed by " .. tostring(name))
	end
end

-- 0.3.9, both modes: the damage hook stopped a lethal blow (Globals nk_lethal_n counts them, nk_lethal_by = the entity
-- responsible). Call every frame; `seen` is the count already handled (app.lua keeps it).
function M.check_lethal(player, seen)
	local n = tonumber(GlobalsGetValue("nk_lethal_n", "0")) or 0
	if n <= seen then return seen end
	if putil.alive(player) and not M.eliminated then
		local by = tonumber(GlobalsGetValue("nk_lethal_by", "0")) or 0
		local name, peer = "unknown", false
		if by ~= 0 and M.describe_entity and EntityGetIsAlive(by) then name, peer = M.describe_entity(by) end
		if by == player then name, peer = "yourself", false end
		M.eliminate(player, peer, "killed by " .. tostring(name))
	end
	return n
end

-- EW path (ew_adapter's pvp.move_next_hm replacement) - since 0.3.9 only a backstop (a critical hit that got past the
-- damage hook's lethal guard)
function M.on_ew_pvp_death(killer_peer)
	local player = putil.get_local_player()
	M.eliminate(player, killer_peer, killer_peer and ("killed by " .. tostring(killer_peer)) or "died")
end

-- 0.3.24: back INTO the running fight (Divine Intervention, match/fight_client.lua on_revive) with `frac` of max HP
function M.revive_partial(player, frac)
	M.eliminated = false
	local dm = putil.comp(player, "DamageModelComponent")
	if dm then
		local max_hp = ComponentGetValue2(dm, "max_hp")
		ComponentSetValue2(dm, "hp", math.max(0.04, max_hp * math.max(0.01, math.min(1, frac or 0.5))))
	end
end

-- back in the game (next fight / stop)
function M.revive(player)
	M.eliminated = false
	if putil.alive(player) then
		putil.heal_full(player)
	end
end

return M
