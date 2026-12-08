-- Damage-test statues in the waiting room (Phase 2b, user choice: one per player, Holy Mountain statue look, floating
-- damage numbers + last hit / DPS / total). Each client spawns its own statues locally (they never move or break, so
-- nothing needs syncing); every player's replayed shots hit every client's copy the same way.
-- A statue is the game's own training dummy (loaded by path) wearing a temple statue sprite (also by path).
local gui_util = dofile_once("mods/noita_kilpakentta/files/scripts/ui/gui.lua")

local M = { list = {}, floats = {} }

M.DUMMY = "data/entities/props/dummy_target.xml"
M.IMAGES = { "data/props_gfx/temple_statue_01.png", "data/props_gfx/temple_statue_02.png" }
M.HP = 400            -- internal units = 10 000 displayed; refilled below 10 % so it never breaks
M.FLOAT_FRAMES = 70
M.RESET_AFTER = 8 * 60 -- the total starts over after 8 s without hits

function M.clear()
	for _, s in ipairs(M.list) do
		if EntityGetIsAlive(s.id) then EntityKill(s.id) end
	end
	M.list, M.floats = {}, {}
end

-- spots: { {x, y}, ... } world feet positions; labels: { "name", ... }
function M.spawn(spots, labels)
	M.clear()
	for i, p in ipairs(spots) do
		local e = EntityLoad(M.DUMMY, p.x, p.y - 2)
		if e and e ~= 0 then
			EntityAddTag(e, "nk_statue")
			EntityAddTag(e, "nk_lobby")
			local spr = EntityGetFirstComponentIncludingDisabled(e, "SpriteComponent")
			if spr then
				ComponentSetValue2(spr, "image_file", M.IMAGES[((i - 1) % #M.IMAGES) + 1])
				ComponentSetValue2(spr, "offset_x", 9.5)
				ComponentSetValue2(spr, "offset_y", 31)
				EntityRefreshSprite(e, spr)
			end
			local hb = EntityGetFirstComponentIncludingDisabled(e, "HitboxComponent")
			if hb then
				ComponentSetValue2(hb, "aabb_min_x", -9)
				ComponentSetValue2(hb, "aabb_max_x", 9)
				ComponentSetValue2(hb, "aabb_min_y", -30)
				ComponentSetValue2(hb, "aabb_max_y", 0)
			end
			local dm = EntityGetFirstComponentIncludingDisabled(e, "DamageModelComponent")
			if dm then
				ComponentSetValue2(dm, "max_hp", M.HP)
				ComponentSetValue2(dm, "hp", M.HP)
			end
			table.insert(M.list, { id = e, label = labels[i] or ("Statue " .. i), last_hp = M.HP, hits = {},
				last_hit = 0, total = 0, last_frame = -99999 })
		end
	end
end

function M.count()
	return #M.list
end

-- every frame (all clients): detect hits, keep the statues alive
function M.update(now)
	for i = #M.list, 1, -1 do
		local s = M.list[i]
		local dm = EntityGetIsAlive(s.id) and EntityGetFirstComponentIncludingDisabled(s.id, "DamageModelComponent")
		if not dm then
			table.remove(M.list, i)
		else
			local hp, max_hp = ComponentGetValue2(dm, "hp"), ComponentGetValue2(dm, "max_hp")
			if hp < s.last_hp then
				local dmg = (s.last_hp - hp) * 25
				if now - s.last_frame > M.RESET_AFTER then s.total, s.hits = 0, {} end
				table.insert(s.hits, { f = now, dmg = dmg })
				s.last_hit, s.total, s.last_frame = dmg, s.total + dmg, now
				local x, y = EntityGetTransform(s.id)
				table.insert(M.floats, { text = string.format(dmg >= 10 and "%.0f" or "%.1f", dmg), f = now,
					x = x + (#M.floats % 3 - 1) * 5, y = y - 34 })
			end
			if hp < max_hp * 0.1 then
				ComponentSetValue2(dm, "hp", max_hp)
				hp = max_hp
			end
			s.last_hp = hp
			while #s.hits > 0 and now - s.hits[1].f > 180 do table.remove(s.hits, 1) end
		end
	end
	for i = #M.floats, 1, -1 do
		if now - M.floats[i].f > M.FLOAT_FRAMES then table.remove(M.floats, i) end
	end
end

-- every frame (all clients): name + readout under each statue, rising damage numbers above it
function M.draw(gui, now)
	if #M.list == 0 then return end
	for i, s in ipairs(M.list) do
		if EntityGetIsAlive(s.id) then
			local x, y = EntityGetTransform(s.id)
			local gx, gy = gui_util.world_to_gui(gui, x, y)
			local sum = 0
			for _, h in ipairs(s.hits) do sum = sum + h.dmg end
			local line1 = s.label
			local line2 = (now - s.last_frame <= M.RESET_AFTER)
				and string.format("last %.1f  dps %.1f  total %.0f", s.last_hit, sum / 3, s.total) or "shoot me"
			local w1 = GuiGetTextDimensions(gui, line1, 0.75)
			local w2 = GuiGetTextDimensions(gui, line2, 0.75)
			GuiColorSetForNextWidget(gui, 1, 0.9, 0.6, 0.9)
			GuiText(gui, gx - w1 / 2, gy + 3, line1, 0.75)
			GuiColorSetForNextWidget(gui, 0.85, 0.85, 0.85, 0.9)
			GuiText(gui, gx - w2 / 2, gy + 10, line2, 0.75)
		end
	end
	for _, fl in ipairs(M.floats) do
		local age = now - fl.f
		local gx, gy = gui_util.world_to_gui(gui, fl.x, fl.y - age * 0.35)
		local tw = GuiGetTextDimensions(gui, fl.text)
		GuiColorSetForNextWidget(gui, 1, 0.35, 0.25, math.max(0, 1 - age / M.FLOAT_FRAMES))
		GuiText(gui, gx - tw / 2, gy, fl.text)
	end
end

return M
