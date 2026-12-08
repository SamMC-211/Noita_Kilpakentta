-- Out-of-bounds + sudden-death zone (GAME_DESIGN.md §7.3; decided 2026-12-02: shrinking zone).
--   * always: being outside the arena rectangle (+8 px) hurts - backstop for anything that escapes the walls
--   * sudden death: after fight_time_limit the safe rectangle shrinks to the arena centre over
--     sudden_death_close_time; outside it damage grows with distance (zone_dps HP/s at the edge, +zone_dps per 32 px)
-- Each client damages only its OWN player (EW local health). The edge is drawn on screen during sudden death.
local gui_util = dofile_once("mods/noita_kilpakentta/files/scripts/ui/gui.lua")

local M = {}
M.MIN_SIZE = 48
M.MARGIN = 8

-- fight: { ox, oy, arena, live_frame, sd_start, sd_end }
function M.rect(fight, now)
	local a = fight.arena
	local x1, y1, x2, y2 = fight.ox, fight.oy, fight.ox + a.width, fight.oy + a.height
	if a.play then    -- generated arenas: the playable inside, not the solid border around it
		x1, y1 = fight.ox + a.play.x, fight.oy + a.play.y
		x2, y2 = x1 + a.play.w, y1 + a.play.h
	end
	if not fight.sd_start or now < fight.sd_start then return x1, y1, x2, y2, 0 end
	local p = math.min(1, (now - fight.sd_start) / math.max(1, fight.sd_end - fight.sd_start))
	local cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
	local hw = (x2 - x1) / 2 * (1 - p) + M.MIN_SIZE / 2 * p
	local hh = (y2 - y1) / 2 * (1 - p) + M.MIN_SIZE / 2 * p
	return cx - hw, cy - hh, cx + hw, cy + hh, p
end

function M.distance_outside(x, y, x1, y1, x2, y2)
	local dx = math.max(x1 - x, 0, x - x2)
	local dy = math.max(y1 - y, 0, y - y2)
	return math.max(dx, dy)
end

-- call every frame while the fight is live and the local player is not eliminated
function M.update(player, fight, now, zone_dps)
	if now % 10 ~= 0 then return end
	local x, y = EntityGetTransform(player)
	local x1, y1, x2, y2, p = M.rect(fight, now)
	local m = (p > 0) and 0 or M.MARGIN
	local d = M.distance_outside(x, y, x1 - m, y1 - m, x2 + m, y2 + m)
	if d <= 0 then return end
	local dps = (zone_dps or 15) * (1 + d / 32)        -- displayed HP per second
	EntityInflictDamage(player, dps / 6 / 25, "DAMAGE_CURSE", "Arena zone", "NONE", 0, 0, 0)
end

function M.draw(gui, fight, now)
	local x1, y1, x2, y2, p = M.rect(fight, now)
	if p <= 0 then return end
	local gx1, gy1 = gui_util.world_to_gui(gui, x1, y1)
	local gx2, gy2 = gui_util.world_to_gui(gui, x2, y2)
	local pulse = 0.55 + 0.35 * math.abs(math.sin(now / 12))
	gui_util.rect_outline(gui, 900, gx1, gy1, gx2, gy2, 1, 0.15, 0.15, pulse)
end

return M
