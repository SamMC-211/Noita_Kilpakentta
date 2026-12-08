-- The test window is about to end (0.3.21, user 2026-12-07: "make some sort of sound que indicating when the wand
-- editing in the lobby is about to end so players don't accidentally drop their spells"; answer: a chime at 10 s, a
-- tick for each of the last 5 s, and a big 5-4-3-2-1 on screen). Every game for its own player, from the host's test
-- window deadline (progression/progression_client.lua edit_deadline). When everyone clicks Ready the window ends at
-- once - their own choice, no warning.
-- The sounds are the game's own (played by path, at the camera so they are heard in full): the Spell Refresher's chime
-- and the tick of a boss's countdown. Change CHIME / TICK to try others.
local M = { last_left = nil }
M.CHIME_AT = 10                  -- seconds left: the chime
M.TICKS_FROM = 5                 -- seconds left: a tick and the big number from here down to 1
M.CHIME = { "data/audio/Desktop/event_cues.bank", "event_cues/spell_refresh/create" }
M.TICK = { "data/audio/Desktop/misc.bank", "game_effect/teleport/tick" }

local function play(sound)
	local cx, cy = GameGetCameraPos()
	GamePlaySound(sound[1], sound[2], cx, cy)
end

-- every frame; deadline = the test window's end on this game's clock (nil: no test window running)
function M.update(now, deadline)
	if not deadline then
		M.last_left = nil
		return
	end
	local left = math.ceil((deadline - now) / 60)
	if left == M.last_left then return end
	local first = M.last_left == nil
	M.last_left = left
	if first and left <= M.CHIME_AT then return end        -- joined the countdown late: no catching up
	if left == M.CHIME_AT then
		play(M.CHIME)
	elseif left >= 1 and left <= M.TICKS_FROM then
		play(M.TICK)
	end
end

-- the big number in the last seconds (display only); W = ui/widgets.lua
function M.draw(gui, now, deadline, W)
	if not deadline then return end
	local frames_left = deadline - now
	local left = math.ceil(frames_left / 60)
	if left < 1 or left > M.TICKS_FROM then return end
	local sw, sh = GuiGetScreenDimensions(gui)
	local s = tostring(left)
	-- each number pops in big and shrinks a little over its second
	local within = 1 - ((frames_left - 1) % 60) / 60
	local scale = 5 - within
	local tw, th = W.size(gui, s, scale)
	local y = math.floor(sh * 0.30)
	local note = "Wand editing ends - the next fight starts"
	local nw, nh = W.size(gui, note)
	W.backing(gui, 1, math.floor((sw - nw) / 2) - 5, y - 15, nw + 10, nh + 4, 0.55)
	W.text(gui, math.floor((sw - nw) / 2), y - 13, note, W.C.warn)
	W.text(gui, math.floor((sw - tw) / 2), y, s, { 1, 0.86, 0.45, 1 }, scale)
end

return M
