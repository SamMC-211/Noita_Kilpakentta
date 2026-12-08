-- Starting loadout + test helpers (GAME_DESIGN.md §5). Builds the preset wands (Caster, Digger, Reservoir) from tuning values
-- (config.read_tuning: Mod Settings), gives test spells, refills limited-use spells.
-- Phase 4 will call give_wands() at match start with the match seed; the dev panel calls it on demand.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local util = dofile_once("mods/noita_kilpakentta/files/scripts/core/util.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
dofile_once("data/scripts/gun/procedural/gun_action_utils.lua") -- AddGunAction

local M = {}
M.WAND_FILE = "mods/noita_kilpakentta/files/entities/nk_wand.xml"

local catalog = nil
local function spells_catalog()
	if catalog == nil then
		local ok, data = pcall(dofile_once, "mods/noita_kilpakentta/files/data/spell_catalog.lua")
		catalog = (ok and type(data) == "table" and data.spells) or {}
	end
	return catalog
end

function M.spell_exists(id)
	return spells_catalog()[id] ~= nil
end

function M.is_wand(e)
	local ab = putil.comp(e, "AbilityComponent")
	return ab ~= nil and ComponentGetValue2(ab, "use_gun_script") == true
end

function M.held_wands(player)
	local out = {}
	for _, item in ipairs(GameGetAllInventoryItems(player) or {}) do
		if M.is_wand(item) then table.insert(out, item) end
	end
	return out
end

function M.remove_wands(player)
	for _, wand in ipairs(M.held_wands(player)) do GameKillInventoryItem(player, wand) end
end

local function set_sprite(wand, ability, sprite)
	if not sprite then return end
	ComponentSetValue2(ability, "sprite_file", sprite.file)
	local spr = EntityGetFirstComponentIncludingDisabled(wand, "SpriteComponent", "item")
	if spr then
		ComponentSetValue2(spr, "image_file", sprite.file)
		ComponentSetValue2(spr, "offset_x", sprite.grip_x)
		ComponentSetValue2(spr, "offset_y", sprite.grip_y)
	end
	local hotspot = EntityGetFirstComponentIncludingDisabled(wand, "HotspotComponent", "shoot_pos")
	if hotspot then ComponentSetValue2(hotspot, "offset", sprite.tip_x - sprite.grip_x, sprite.tip_y - sprite.grip_y) end
end

-- Apply a wand spec (see config.read_tuning().wands[i]) to an existing wand entity.
function M.apply_stats(wand, spec)
	local ab = putil.comp(wand, "AbilityComponent")
	if not ab then return end
	ComponentSetValue2(ab, "ui_name", spec.name or "Wand")
	ComponentObjectSetValue2(ab, "gun_config", "deck_capacity", spec.capacity)
	ComponentObjectSetValue2(ab, "gun_config", "actions_per_round", spec.actions_per_round)
	ComponentObjectSetValue2(ab, "gun_config", "reload_time", spec.recharge)
	ComponentObjectSetValue2(ab, "gun_config", "shuffle_deck_when_empty", spec.shuffle == true)
	ComponentObjectSetValue2(ab, "gunaction_config", "fire_rate_wait", spec.cast_delay)
	ComponentObjectSetValue2(ab, "gunaction_config", "spread_degrees", spec.spread)
	ComponentObjectSetValue2(ab, "gunaction_config", "speed_multiplier", spec.speed_mult)
	ComponentSetValue2(ab, "mana_max", spec.mana_max)
	ComponentSetValue2(ab, "mana", spec.mana_max)
	ComponentSetValue2(ab, "mana_charge_speed", spec.mana_charge)
	set_sprite(wand, ab, spec.sprite)
end

-- "$STARTER" / "$DIGGER" -> real spell ids. seed: match seed (or frame number for dev buttons).
function M.resolve_spell(token, t, seed, peer_id)
	if token == "$STARTER" then
		if t.starter_spell_mode == "fixed" then return t.starter_spell_fixed end
		local pool = t.starter_spell_pool or { "LIGHT_BULLET" }
		local b = (t.starter_spell_mode == "per_player_random") and util.hash(tostring(peer_id or "me")) or 1
		SetRandomSeed(seed or GameGetFrameNum(), b)
		return pool[Random(1, #pool)]
	elseif token == "$DIGGER" then
		return t.digger_spell
	end
	return token
end

-- Replace the player's wands with the preset wands. Returns the list of wand entities.
function M.give_wands(player, t, seed, peer_id)
	if not putil.alive(player) then return {} end
	M.remove_wands(player)
	local x, y = EntityGetTransform(player)
	local made = {}
	for i, spec in ipairs(t.wands or {}) do
		local wand = EntityLoad(M.WAND_FILE, x, y)
		EntityAddTag(wand, "nk_wand")
		M.apply_stats(wand, spec)
		for _, token in ipairs(spec.spells or {}) do
			local id = M.resolve_spell(token, t, seed, peer_id)
			if id and M.spell_exists(id) then
				AddGunAction(wand, id)
			else
				log.warn("wand %s: unknown spell '%s' skipped", i, id)
			end
		end
		GamePickUpInventoryItem(player, wand, false)
		table.insert(made, wand)
	end
	log.info("gave %s wands", #made)
	return made
end

-- Add spells (ids) to the player's spell inventory. Returns how many were given.
function M.give_spells(player, ids)
	if not putil.alive(player) then return 0 end
	local x, y = EntityGetTransform(player)
	local n = 0
	for _, id in ipairs(ids) do
		if M.spell_exists(id) then
			local card = CreateItemActionEntity(id, x, y)
			GamePickUpInventoryItem(player, card, false)
			n = n + 1
		else
			log.warn("unknown spell id '%s' (see docs/generated/spell_catalog.md)", id)
		end
	end
	return n
end

M.FLASKS = {
	empty = "data/entities/items/pickup/potion_empty.xml",
	water = "data/entities/items/pickup/potion_water.xml",
}

-- Everything the player carries goes: wands, flasks, loose spells, other items (Phase 4: everyone starts a match
-- with exactly the same things).
function M.wipe_inventory(player)
	if not putil.alive(player) then return 0 end
	local n = 0
	for _, item in ipairs(GameGetAllInventoryItems(player) or {}) do
		GameKillInventoryItem(player, item)
		n = n + 1
	end
	return n
end

M.loaded_seed = nil   -- the match (seed) whose starting loadout this player already got: never twice for one match

-- Match start (Phase 4; user choices 2026-12-02): wipe the inventory, then the preset wands (starter spell
-- from the match seed - the same random spell for everyone by default), a flask (empty by default), full HP.
-- Runs on every client for its own player (match_client on_start_hooks); EW syncs the inventory afterwards.
-- 0.3.8: the test shortcut "new match on this map" sends keep_inventory - everyone keeps what they carry. Whenever
-- the inventory IS replaced, a line on screen says so (a reset nobody asked for can't go unnoticed again).
-- 0.3.17: a match start is a NEW GAME (user 2026-12-06: "this new game option should reset perks, health, wands,
-- spells etc."): every perk and player upgrade comes off first (player/reset.lua). Max HP and levitation are set here,
-- at the match start only - fights just heal (a perk's or an upgrade's extra HP lasts the whole match). A player who
-- joins a running match gets the same fresh start (protocol "loadout").
function M.match_loadout(app, payload)
	local player = putil.get_local_player()
	if not putil.alive(player) then return end
	local t = payload.t or {}
	if payload.keep_inventory then
		-- the test shortcut keeps everything: wands, items, perks, upgrades (0.3.17: their HP and levitation too)
		M.loaded_seed = payload.seed
		putil.heal_full(player)
		local upgrades = dofile_once("mods/noita_kilpakentta/files/scripts/progression/upgrades.lua")
		putil.set_levitation(player, (t.levitation_seconds or 3) + upgrades.flight_bonus())
		log.info("match loadout skipped (new match on a chosen map): inventory, perks and upgrades kept")
		GamePrint("New match on a chosen map - you keep your wands, items, perks and upgrades")
		return
	end
	if payload.seed ~= nil and payload.seed == M.loaded_seed then
		log.warn("match loadout: match %s was already equipped - not replacing the inventory again", tostring(payload.seed))
		return
	end
	M.loaded_seed = payload.seed
	-- loaded here, not at the top: reset.lua -> upgrades.lua -> this file
	dofile_once("mods/noita_kilpakentta/files/scripts/player/reset.lua").new_game(app, player)
	-- 0.3.20: no drafted items in a new game (the flasks come with every fight start - player/kit.lua)
	dofile_once("mods/noita_kilpakentta/files/scripts/player/kit.lua").reset()
	local removed = M.wipe_inventory(player)
	local wands = M.give_wands(player, t, payload.seed, app.net.my_peer_id())
	local flask = M.FLASKS[t.starting_flask or "empty"]
	if flask then
		local x, y = EntityGetTransform(player)
		local f = EntityLoad(flask, x, y)
		if f and f ~= 0 then GamePickUpInventoryItem(player, f, false) end
	end
	putil.set_hp(player, t.starting_hp or 100)
	putil.set_levitation(player, t.levitation_seconds or 3)
	app.net.force_update_inventory()
	log.info("match loadout: removed %s items, %s wands, flask %s", removed, #wands, tostring(t.starting_flask))
	GamePrint("New game: perks and upgrades reset, your inventory was replaced with the starting wands")
end

-- one wand-stat card on one wand's AbilityComponent; false = unknown card
local function apply_card_to(ab, id)
	local function add(obj, key, d, lo)
		local v = ComponentObjectGetValue2(ab, obj, key) + d
		if lo and v < lo then v = lo end
		ComponentObjectSetValue2(ab, obj, key, v)
	end
	if id == "CAPACITY" then add("gun_config", "deck_capacity", 1)
	elseif id == "CAST_DELAY" then add("gunaction_config", "fire_rate_wait", -4, -21)
	elseif id == "RECHARGE" then add("gun_config", "reload_time", -6, -21)
	elseif id == "MANA_MAX" then ComponentSetValue2(ab, "mana_max", ComponentGetValue2(ab, "mana_max") + 60)
	elseif id == "MANA_CHARGE" then ComponentSetValue2(ab, "mana_charge_speed", ComponentGetValue2(ab, "mana_charge_speed") + 30)
	elseif id == "SPREAD" then add("gunaction_config", "spread_degrees", -4, -45)
	elseif id == "SPEED" then
		ComponentObjectSetValue2(ab, "gunaction_config", "speed_multiplier",
			ComponentObjectGetValue2(ab, "gunaction_config", "speed_multiplier") * 1.2)
	else
		return false
	end
	return true
end

-- The wand upgrades (progression/upgrades.lua, kind "wand"). 0.3.11 (user: "any buffs to the wand during the between
-- round phase should apply to all wands"): the card goes on EVERY wand the player carries - it used to be the Caster
-- only. Returns how many wands got it (0 = no wand, or an unknown card). Phase 8 replaces these cards.
function M.apply_card(player, id)
	local n = 0
	for _, wand in ipairs(M.held_wands(player)) do
		local ab = putil.comp(wand, "AbilityComponent")
		if ab then
			if not apply_card_to(ab, id) then
				log.warn("unknown wand card '%s'", tostring(id))
				return 0
			end
			n = n + 1
		end
	end
	log.info("card %s applied to %d wands", id, n)
	return n
end

-- Every wand full of mana (each fight start, 0.3.11): a wand like the Reservoir (1500 mana at 20 per second) would
-- otherwise start a fight nearly empty after a big combo in the last one. Returns how many wands were topped up.
function M.refill_mana(player)
	local n = 0
	for _, wand in ipairs(M.held_wands(player)) do
		local ab = putil.comp(wand, "AbilityComponent")
		if ab and ComponentGetValue2(ab, "mana") < ComponentGetValue2(ab, "mana_max") then
			ComponentSetValue2(ab, "mana", ComponentGetValue2(ab, "mana_max"))
			n = n + 1
		end
	end
	return n
end

-- the uses left on every spell card the player carries (loose or in a wand): card -> uses_remaining
local function card_uses(player)
	local out = {}
	local function look(card)
		local ic = EntityGetFirstComponentIncludingDisabled(card, "ItemComponent")
		if ic and EntityGetFirstComponentIncludingDisabled(card, "ItemActionComponent") then
			out[card] = ComponentGetValue2(ic, "uses_remaining")
		end
	end
	for _, item in ipairs(GameGetAllInventoryItems(player) or {}) do
		look(item)
		for _, child in ipairs(EntityGetAllChildren(item) or {}) do look(child) end
	end
	return out
end

-- Refill limited-use spells (bombs, rocks...) to their full uses - at every fight start and (0.3.17, user: "limited use
-- spells refresh everytime you visit the lobby between rounds") in the waiting room. 0.3.17: the game's own refill
-- (what the Spell Refresher pickup calls): it keeps Unlimited Spells' endless cards endless - ours used to put them
-- back to their normal uses at every fight start. Returns how many cards changed.
function M.refill_charges(player)
	if not putil.alive(player) then return 0 end
	local before = card_uses(player)
	GameRegenItemActionsInPlayer(player)
	local changed = 0
	for card, uses in pairs(card_uses(player)) do
		if before[card] ~= nil and before[card] ~= uses then changed = changed + 1 end
	end
	return changed
end

return M
