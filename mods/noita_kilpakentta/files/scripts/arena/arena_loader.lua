-- Places ("stamps") an arena pixel scene into the world and converts spawn points to world positions.
-- The material PNG paints EVERY pixel (explicit air included), so stamping over an old copy resets the terrain.
-- Which world coordinates real matches use is decided by IMPLEMENTATION_PLAN spike S3 (fresh copy per fight vs
-- re-stamp in place); this module only does the stamping.
local M = {}

-- Spawn points are the feet pixel (directly above the floor). The player's collision box spans y -4.5..+2.1
-- around the entity origin, so put the origin a few pixels above the feet and let gravity settle it.
M.SPAWN_Y_OFFSET = -3

function M.stamp(arena, origin_x, origin_y)
	LoadPixelScene(
		arena.materials_file,
		arena.colors_file or "",
		origin_x, origin_y,
		arena.background_file or "",
		true,   -- skip_biome_checks: corners may span biomes
		true,   -- skip_edge_textures: no decorative edges on our hard walls
		{},     -- color_to_material_table
		50,     -- background_z_index
		true    -- load_even_if_duplicate: required to re-stamp at the same spot
	)
end

-- index wraps around when there are more players than spawn points
function M.spawn_world_pos(arena, origin_x, origin_y, index)
	local s = arena.spawns[((index - 1) % #arena.spawns) + 1]
	return origin_x + s.x, origin_y + s.y + M.SPAWN_Y_OFFSET
end

-- true once the arena's rectangle is streamed in and no pixel scene is still loading there
function M.is_ready(arena, origin_x, origin_y)
	return DoesWorldExistAt(origin_x, origin_y, origin_x + arena.width, origin_y + arena.height)
end

return M
