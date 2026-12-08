-- LuaComponent script on every sparring enemy (match/sparring.lua): records its death, so the host can tell a real
-- kill from an enemy that merely vanished. Runs in the enemy's own Lua context: talks to the mod through Globals.

function death(damage_type_bit_field, damage_message, entity_thats_responsible, drop_items)
	local id = GetUpdatedEntityID()
	GlobalsSetValue("nk_sparring_dead", GlobalsGetValue("nk_sparring_dead", ",") .. tostring(id) .. ",")
end
