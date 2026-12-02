-- Logging helpers. print() shows in noita_dev.exe's console; GamePrint shows on screen in every build.
local M = {}

local PREFIX = "[noita_kilpakentta] "
local LEVELS = { debug = 1, info = 2, warn = 3 }

local function threshold()
	return LEVELS[ModSettingGet("noita_kilpakentta.log_level") or "info"] or 2
end

-- string.format that tolerates nil/boolean/table arguments
local function fmt(msg, ...)
	local n = select("#", ...)
	if n == 0 then return tostring(msg) end
	local args = {}
	for i = 1, n do args[i] = tostring((select(i, ...))) end
	return string.format(tostring(msg), unpack(args, 1, n))
end

function M.debug(msg, ...)
	if threshold() <= 1 then print(PREFIX .. fmt(msg, ...)) end
end

function M.info(msg, ...)
	if threshold() <= 2 then print(PREFIX .. fmt(msg, ...)) end
end

function M.warn(msg, ...)
	local text = PREFIX .. "WARNING: " .. fmt(msg, ...)
	print(text)
	if ModSettingGet("noita_kilpakentta.dev_mode") then GamePrint(text) end
end

-- Always on screen (use sparingly: round results, errors players must see).
function M.screen(msg, ...)
	local text = fmt(msg, ...)
	print(PREFIX .. text)
	GamePrint(text)
end

M.fmt = fmt
return M
