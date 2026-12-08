-- The game's own background picture in part of an arena's back wall (CR-047, 0.3.15): Flooding Grounds' mine shows
-- the Mines' own cave wall (data/weather_gfx/background_coalmine.png) while the jungle around it keeps the jungle
-- backdrop. The arena tool writes back_fill.lua next to such an arena's arena.lua: which pixels of which back-wall
-- tile get the picture. At mod start init.lua calls apply_all (the ModImage API only works during mod init): the
-- picture is read from the player's own game files and written into our tiles in memory - nothing from the game is
-- copied into the mod. If anything fails, our procedural back wall (dark slate rock) stays and the log says why.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")

local M = {}
M.DIR = "mods/noita_kilpakentta/files/arenas/"

-- arena id -> { pixels = n, tiles = n } or { error = "why" } (the dev panel's Info tab shows them)
M.results = {}

-- warnings go to the console only: this runs during mod init, where GamePrint (log.warn in dev mode) has no game yet
local function warn(msg, ...)
	print("[noita_kilpakentta] WARNING: " .. string.format(msg, ...))
end

-- Paints one arena's back fill (the table back_fill.lua returns). Returns pixels painted and tiles touched, or nil
-- and the reason.
function M.apply(bf)
	if type(ModImageMakeEditable) ~= "function" then return nil, "this Noita has no ModImage API" end
	local src, sw, sh = ModImageMakeEditable(bf.file, 0, 0)
	if (src or 0) == 0 or (sw or 0) <= 0 or (sh or 0) <= 0 then
		return nil, "could not open " .. tostring(bf.file)
	end
	local painted, touched = 0, 0
	for _, t in ipairs(bf.tiles or {}) do
		local dst, dw, dh = ModImageMakeEditable(t.file, 0, 0)
		if (dst or 0) ~= 0 and (dw or 0) > 0 and (dh or 0) > 0 then
			touched = touched + 1
			local s, ox, oy = t.spans, t.x, t.y
			for i = 1, #s - 2, 3 do
				local y, x0, x1 = s[i], s[i + 1], s[i + 2]
				if y < dh then
					if x1 >= dw then x1 = dw - 1 end
					local v = (oy + y) % sh
					for x = x0, x1 do
						ModImageSetPixel(dst, x, y, ModImageGetPixel(src, (ox + x) % sw, v))
					end
					painted = painted + (x1 - x0 + 1)
				end
			end
		else
			warn("back wall: could not open %s for painting", tostring(t.file))
		end
	end
	return painted, touched
end

-- init.lua: every arena in index.lua that has a back_fill.lua.
function M.apply_all()
	local ok, ids = pcall(dofile_once, M.DIR .. "index.lua")
	if not ok or type(ids) ~= "table" then
		warn("back wall: no arena index (%s)", tostring(ids))
		return
	end
	for _, id in ipairs(ids) do
		local path = M.DIR .. id .. "/back_fill.lua"
		if ModDoesFileExist and ModDoesFileExist(path) then
			local ok2, bf = pcall(dofile_once, path)
			if ok2 and type(bf) == "table" then
				local ok3, n, info = pcall(M.apply, bf)
				if ok3 and n then
					M.results[id] = { pixels = n, tiles = info }
					log.info("back wall: %s - %d px of %s painted into %d tiles", id, n, tostring(bf.file), info)
				else
					local why = ok3 and info or n
					M.results[id] = { error = tostring(why) }
					warn("back wall: %s keeps its own back wall - %s", id, tostring(why))
				end
			else
				M.results[id] = { error = tostring(bf) }
				warn("back wall: %s - %s is unreadable (%s)", id, path, tostring(bf))
			end
		end
	end
end

-- dev panel (Info tab): one line per arena with a back fill
function M.status_lines()
	local out = {}
	for id, r in pairs(M.results) do
		if r.error then
			table.insert(out, string.format("Back wall %s: own wall only - %s", id, r.error))
		else
			table.insert(out, string.format("Back wall %s: game picture painted in (%d px, %d tiles)", id, r.pixels, r.tiles))
		end
	end
	return out
end

return M
