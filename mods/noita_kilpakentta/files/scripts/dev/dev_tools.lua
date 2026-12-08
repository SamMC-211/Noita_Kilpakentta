-- Developer actions behind the dev panel: training dummy (with DPS readout), sparring enemy on demand, and the
-- Phase 0 spike helpers (S4 wand-edit replication, S6 perk replication). (0.3.19: the wand-editing toggle is gone -
-- every player can edit wands at any time, player/wand_editing.lua.)
-- 0.3.17 (core/access.lua): the host's alone in multiplayer - a guest's dev panel doesn't even show them, and each
-- action refuses for a guest anyway (a friend had granted himself 25 Glass Cannons with S6).
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local access = dofile_once("mods/noita_kilpakentta/files/scripts/core/access.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local loadout = dofile_once("mods/noita_kilpakentta/files/scripts/player/loadout.lua")

local T = { dummies = {} }

T.DUMMY_HP = 400 -- internal units = 10 000 displayed HP; refilled below 10 % so it never dies

function T.spawn_dummy(player)
	if access.refuse("training dummy") then return end
	if not putil.alive(player) then return end
	local x, y = EntityGetTransform(player)
	local e = EntityLoad("data/entities/props/dummy_target.xml", x + 48, y)
	if not e or e == 0 then return end
	local dm = EntityGetFirstComponentIncludingDisabled(e, "DamageModelComponent")
	if dm then
		ComponentSetValue2(dm, "max_hp", T.DUMMY_HP)
		ComponentSetValue2(dm, "hp", T.DUMMY_HP)
	end
	EntityAddTag(e, "nk_dummy")
	EntityAddTag(e, "ew_no_enemy_sync")
	table.insert(T.dummies, { id = e, last_hp = T.DUMMY_HP, hits = {}, last_hit = 0, total = 0 })
	log.info("training dummy spawned")
end

function T.remove_dummies()
	for _, d in ipairs(T.dummies) do
		if EntityGetIsAlive(d.id) then EntityKill(d.id) end
	end
	T.dummies = {}
end

-- every frame: track damage taken by dummies
function T.update()
	local now = GameGetFrameNum()
	for i = #T.dummies, 1, -1 do
		local d = T.dummies[i]
		local dm = EntityGetIsAlive(d.id) and EntityGetFirstComponentIncludingDisabled(d.id, "DamageModelComponent")
		if not dm then
			table.remove(T.dummies, i)
		else
			local hp, max_hp = ComponentGetValue2(dm, "hp"), ComponentGetValue2(dm, "max_hp")
			if hp < d.last_hp then
				local dmg = (d.last_hp - hp) * 25
				table.insert(d.hits, { f = now, dmg = dmg })
				d.last_hit, d.total = dmg, d.total + dmg
			end
			if hp < max_hp * 0.1 then
				ComponentSetValue2(dm, "hp", max_hp)
				hp = max_hp
			end
			d.last_hp = hp
			while #d.hits > 0 and now - d.hits[1].f > 180 do table.remove(d.hits, 1) end
		end
	end
end

function T.dummy_lines()
	local lines = {}
	for i, d in ipairs(T.dummies) do
		local sum = 0
		for _, h in ipairs(d.hits) do sum = sum + h.dmg end
		table.insert(lines, string.format("Dummy %d: last hit %.1f | DPS(3s) %.1f | total %.0f", i, d.last_hit, sum / 3, d.total))
	end
	return lines
end

function T.spawn_sparring_here(player)
	if access.refuse("sparring enemy") then return end
	if not putil.alive(player) then return end
	local x, y = EntityGetTransform(player)
	local id = config.setting("sparring_enemy", "shotgunner")
	if id == "mixed" then id = config.sparring_enemies[Random(1, #config.sparring_enemies)] end
	local e = EntityLoad("data/entities/animals/" .. id .. ".xml", x + 120, y - 10)
	-- its own tag: "nk_sparring" enemies that don't belong to the running fight are swept away (match/sparring.lua)
	if e and e ~= 0 then EntityAddTag(e, "nk_dev_enemy") end
end

function T.kill_me(app, player)
	if access.refuse("kill me") then return end
	if not putil.alive(player) then return end
	if app.mode == "ew" then
		local adapter = dofile_once("mods/noita_kilpakentta/files/scripts/net/ew_adapter.lua")
		if not adapter.takeover.active then
			log.screen("Kill me is disabled: EW PvP takeover is not active (use EW 'PvP' mode)")
			return
		end
	else
		local death = dofile_once("mods/noita_kilpakentta/files/scripts/player/death.lua")
		death.arm(player)
	end
	local _, max_hp = putil.get_hp(player)
	EntityInflictDamage(player, max_hp * 4 + 1, "DAMAGE_CURSE", "Kill me (dev)", "NONE", 0, 0, player)
end

-- S4: change the HELD wand's cast delay; the other client checks whether your fire rate changed there too.
function T.spike_s4(app, player)
	if access.refuse("S4 cast delay") then return end
	local inv = putil.comp(player, "Inventory2Component")
	local wand = inv and ComponentGetValue2(inv, "mActiveItem")
	if not wand or wand == 0 or not loadout.is_wand(wand) then
		log.screen("S4: hold a wand first")
		return
	end
	local ab = EntityGetFirstComponentIncludingDisabled(wand, "AbilityComponent")
	local v = ComponentObjectGetValue2(ab, "gunaction_config", "fire_rate_wait") - 5
	ComponentObjectSetValue2(ab, "gunaction_config", "fire_rate_wait", v)
	app.net.force_update_inventory()
	log.screen("S4: held wand cast delay is now %s frames (inventory re-sent)", v)
end

-- S6: grant a perk without a pickup entity
function T.grant_perk(player, perk_id)
	if access.refuse("grant perk") then return end
	if not putil.alive(player) then return end
	dofile_once("data/scripts/perks/perk.lua")
	perk_pickup(0, player, perk_id, true, false, true)
	log.screen("granted perk %s", perk_id)
end

return T
