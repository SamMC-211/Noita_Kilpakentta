-- The round orbs over the damage-test statues in the waiting room (0.3.5, user choice "real orbs over the statues"):
-- each match participant's orbs float in a row above their statue as real in-world orbs:
--   * the game's own sprites, read by path: the flameless orb (orb_picked.xml) when complete, the flaming orb
--     (orb.xml / orb_red.xml) while not - with our own translucent discs on top (files/ui_gfx/orbs, made by
--     tools/ui/make_orb_gfx.py): dark over the part not built yet, red over an opponent's completed orb
--   * the orb being built gets the game's rising sparks (orb_particles_base.xml, by path; red sparks for opponents)
--   * an orb completed since you last saw the row plays the game's orb moment (orb_effect.xml: sparks + the orb sound)
-- Your own blue, everyone else's red. Solo: the sparring enemies' orbs float over the free second statue spot.
-- Every client builds its own (local entities with sprites and particles only: nothing is synced); rebuilt when the
-- score, the roster or the room changes; removed while you are in a fight.
local lobby = dofile_once("mods/noita_kilpakentta/files/scripts/world/lobby.lua")
local mclient = dofile_once("mods/noita_kilpakentta/files/scripts/match/match_client.lua")
local gui_util = dofile_once("mods/noita_kilpakentta/files/scripts/ui/gui.lua")

local M = { ents = {}, key = nil, labels = {}, seen = {} }
M.SCALE = 0.6                -- of the 40x50 orb frame: the orb is ~13 px across
M.STEP = 15                  -- px between orbs (rows over neighbouring statue spots stay apart: spots 92+ px apart)
M.RISE = 40                  -- the orbs' anchor (bottom of the frame) this far above the statue's feet
M.Z = 20                     -- the vanilla orb's sprite depth; our discs sit just in front
M.TAG = "nk_lobby_orb"
M.GFX = "mods/noita_kilpakentta/files/ui_gfx/orbs/"
M.ORB = { blue = "data/items_gfx/orbs/orb.xml", red = "data/items_gfx/orbs/orb_red.xml", done = "data/items_gfx/orbs/orb_picked.xml" }
M.SPARKS = "data/entities/items/orbs/orb_particles_base.xml"
M.ORB_EFFECT = "data/entities/particles/image_emitters/orb_effect.xml"
M.CENTER_DY = 12.5           -- the circle's centre above the frame anchor, in frame px

function M.clear()
	for _, e in ipairs(M.ents) do
		if EntityGetIsAlive(e) then EntityKill(e) end
	end
	M.ents, M.key, M.labels = {}, nil, {}
end

-- a new match: nothing completed has been seen yet
function M.on_match_start()
	M.clear()
	M.seen = {}
end

local function sprite(e, file, z, png)
	EntityAddComponent2(e, "SpriteComponent", {
		image_file = file, z_index = z, alpha = 1,
		offset_x = png and 20 or 0, offset_y = png and 48 or 0,     -- xml sprites carry the vanilla offsets themselves
		has_special_scale = true, special_scale_x = M.SCALE, special_scale_y = M.SCALE,
	})
end

-- the dark disc for `built` of `n` pieces (masks exist for 2-6 pieces since 0.3.18; other counts use the nearest
-- quarter)
local function mask_file(built, n)
	if built <= 0 then return M.GFX .. "mask_0_1.png" end
	if n < 2 or n > 6 then
		local k = math.max(1, math.min(3, math.floor(built / n * 4 + 0.5)))
		return M.GFX .. string.format("mask_%d_4.png", k)
	end
	return M.GFX .. string.format("mask_%d_%d.png", built, n)
end

