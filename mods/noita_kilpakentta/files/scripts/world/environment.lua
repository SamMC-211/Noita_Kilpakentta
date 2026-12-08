-- Time of day + sky + visibility (Mod Settings -> Developer -> Time of day / Clear sky / Arena brightness / All
-- sight). Runs every frame on every client, so everyone sees the same sky without any networking.
-- 0.3.17 (core/access.lua): these are the HOST's in a multiplayer game. The host's state message carries its look
-- (M.look(), match/sync.lua) and a guest's game uses that - a guest's own settings don't count (All sight would let him
-- see in the dark). Before the host's first word a guest gets the defaults.
--
-- WorldStateComponent.time is the time of day in [0, 1]; time_dt multiplies how fast it advances (0 = frozen).
-- The values below come from the brightness of the sky colour table (data/weather_gfx/weather_colors.bmp, one column
-- per time of day): brightest around 0.2-0.35, darkest 0.65-0.9.
local M = {
	frozen = false,
	guest = false,            -- set by core/access.lua: the host's look applies
	host = nil,               -- the host's look (sync.on_state): { sight, light, time, clear, lighting }
	shader_lighting = nil,    -- Arena lighting this game's shader was patched with at start-up (init.lua)
}

M.TIMES = { morning = 0.05, noon = 0.27, evening = 0.57, night = 0.75 }
M.ORDER = { "noon", "morning", "evening", "night", "vanilla" }
M.DEFAULT_LOOK = { sight = false, light = 50, time = "noon", clear = true }

local function world_state()
	local ws = GameGetWorldStateEntity()
	if not ws or ws == 0 then return nil end
	return EntityGetFirstComponent(ws, "WorldStateComponent")
end

-- a guest: the host's look (or the defaults until it has arrived); nil = this game's own settings
local function guest_look()
	if not M.guest then return nil end
	return M.host or M.DEFAULT_LOOK
end

function M.mode()
	local g = guest_look()
	if g then return g.time or "noon" end
	return ModSettingGet("noita_kilpakentta.time_of_day") or "noon"
end

-- next mode in M.ORDER (dev panel button)
function M.cycle()
	local cur, nxt = M.mode(), M.ORDER[1]
	for i, m in ipairs(M.ORDER) do
		if m == cur then nxt = M.ORDER[(i % #M.ORDER) + 1] end
	end
	ModSettingSet("noita_kilpakentta.time_of_day", nxt)
	return nxt
end

-- Visibility. init.lua adds a uniform `nk_light` to the final shader; its x is the minimum light level everywhere
-- (0 = Noita lighting only, 1 = fully bright). "All sight" forces 1. Changes apply instantly.
function M.all_sight()
	local g = guest_look()
	if g then return g.sight == true end
	return ModSettingGet("noita_kilpakentta.all_sight") == true
end

function M.toggle_all_sight()
	ModSettingSet("noita_kilpakentta.all_sight", not M.all_sight())
end

-- percent 0..100
function M.brightness()
	local g = guest_look()
	local v = g and g.light or ModSettingGet("noita_kilpakentta.min_brightness")
	return math.max(0, math.min(100, tonumber(v) or 50))
end

function M.step_brightness(delta)
	ModSettingSet("noita_kilpakentta.min_brightness", math.max(0, math.min(100, M.brightness() + delta)))
end

function M.light_floor()
	if M.all_sight() then return 1.0 end
	return M.brightness() / 100
end

local function clear_sky()
	local g = guest_look()
	if g then return g.clear ~= false end
	return ModSettingGet("noita_kilpakentta.clear_weather") ~= false
end

-- this game's look, as the host sends it to everyone (match/sync.lua host_tick)
function M.look()
	return { sight = M.all_sight(), light = M.brightness(), time = M.mode(), clear = clear_sky(),
		lighting = M.shader_lighting or "no_fog" }
end

-- the host's state message (every game; only a guest uses it)
function M.set_host_look(look)
	if type(look) == "table" then M.host = look end
end

function M.update()
	GameSetPostFxParameter("nk_light", M.light_floor(), 0, 0, 0)
	local c = world_state()
	if not c then return end
	local t = M.TIMES[M.mode()]
	if t then
		ComponentSetValue2(c, "time", t)
		ComponentSetValue2(c, "time_dt", 0)
		M.frozen = true
	elseif M.frozen then
		ComponentSetValue2(c, "time_dt", 1) -- back to the vanilla cycle once
		M.frozen = false
	end
	if clear_sky() then
		ComponentSetValue2(c, "fog_target_extra", 0)
		ComponentSetValue2(c, "rain_target_extra", 0)
		ComponentSetValue2(c, "fog", 0)
		ComponentSetValue2(c, "rain", 0)
	end
end

return M
