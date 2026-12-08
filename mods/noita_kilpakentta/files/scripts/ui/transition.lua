-- Between fights (0.3.5; user choices: "orb board + fade", orbs as ROUNDS' circles):
--   * a new result (a match_state with more recorded fights than before): ~0.8 s later the screen dims and the orb
--     board shows every participant's orbs; the winner's new piece fades in; a completed orb flashes, its flame goes
--     out and the game's own orb sound + sparks play (orb_effect.xml, by path); everyone else's unfinished orb goes dark
--   * shortly before the next teleport (the host's timing is known from the tuning: fight_result_delay,
--     round_result_delay, match_result_delay) the screen fades to black; teleports (a fight start, back to the waiting
--     room) happen behind it - an unannounced teleport cuts to black at once - and it fades back in once the
--     destination has loaded; FIGHT! then waits until the countdown has been visible for a moment
--   * a won match: the final board, then everyone goes to the waiting room (return_to_lobby, set by app.lua)
-- Client only and drawn last. Nothing is synced: every client derives it from the messages it gets anyway.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local gui_util = dofile_once("mods/noita_kilpakentta/files/scripts/ui/gui.lua")
local orb_gfx = dofile_once("mods/noita_kilpakentta/files/scripts/ui/orb_gfx.lua")
local orb_hud = dofile_once("mods/noita_kilpakentta/files/scripts/ui/orb_hud.lua")
local mclient = dofile_once("mods/noita_kilpakentta/files/scripts/match/match_client.lua")

local T = {
	snap = nil,              -- own deep copy of the last score snapshot (standalone hands over the host's live tables)
	board = nil,             -- { kind = point|round|match|draw, start, winner, before, after, sfx = {} }
	curtain = 0,             -- black over the screen, 0..1
	curtain_to = 0,
	closed_at = nil,         -- frame the curtain started closing
	await = nil,             -- { kind = "fight"|"lobby", since }: teleported behind the curtain, waiting to reveal
	pre_fade_at = nil,       -- frame to start fading to black (expected next teleport - FADE_OUT)
	match_return_at = nil,   -- a won match: when everyone goes to the waiting room
	fade_in_start = -100000, -- frame the last fade-in began
	return_to_lobby = nil,   -- function(app) (fight_client.return_to_lobby), set by app.lua
}
T.BOARD_DELAY = 48           -- frames between the result and the board: time to see who won
T.DIM_IN = 14
T.DIM = 0.72                 -- the board's dim layer
T.PIECE_AT, T.PIECE_TIME = 20, 26    -- frames after the board appears: the new piece fades in
T.DONE_AT, T.DONE_TIME = 54, 22      -- a completed orb: flash, flame out (and other players' unfinished orbs go dark)
T.FADE_OUT, T.FADE_IN = 14, 20
T.MIN_BLACK = 8
T.MIN_COUNTDOWN = 45         -- after a fade-in FIGHT! waits until the countdown has been visible this long
T.BLACK_TIMEOUT = 300        -- faded out but no teleport came (match stopped, lost message): show the world again
T.Z_CURTAIN, T.Z_BOARD = -900, -950
T.SFX_BANK, T.SFX_PIECE = "data/audio/Desktop/event_cues.bank", "event_cues/perk/create"
T.ORB_EFFECT = "data/entities/particles/image_emitters/orb_effect.xml"

local function copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = copy(x) end
	return out
end

local function clamp01(v)
	return math.max(0, math.min(1, v))
end

local function text(gui, id, x, y, s, scale, c, alpha)
	GuiColorSetForNextWidget(gui, c[1], c[2], c[3], alpha)
	GuiZSetForNextWidget(gui, T.Z_BOARD - 1)
	GuiText(gui, x, y, s, scale)
end

local function text_centered(gui, id, sw, y, s, scale, c, alpha)
	local tw = GuiGetTextDimensions(gui, s, scale)
	text(gui, id, (sw - tw) / 2, y, s, scale, c, alpha)
end

-- ------------------------------------------------------------------ events (app.lua)
function T.on_match_start(p)
	T.snap = (type(p) == "table") and copy(p.snapshot) or nil
	T.board, T.pre_fade_at, T.match_return_at = nil, nil, nil
end

-- 0.3.17: the finished match goes on (the host's Continue): the board counts on from the final score
function T.on_match_extend(p)
	if type(p) ~= "table" then return end
	T.snap = copy(p.snapshot)
	T.board, T.match_return_at = nil, nil
end

-- the next teleport is expected at frame `teleport_frame`: be black by then
function T.schedule_fade(teleport_frame)
	T.pre_fade_at = teleport_frame - T.FADE_OUT - 2
end

-- match_state: a new result -> the board (t = the match tuning, for the host's delays)
function T.on_score(app, snap, t)
	local prev = T.snap
	T.snap = copy(snap)
	if type(snap) ~= "table" or not prev or (snap.results or 0) <= (prev.results or 0) then return end
	local now = GameGetFrameNum()
	local w = snap.last_winner
	local kind
	if not w then kind = "draw"
	elseif snap.over then kind = "match"
	elseif ((snap.rounds or {})[w] or 0) > ((prev.rounds or {})[w] or 0) then kind = "round"
	else kind = "point" end
	T.board = { kind = kind, start = now, winner = w or nil, before = copy(prev), after = copy(snap), sfx = {} }
	t = t or {}
	if kind == "round" then T.schedule_fade(now + (t.round_result_delay or 5) * 60)
	elseif kind ~= "match" then T.schedule_fade(now + (t.fight_result_delay or 4) * 60) end
	log.debug("transition: %s board (winner %s)", kind, tostring(w))
end

-- fight_end: test fights (no match) have no board, but the next one comes after auto_next_delay
function T.on_fight_end(app, p, ft)
	if type(p) ~= "table" or p.match or not ft or not ft.auto_next then return end
	T.schedule_fade(GameGetFrameNum() + (ft.auto_next_delay or 5) * 60)
end

function T.go_lobby(app)
	T.match_return_at = nil
	if T.return_to_lobby then log.guard("return to lobby", T.return_to_lobby, app) end
end

-- match_end: a winner -> the final board, then the waiting room; stopped -> the waiting room now
function T.on_match_end(app, p, t)
	if type(p) ~= "table" then return end
	local now = GameGetFrameNum()
	if p.winner then
		if T.board then
			T.board.kind = "match"
		else                                             -- won without a last fight (everyone else left): no animation
			local final = copy(p.snapshot or T.snap)
			T.board = { kind = "match", start = now - T.BOARD_DELAY, winner = p.winner, before = final, after = final,
				static = true, sfx = { piece = true, done = true } }
		end
		T.match_return_at = now + ((t and t.match_result_delay) or 6) * 60
		T.schedule_fade(T.match_return_at)
	else
		T.board, T.pre_fade_at = nil, nil
		T.go_lobby(app)
	end
end

-- right before the local player is teleported (a fight start, back to the waiting room)
function T.before_teleport(kind)
	local now = GameGetFrameNum()
	if T.curtain < 0.97 then T.curtain = 1 end      -- not faded in time: cut to black, never show the jump
	T.curtain_to, T.closed_at = 1, now
	T.await = { kind = kind, since = now }
	T.board, T.pre_fade_at = nil, nil
end

-- FIGHT! only once the countdown has been visible for a moment (fight_client)
function T.can_go_live(now)
	return T.await == nil and T.curtain_to == 0 and now - T.fade_in_start >= T.MIN_COUNTDOWN
end

-- every frame, every client. ctx = { fight = fight_client.fight, lobby_ready = lobby.ready }
function T.update(app, now, ctx)
	if T.pre_fade_at and now >= T.pre_fade_at then
		T.pre_fade_at = nil
		if T.curtain_to < 1 then T.curtain_to, T.closed_at = 1, now end
	end
	if T.match_return_at and now >= T.match_return_at and T.curtain >= 0.97 then T.go_lobby(app) end
	if T.await then
		local a = T.await
		local ready
		if a.kind == "fight" then ready = ctx.fight ~= nil and ctx.fight.decorated == true
		else ready = ctx.lobby_ready == true end
		if (ready and now - a.since >= T.MIN_BLACK) or now - a.since > ((a.kind == "fight") and 1200 or 330) then
			T.await, T.curtain_to, T.fade_in_start = nil, 0, now
		end
	elseif T.curtain_to >= 1 and T.closed_at and now - T.closed_at > T.BLACK_TIMEOUT and not T.match_return_at then
		T.curtain_to, T.fade_in_start = 0, now
	end
	if T.curtain < T.curtain_to then
		T.curtain = math.min(T.curtain_to, T.curtain + 1 / T.FADE_OUT)
	elseif T.curtain > T.curtain_to then
		T.curtain = math.max(T.curtain_to, T.curtain - 1 / T.FADE_IN)
	end
end

-- ------------------------------------------------------------------ the board
-- orb k of participant p on board b, t frames after the board appeared
local function orb_state(b, p, k, t)
	local before, after = b.before, b.after
	if b.static then return orb_gfx.state_of(after, p, k) end
	if p ~= b.winner or b.kind == "draw" then
		local st_before, st_after = orb_gfx.state_of(before, p, k), orb_gfx.state_of(after, p, k)
		if st_before.built > st_after.built then          -- this round's progress is lost: someone completed an orb
			st_before.losing = { to = st_after.built, t = clamp01((t - T.DONE_AT) / T.DONE_TIME) }
			return st_before
		end
		return st_after
	end
	local rb = (before.rounds and before.rounds[p]) or 0
	if k ~= rb + 1 then return orb_gfx.state_of(before, p, k) end
	local n = after.points_to_win or 4
	local completes = ((after.rounds and after.rounds[p]) or 0) > rb
	local st = { pieces = n, built = completes and n or (((before.points and before.points[p]) or 0) + 1) }
	local fresh = clamp01((t - T.PIECE_AT) / T.PIECE_TIME)
	if completes then
		st.fresh = (t < T.DONE_AT) and math.min(fresh, 0.999) or nil       -- burning until the moment it completes
		local ft = (t - T.DONE_AT) / T.DONE_TIME
		if ft >= 0 and ft < 1 then st.flash = 1 - ft end
	else
		if fresh < 1 then st.fresh = fresh end
		local ft = (t - T.PIECE_AT - T.PIECE_TIME) / 14
		if ft >= 0 and ft < 1 then st.flash = (1 - ft) * 0.6 end
	end
	return st
end

local function titles(app, b)
	local me = app.net.my_peer_id()
	local w = b.winner
	local you = (w == me)
	local who = you and "You" or mclient.name_of(app, w)
	local plural = you or w == "sparring"               -- "You win", "The sparring enemies win", "Sam wins"
	local round_no = (b.before and b.before.round_no) or 1
	local need = (b.after and b.after.rounds_to_win) or 0
	if b.kind == "draw" then
		return "Draw - nobody scores", "Nobody survived: the fight is replayed", { 0.85, 0.85, 0.85 }
	end
	local colour = you and { 0.6, 0.85, 1 } or { 1, 0.62, 0.62 }
	if b.kind == "match" then
		return who .. (plural and " win the match!" or " wins the match!"), "Back to the waiting room", colour
	elseif b.kind == "round" then
		return who .. (plural and " complete an orb!" or " completes an orb!"),
			string.format("Round %d won - to the waiting room for the draft", round_no), colour
	end
	return who .. (plural and " win the fight" or " wins the fight"),
		string.format("Round %d - first to %d orbs", round_no, need), colour
end

local function draw_board(gui, app, now, b, alpha, sw, sh)
	local t = now - b.start - T.BOARD_DELAY
	local rows = orb_hud.rows(app, b.after)
	local need = math.max(1, b.after.rounds_to_win or 5)
	local scale = (#rows <= 2) and 1.25 or 1.0
	local step0 = orb_gfx.W - 6                       -- the circle is 22 px wide inside the 40 px frame
	local max_w = sw * 0.72 - 70
	if need * step0 * scale > max_w then scale = max_w / (need * step0) end
	local oh, step = orb_gfx.H * scale, step0 * scale
	local row_h = oh * 0.86
	local x0 = math.floor((sw - need * step) / 2 + 30)
	local y0 = math.floor((sh - #rows * row_h) / 2 + 6)
	local title, sub, colour = titles(app, b)
	text_centered(gui, 2, sw, y0 - 30, title, 1.4, colour, alpha)
	text_centered(gui, 3, sw, y0 - 12, sub, 1, { 0.75, 0.75, 0.78 }, alpha * 0.9)
	for i, r in ipairs(rows) do
		local y = y0 + (i - 1) * row_h
		local tw = GuiGetTextDimensions(gui, r.label, 1)
		text(gui, 10 + i, x0 - tw - 8, y + oh * 0.62, r.label, 1,
			(r.colour == "blue") and { 0.6, 0.85, 1 } or { 1, 0.62, 0.62 }, alpha)
		for k = 1, need do
			local st = orb_state(b, r.id, k, t)
			st.colour, st.alpha, st.z = r.colour, alpha, T.Z_BOARD
			orb_gfx.draw(gui, "b" .. i .. "_" .. k, x0 + (k - 1) * step, y, scale, st)
		end
	end
	-- sound and the game's orb moment, once each (at the camera, so everyone hears it fully)
	if b.winner and b.kind ~= "draw" and t >= T.PIECE_AT and not b.sfx.piece then
		b.sfx.piece = true
		local cx, cy = GameGetCameraPos()
		GamePlaySound(T.SFX_BANK, T.SFX_PIECE, cx, cy)
	end
	if (b.kind == "round" or b.kind == "match") and t >= T.DONE_AT and not b.sfx.done then
		b.sfx.done = true
		local cx, cy = GameGetCameraPos()
		EntityLoad(T.ORB_EFFECT, cx, cy)
	end
end

-- every frame, every client, after all other GUI
function T.draw(gui, app, now)
	local b = T.board
	local dim = b and clamp01((now - b.start - T.BOARD_DELAY) / T.DIM_IN) * T.DIM or 0
	local cover = math.max(dim, T.curtain)
	if cover <= 0.003 then return end
	local sw, sh = GuiGetScreenDimensions(gui)
	GuiIdPushString(gui, "nk_transition")
	GuiColorSetForNextWidget(gui, 0, 0, 0, 1)
	GuiZSetForNextWidget(gui, T.Z_CURTAIN)
	GuiImage(gui, 1, -4, -4, gui_util.PIXEL, cover, sw + 8, sh + 8)
	if b and now >= b.start + T.BOARD_DELAY and b.after and b.after.participants then
		local alpha = 1 - clamp01((T.curtain - T.DIM) / (1 - T.DIM))
		if alpha > 0.01 then draw_board(gui, app, now, b, alpha, sw, sh) end
	end
	if T.await and T.curtain > 0.95 and now - T.await.since > 45 then
		text_centered(gui, 9, sw, sh / 2 - 4, (T.await.kind == "fight") and "Loading the arena..." or "Loading...", 1,
			{ 0.7, 0.7, 0.75 }, math.min(1, (now - T.await.since - 45) / 20))
	end
	GuiIdPop(gui)
end

return T
