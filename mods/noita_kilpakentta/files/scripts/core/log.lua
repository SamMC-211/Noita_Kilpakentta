-- Logging helpers. print() shows in noita_dev.exe's console; GamePrint shows on screen in every build.
local M = {}

local PREFIX = "[noita_kilpakentta] "
local LEVELS = { debug = 1, info = 2, warn = 3 }

-- 0.3.26: the last lines in memory, for the dev panel (Info > Recent log). print() reaches only noita_dev.exe's console -
-- the release game (noita.exe) keeps the mod's lines nowhere, so a screenshot of that view is the log.
M.recent = {}
M.RECENT_MAX = 200
local function remember(level, text)
	local frame = 0
	if GameGetFrameNum then frame = GameGetFrameNum() end
	table.insert(M.recent, { f = frame, l = level, t = text })
	if #M.recent > M.RECENT_MAX then table.remove(M.recent, 1) end
end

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
	if threshold() <= 1 then
		local text = fmt(msg, ...)
		print(PREFIX .. text)
		remember("debug", text)
	end
end

function M.info(msg, ...)
	if threshold() <= 2 then
		local text = fmt(msg, ...)
		print(PREFIX .. text)
		remember("info", text)
	end
end

function M.warn(msg, ...)
	local body = fmt(msg, ...)
	local text = PREFIX .. "WARNING: " .. body
	print(text)
	remember("warn", body)
	if ModSettingGet("noita_kilpakentta.dev_mode") then GamePrint(text) end
end

-- Always on screen (use sparingly: round results, errors players must see).
function M.screen(msg, ...)
	local text = fmt(msg, ...)
	print(PREFIX .. text)
	remember("screen", text)
	GamePrint(text)
end

M.fmt = fmt

-- Error guard for our engine hooks. A Lua error inside a hook would otherwise reach the engine, which prints it in
-- red on screen (dev build) every time it happens. Here each distinct error is printed ONCE with its traceback
-- (console + logger.txt), counted, and the dev panel shows a one-line summary (M.errors). The hook's remaining work
-- for that frame is skipped; the next frame runs normally.
M.errors = { count = 0, distinct = 0, last = nil, last_where = nil, last_frame = 0, seen = {} }

local function traceback(err)
	local tb = (type(debug) == "table" and debug.traceback) and debug.traceback(tostring(err), 2) or tostring(err)
	return tb
end

function M.guard(where, fn, ...)
	local args, n = { ... }, select("#", ...)
	local ok, res = xpcall(function() return fn(unpack(args, 1, n)) end, traceback)
	if ok then return res end
	local e = M.errors
	e.count = e.count + 1
	local first_line = tostring(res):match("^[^\n]*") or tostring(res)
	e.last, e.last_where, e.last_frame = first_line, where, GameGetFrameNum()
	if not e.seen[first_line] then
		e.seen[first_line] = true
		e.distinct = e.distinct + 1
		print(PREFIX .. "LUA ERROR in " .. where .. " (shown once; counted in the dev panel):\n" .. tostring(res))
		M.pending = M.pending or (PREFIX .. "LUA ERROR in " .. where .. ":\n" .. tostring(res))
		remember("warn", "LUA ERROR in " .. where .. ": " .. first_line)
	end
	return nil
end

-- print() output only reaches the noita_dev.exe console, not logger.txt. To get each NEW error into logger.txt too,
-- the standalone frame loop calls this LAST (after all GUI pops): it re-raises the first pending error once, and the
-- game logs it like any Lua error (kept off the screen when "On-screen error log" = Hidden).
function M.rethrow_pending()
	local p = M.pending
	if p then
		M.pending = nil
		error(p, 0)
	end
end

return M
