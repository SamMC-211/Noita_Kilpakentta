-- Places ("stamps") arenas into the world, cleans the area, adds lamps and decoration, converts spawn points to world
-- positions. The material PNG paints EVERY pixel (explicit air included), so stamping over an old copy resets the
-- terrain - except in wild arenas, whose PNG is mostly #000000 = "keep the terrain the game generated there".
--
-- Placement:
--   designed arenas live in "sky slots" high above the forest (y ~ -3400), where the vanilla biome map is open sky.
--     "rotate" uses a fresh slot each fight (4 slots, 1600 px apart); "restamp" always uses slot 1.
--   wild arenas (kind = "wild") are frames stamped around real generated terrain at one of their `sites` (world
--     centres inside one biome, found by tools/arena/world_sites.py), or around the player (dev "here" button).
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local world_mode = dofile_once("mods/noita_kilpakentta/files/scripts/world/world_mode.lua")

local M = {}

-- Spawn points are the feet pixel (directly above the floor). The player's collision box spans y -4.5..+2.1
-- around the entity origin, so put the origin a few pixels above the feet and let gravity settle it.
M.SPAWN_Y_OFFSET = -3
M.SLOT_TOP_Y = -3400
-- 2048 px apart (0.3.6): an XL arena with its solid border is 1848 px wide (1272 + 2 x 288), so neighbouring slots
-- never overlap. 0.3.10: only "restamp" (dev: test the terrain reset) still uses slot 1.
M.SLOT_CENTER_XS = { -3072, -1024, 1024, 3072 }
-- 0.3.10 (second multiplayer session: "the arenas look normal at first, then quickly switch back to the destroyed
-- arena"): Entangled Worlds keeps a copy of every chunk a player has been near and writes it over everyone's world
-- (its system/world_sync: every game sends the chunks around its player, the proxy relays them). An arena stamped
-- where an earlier fight was got that fight's wreckage painted back over it a few frames later. So every fight gets a
-- spot of the empty void nobody has fought in yet: a grid of spots clear of the waiting room (x +-1024, y -564..466),
-- the strip the world check looks at (y 552..728) and the wild zones (y 2048..3072), and away from the old sky slots
-- (y -3400..-2328). The host walks the grid in order and remembers where it got to (Mod setting next_spot), so a
-- restarted game doesn't go back to spots the Entangled Worlds lobby still remembers.
-- Centres x -15360..15360, 2560 apart (an XL arena + border is 1848 wide); tops y 1536 apart (1072 high). The sky rows
-- come first (open sky above, like the old slots); then the void under the wild zones.
M.SPOTS = {}
do
	local rows = { -6656, -5120, -3584, 4096, 5632, 7168, 8704, 10240, 11776, 13312, 14848 }
	for _, top in ipairs(rows) do
		for c = 0, 12 do
			local cx = -15360 + c * 2560
			-- next to the old sky slots (y -3400..-2328, x -3996..3996) an EW lobby may still remember old terrain
			if not (top == -3584 and math.abs(cx) < 4200) then table.insert(M.SPOTS, { cx = cx, top = top }) end
		end
	end
end
M.LIGHT_FILE = "mods/noita_kilpakentta/files/entities/nk_arena_light.xml"
M.CLEANUP_TAGS = { "projectile", "enemy", "item_pickup", "item_physics", "prop", "nk_arena_light", "nk_dummy",
	"nk_sparring", "nk_dev_enemy", "nk_decor", "nk_prop" }
-- wild arenas keep the game's props (lanterns, carts, barrels...) - only creatures, loot and our own things go
M.WILD_CLEANUP_TAGS = { "projectile", "enemy", "item_pickup", "item_physics", "chest", "nk_arena_light", "nk_dummy",
	"nk_sparring", "nk_dev_enemy", "nk_decor", "nk_prop" }

function M.is_wild(arena)
	return arena ~= nil and arena.kind == "wild"
end

local function load_scene(materials, background, x, y, arena)
	LoadPixelScene(
		materials,
		arena.colors_file or "",
		x, y,
		background or "",
		true,                        -- skip_biome_checks: corners may span biomes
		not arena.edge_textures,     -- skip_edge_textures: natural arenas let the game draw its material edges
		{},                          -- color_to_material_table
		50,                          -- background_z_index
		true                         -- load_even_if_duplicate: required to re-stamp at the same spot
	)
end

-- The playable inside of the arena (generated arenas are wrapped in a thick solid border; arena.play says where).
function M.play_rect(arena, ox, oy)
	local p = arena.play
	if p then return ox + p.x, oy + p.y, ox + p.x + p.w, oy + p.y + p.h end
	return ox, oy, ox + arena.width, oy + arena.height
end

-- Background sprites from earlier stamps at this spot (old back walls) would pile up: remove them first. Wild arenas
-- skip this - the background sprites there belong to the game's own structures.
function M.clear_backgrounds(arena, ox, oy)
	if M.is_wild(arena) then return end
	RemovePixelSceneBackgroundSprites(ox, oy, ox + arena.width, oy + arena.height)
end

-- The game's own biome background (arena.backdrop = { file, w, h }, e.g. data/weather_gfx/background_coalmine.png),
-- tiled behind the playable area. Loaded from the player's game files by path; nothing is copied into the mod.
function M.place_backdrop(arena, ox, oy)
	local bd = arena.backdrop
	if not bd or M.is_wild(arena) then return 0 end
	local x1, y1, x2, y2 = M.play_rect(arena, ox, oy)
	local n = 0
	for y = y1, y2 - 1, bd.h do
		for x = x1, x2 - 1, bd.w do
			LoadBackgroundSprite(bd.file, x, y, 60, false)
			n = n + 1
		end
	end
	return n
end

-- 0.3.20 (user 2026-12-07: "Add pools of water to more maps (do this retroactively without regenerating any of the
-- maps if possible, some small pools to be able to put out fires would be nicer for players)"): small water pools,
-- stamped over the arena right after it (files/arenas/<id>/pools.lua + pools/*.png, tools/arena/add_pools.py). Each
-- is a little pixel scene - water where the pool is, "keep what is there" everywhere else - so the arena's own files
-- stay as they are.
local pools_cache = {}
function M.pools_of(arena)
	local v = pools_cache[arena.id]
	if v == nil then
		v = false
		local path = "mods/noita_kilpakentta/files/arenas/" .. arena.id .. "/pools.lua"
		if ModDoesFileExist and ModDoesFileExist(path) then
			local ok, data = pcall(dofile_once, path)
			if ok and type(data) == "table" then v = data end
		end
		pools_cache[arena.id] = v
	end
	return v or nil
end

function M.stamp_pools(arena, origin_x, origin_y)
	local list = M.pools_of(arena)
	if not list then return 0 end
	for _, p in ipairs(list) do load_scene(p.file, "", origin_x + p.x, origin_y + p.y, arena) end
	return #list
end

-- 0.3.10: the terrain only - the clean-up stamps during the countdown (match/fight_client.lua). Back walls and the
-- backdrop are sprites Entangled Worlds doesn't overwrite; loading them again would only pile them up.
function M.restamp_terrain(arena, origin_x, origin_y)
	if arena.tiles and #arena.tiles > 0 then
		for _, t in ipairs(arena.tiles) do load_scene(t.materials, "", origin_x + t.x, origin_y + t.y, arena) end
	else
		load_scene(arena.materials_file, "", origin_x, origin_y, arena)
	end
	M.stamp_pools(arena, origin_x, origin_y)          -- 0.3.20
end

function M.stamp(arena, origin_x, origin_y)
	M.clear_backgrounds(arena, origin_x, origin_y)
	if arena.tiles and #arena.tiles > 0 then
		-- pieces of <= 512 px (one big scene logs "IMPL_AddUpdateAABB() - trying to add a huge area")
		for _, t in ipairs(arena.tiles) do
			load_scene(t.materials, t.background, origin_x + t.x, origin_y + t.y, arena)
		end
	else
		load_scene(arena.materials_file, arena.background_file, origin_x, origin_y, arena)
	end
	M.stamp_pools(arena, origin_x, origin_y)          -- 0.3.20: small water pools over it
	M.place_backdrop(arena, origin_x, origin_y)
end

-- host: the next spot of the grid nobody has fought in (walks it in order; the place it got to survives restarts)
function M.next_spot()
	local total = #M.SPOTS
	local k = tonumber(ModSettingGet("noita_kilpakentta.next_spot"))
	if not k then
		SetRandomSeed(GameGetFrameNum() + 4021, 977)
		k = Random(0, total - 1)
	end
	k = math.floor(k) % total
	ModSettingSet("noita_kilpakentta.next_spot", (k + 1) % total)
	return k, total
end

-- Top-left world origin for fight number n (host; everyone else gets it in fight_start). "rotate" (the default): a
-- fresh spot every fight (0.3.10, see M.SPOTS); "restamp": always slot 1. Wild arenas: origin_for picks a site.
function M.slot_origin(n, arena, placement)
	if placement == "restamp" then
		return M.SLOT_CENTER_XS[1] - math.floor(arena.width / 2), M.SLOT_TOP_Y
	end
	local k, total = M.next_spot()
	local s = M.SPOTS[k + 1]
	log.info("host: fight %s gets fresh spot %d/%d at x %d, y %d", tostring(n), k + 1, total, s.cx, s.top)
	return s.cx - math.floor(arena.width / 2), s.top
end

-- A wild arena's sites in THIS run's world: the real-biome zones near the lobby (arena world) or biome areas of the
-- vanilla world (normal world). Empty = the arena can't be used here.
function M.sites_for(arena)
	if world_mode.is_arena() then return arena.void_sites or {} end
	return arena.sites or {}
end

-- Wild arenas: choose one of the arena's sites, avoiding the ones used most recently (their terrain is dug up).
-- used = { [site_index] = fight_number } kept by the caller.
function M.pick_site(arena, n, used)
	local sites = M.sites_for(arena)
	if #sites == 0 then return nil end
	SetRandomSeed(GameGetFrameNum() + n * 977, n * 31 + #sites)
	local best, best_age = nil, -1
	for _ = 1, 8 do
		local i = Random(1, #sites)
		local age = used[i] and (n - used[i]) or 100000
		if age > best_age then best, best_age = i, age end
	end
	used[best] = n
	return best, sites[best]
end

function M.origin_for(n, arena, placement, used_sites, here)
	if M.is_wild(arena) then
		local cx, cy, site_i = nil, nil, nil
		if here then
			cx, cy = here[1], here[2]
		else
			local i, site = M.pick_site(arena, n, used_sites or {})
			if site then cx, cy, site_i = site.x, site.y, i end
		end
		if cx then
			return math.floor(cx - arena.width / 2), math.floor(cy - arena.height / 2), site_i, cx, cy
		end
		log.warn("wild arena '%s' has no sites - using a sky slot", arena.id)
	end
	local ox, oy = M.slot_origin(n, arena, placement)
	return ox, oy, nil
end

function M.rect(arena, ox, oy)
	return ox, oy, ox + arena.width, oy + arena.height
end

-- index wraps around when there are more players than spawn points
function M.spawn_world_pos(arena, origin_x, origin_y, index)
	local s = arena.spawns[((index - 1) % #arena.spawns) + 1]
	return origin_x + s.x, origin_y + s.y + M.SPAWN_Y_OFFSET
end

-- Where eliminated players wait: the arena's spectator gallery (wild arenas) or on top of the roof, centred.
function M.spectator_pos(arena, ox, oy)
	if arena.spectator then
		return ox + arena.spectator.x, oy + arena.spectator.y + M.SPAWN_Y_OFFSET
	end
	return ox + math.floor(arena.width / 2), oy - 6
end

-- True once the ground around a point (the local player's spawn) has streamed in; without a point, the play area.
-- Noita keeps only about 12 chunks of 512 px loaded (STREAMING_CHUNK_TARGET), centred on the camera: a whole padded
-- arena (up to 1424 x 832 px) is never loaded at once while you stand at your spawn, and waiting for that held every
-- fight start for the full safety timeout.
M.READY_RX, M.READY_UP, M.READY_DOWN = 256, 160, 64
function M.is_ready(arena, origin_x, origin_y, near_x, near_y)
	if near_x then
		return DoesWorldExistAt(near_x - M.READY_RX, near_y - M.READY_UP, near_x + M.READY_RX, near_y + M.READY_DOWN)
	end
	local x1, y1, x2, y2 = M.play_rect(arena, origin_x, origin_y)
	return DoesWorldExistAt(x1, y1, x2, y2)
end

-- there is floor (or liquid) under a spot within `depth` px - i.e. the arena's pixels really are there; a loaded
-- chunk can still be empty for a moment while its pixel scene goes in
function M.ground_under(x, y, depth)
	return RaytraceSurfacesAndLiquiform(x, y, x, y + (depth or 40)) == true
end

-- the world around one spot exists (for things that need the ground under them)
function M.spot_loaded(x, y, r)
	r = r or 24
	return DoesWorldExistAt(x - r, y - r, x + r, y + r)
end

-- Kill loose stuff (projectiles, enemies, items, our lamps/dummies/decor; props too in designed arenas).
function M.cleanup(arena, ox, oy, extra_tags)
	local tags = M.is_wild(arena) and M.WILD_CLEANUP_TAGS or M.CLEANUP_TAGS
	if extra_tags then
		local merged = {}
		for _, t in ipairs(tags) do table.insert(merged, t) end
		for _, t in ipairs(extra_tags) do table.insert(merged, t) end
		tags = merged
	end
	return putil.kill_in_rect(ox, oy, ox + arena.width, oy + arena.height, tags)
end

-- Loose things only (creatures, loot, projectiles) - keeps our lamps, decor and sparring enemies. Used once the area
-- has streamed in and again at FIGHT!.
M.LOOSE_TAGS = { "projectile", "enemy", "item_pickup", "item_physics" }
M.KEEP_TAGS = { "nk_sparring", "nk_prop", "nk_decor", "nk_turret", "nk_saw", "nk_seamine" }

-- the arena's turret files (match/turrets.lua): spared by file too. Since 0.3.12 every game has its own copy, tagged
-- nk_turret; the file check stays for a copy from a game on an older build (EW's copy then lacked our tag)
local function turret_files(arena)
	if not arena.turrets or #arena.turrets == 0 then return nil end
	local set = {}
	for _, t in ipairs(arena.turrets) do set[t.file] = true end
	return set
end

function M.cleanup_loose(arena, ox, oy)
	local tags = M.LOOSE_TAGS
	if M.is_wild(arena) then tags = { "projectile", "enemy", "item_pickup", "item_physics", "chest" } end
	return putil.kill_in_rect(ox, oy, ox + arena.width, oy + arena.height, tags, M.KEEP_TAGS, turret_files(arena))
end

-- During a live fight in a wild arena (host, every couple of seconds): creatures the biome keeps producing.
-- Sparring enemies (and turrets) are ours and stay.
function M.cleanup_creatures(arena, ox, oy)
	return putil.kill_in_rect(ox, oy, ox + arena.width, oy + arena.height, { "enemy" }, { "nk_sparring", "nk_turret" },
		turret_files(arena))
end

-- Warm lamps inside the arena (lighting mode "no_fog": roofs and caves block sky light). Generated arenas list
-- positions in open air (arena.lights, from tools/arena); older ones fall back to a grid.
function M.place_lights(arena, ox, oy)
	local placed = 0
	if arena.lights and #arena.lights > 0 then
		for _, l in ipairs(arena.lights) do
			local e = EntityLoad(M.LIGHT_FILE, ox + l.x, oy + l.y)
			if e and e ~= 0 then placed = placed + 1 end
		end
		log.debug("placed %s arena lamps", placed)
		return placed
	end
	local step = 220
	local nx = math.max(1, math.floor((arena.width - 40) / step))
	local ny = math.max(1, math.floor((arena.height - 40) / step))
	local gx = arena.width / nx
	local gy = arena.height / ny
	for ix = 0, nx - 1 do
		for iy = 0, ny - 1 do
			local e = EntityLoad(M.LIGHT_FILE, ox + gx * (ix + 0.5), oy + gy * (iy + 0.5))
			if e and e ~= 0 then placed = placed + 1 end
		end
	end
	log.debug("placed %s arena lamps", placed)
	return placed
end

-- Entities that need the ground under them, placed spot by spot as the world streams in:
--   decor  - cosmetic vanilla entities listed by the arena (hanging vines...); they attach to the nearest surface
--            when created. Every client places its own.
--   props  - physics props (explosive boxes, propane tanks, barrels, sea mines...). HOST ONLY: Entangled Worlds syncs
--            exactly these vanilla props to the other players (clients spawning their own copies would double them).
-- Loaded by path - nothing is copied from the game. pending_placements() returns the work list; place_loaded() places
-- whatever has streamed in and returns the rest (call it every frame until the list is empty).
function M.pending_placements(arena, with_props)
	local list = {}
	for _, d in ipairs(arena.decor or {}) do table.insert(list, { file = d.file, x = d.x, y = d.y, tag = "nk_decor" }) end
	if with_props then
		for _, q in ipairs(arena.props or {}) do table.insert(list, { file = q.file, x = q.x, y = q.y, tag = "nk_prop" }) end
	end
	return list
end

function M.place_loaded(list, ox, oy, force)
	local left = {}
	for _, q in ipairs(list) do
		local x, y = ox + q.x, oy + q.y
		if force or M.spot_loaded(x, y) then
			local e = EntityLoad(q.file, x, y)
			if e and e ~= 0 then EntityAddTag(e, q.tag) end
		else
			table.insert(left, q)
		end
	end
	return left
end

return M
