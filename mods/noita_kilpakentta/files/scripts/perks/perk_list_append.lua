-- Appended to data/scripts/perks/perk_list.lua (init.lua, ModLuaFileAppend): the mod's own perks join the game's list
-- (0.3.20, perks/custom_perk_defs.lua). Runs in whatever Lua context loads the perk list - the game's perk pickup,
-- Entangled Worlds' perk sync, the mod - so it only builds plain perk entries.
--   * not_in_default_perk_pool: the game never spawns them on its own; the draft offers them (progression/offers.lua).
--   * func runs on the player who picks the perk AND (Entangled Worlds) on every game's copy of him. What it does here
--     is harmless on a copy; the real behaviour is in perks/custom_perks.lua.
local defs = dofile_once("mods/noita_kilpakentta/files/scripts/perks/custom_perk_defs.lua")

local function platforming(entity)
	return EntityGetFirstComponentIncludingDisabled(entity, "CharacterPlatformingComponent")
end

local function set_drag(entity, values)
	local pc = platforming(entity)
	if not pc then return end
	for k, v in pairs(values) do ComponentSetValue2(pc, k, v) end
end

local function set_breathing(entity, needs_air)
	for _, dm in ipairs(EntityGetComponentIncludingDisabled(entity, "DamageModelComponent") or {}) do
		ComponentSetValue2(dm, "air_needed", needs_air)
	end
end

-- 0.3.29 Acid Reflux (perks/reflux.lua): its holder takes no damage from acid - the player's own numbers
-- (data/entities/player_base.xml materials_how_much_damage) come back when the perk is taken away
local ACID_DAMAGE = { acid = 0.005, ice_acid_static = 0.001, ice_acid_glass = 0.001 }
local function set_acid_damage(entity, immune)
	for material, normal in pairs(ACID_DAMAGE) do
		EntitySetDamageFromMaterial(entity, material, immune and 0 or normal)
	end
end

local FUNCS = {
	-- Child of the Deep: never drowns, swims about twice as fast (custom_perks.lua pushes on top of that in water)
	NK_REFLUX = {
		func = function(entity_perk_item, entity_who_picked, item_name) set_acid_damage(entity_who_picked, true) end,
		func_remove = function(entity_who_picked) set_acid_damage(entity_who_picked, false) end,
	},
	NK_AQUATIC = {
		func = function(entity_perk_item, entity_who_picked, item_name)
			set_breathing(entity_who_picked, false)
			set_drag(entity_who_picked, defs.AQUATIC_DRAG)
		end,
		func_remove = function(entity_who_picked)
			set_breathing(entity_who_picked, true)
			set_drag(entity_who_picked, defs.VANILLA_DRAG)
		end,
	},
}

for _, d in ipairs(defs.LIST) do
	if perk_list and not get_perk_with_id(perk_list, d.id) then
		local f = FUNCS[d.id] or {}
		table.insert(perk_list, {
			id = d.id,
			ui_name = d.name,
			ui_description = d.desc,
			ui_icon = d.icon,
			perk_icon = d.icon,
			stackable = STACKABLE_NO,
			not_in_default_perk_pool = true,
			usable_by_enemies = false,
			func = f.func or function(entity_perk_item, entity_who_picked, item_name) end,
			func_remove = f.func_remove,
		})
	end
end