local function spawn_orb(x, y, colour, built, n, sparks)
	local e = EntityCreateNew("nk_lobby_orb")
	EntitySetTransform(e, x, y)
	EntityAddTag(e, M.TAG)
	if built >= n then
		sprite(e, M.ORB.done, M.Z, false)
		if colour == "red" then sprite(e, M.GFX .. "tint_red.png", M.Z - 0.5, true) end
	else
		sprite(e, M.ORB[colour] or M.ORB.blue, M.Z, false)
		sprite(e, mask_file(built, n), M.Z - 0.5, true)
	end
	table.insert(M.ents, e)
	if sparks then
		local s = EntityLoad(M.SPARKS, x, y - M.CENTER_DY * M.SCALE)
		if s and s ~= 0 then
			EntityAddTag(s, M.TAG)
			local pe = EntityGetFirstComponentIncludingDisabled(s, "ParticleEmitterComponent")
			if pe then
				ComponentSetValue2(pe, "area_circle_radius", 0, 11 * M.SCALE)
				if colour == "red" then ComponentSetValue2(pe, "emitted_material_name", "spark_red") end
			end
			table.insert(M.ents, s)
		end
	end
end

local function make_key(app, snap)
	local parts = { tostring(app.net.my_peer_id()), table.concat(app.net.roster(), ","), tostring(snap.rounds_to_win),
		tostring(snap.points_to_win) }
	for _, p in ipairs(snap.participants or {}) do
		table.insert(parts, tostring(p) .. "=" .. tostring((snap.rounds or {})[p]) .. "/" .. tostring((snap.points or {})[p]))
	end
	return table.concat(parts, "|")
end

function M.rebuild(app, snap)
	M.clear()
	local me = app.net.my_peer_id()
	local slot_of = {}
	local roster = app.net.roster()
	for i, p in ipairs(roster) do slot_of[p] = i end
	local free = #roster + 1
	local need = math.max(1, snap.rounds_to_win or 5)
	local n = math.max(1, snap.points_to_win or 4)
	for _, p in ipairs(snap.participants or {}) do
		local slot = slot_of[p]
		if not slot and p == "sparring" then slot, free = free, free + 1 end
		local sx, sy
		if slot then sx, sy = lobby.statue_spot(slot) end
		if sx then
			local colour = (p == me) and "blue" or "red"
			local rounds = (snap.rounds or {})[p] or 0
			local points = (snap.points or {})[p] or 0
			local y = sy - M.RISE
			for k = 1, need do
				local x = sx + (k - (need + 1) / 2) * M.STEP
				local built = (k <= rounds) and n or ((k == rounds + 1) and points or 0)
				spawn_orb(x, y, colour, built, n, k == rounds + 1)
				-- completed since this row was last seen: the game's own orb moment
				if k <= rounds and M.seen[p] ~= nil and k > M.seen[p] then
					local fx = EntityLoad(M.ORB_EFFECT, x, y - M.CENTER_DY * M.SCALE)
					if fx and fx ~= 0 then EntityAddTag(fx, M.TAG) end
				end
			end
			M.seen[p] = rounds
			if p == "sparring" then table.insert(M.labels, { x = sx, y = sy, text = "Sparring" }) end
		end
	end
end

-- every frame, every client. in_fight: the local player is in a fight (the rows only exist in the waiting room)
function M.update(app, now, in_fight)
	local snap = mclient.match
	if in_fight or not snap or not snap.participants or not lobby.ready then
		if #M.ents > 0 then M.clear() end
		return
	end
	if M.key and now % 15 ~= 0 then return end
	local key = make_key(app, snap)
	if key == M.key and M.ents[1] and EntityGetIsAlive(M.ents[1]) then return end
	M.rebuild(app, snap)
	M.key = key
end

-- the name under an orb row that has no statue (solo: the sparring enemies)
function M.draw(gui)
	for _, l in ipairs(M.labels) do
		local gx, gy = gui_util.world_to_gui(gui, l.x, l.y)
		local tw = GuiGetTextDimensions(gui, l.text, 0.75)
		GuiColorSetForNextWidget(gui, 1, 0.62, 0.62, 0.9)
		GuiText(gui, gx - tw / 2, gy + 3, l.text, 0.75)
	end
end

return M
