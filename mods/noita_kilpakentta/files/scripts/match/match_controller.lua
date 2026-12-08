-- HOST side of a match (Phase 3; GAME_DESIGN.md §4, user choices 2026-12-02):
--   waiting room: everyone clicks Ready, the host's Start Match works once all are ready
--   fights:       fight_controller runs each fight; scoring.lua counts points -> rounds -> match
--   between fights of a round: a short result, then straight to the next arena
--   between rounds: back to the waiting room (round break: until everyone is ready again, at most round_break s;
--                   Phase 5's progression phase replaces this break)
--   match end:    everyone back to the waiting room with the standings; Ready + Start Match = rematch
-- Solo matches are played against the sparring enemies (pseudo-participant "sparring").
-- Test shortcuts (dev panel + Mod Settings, host): force_progression = the between-rounds draft now, win_round = the
-- host takes the current round; both start a match first when none is running. new_test_match = drop everything and
-- start a fresh match straight into fight 1, every fight on one map (Mod Settings > Test shortcuts > Map); since 0.3.8
-- everyone keeps their wands and items there (only a real match start hands out the starting loadout).
-- 0.3.5: a completed orb (= a round won) shows on everyone's orb board for round_result_delay seconds before the draft.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local scoring = dofile_once("mods/noita_kilpakentta/files/scripts/match/scoring.lua")
local fights = dofile_once("mods/noita_kilpakentta/files/scripts/match/fight_controller.lua")
local mclient = dofile_once("mods/noita_kilpakentta/files/scripts/match/match_client.lua")
local progression = dofile_once("mods/noita_kilpakentta/files/scripts/progression/progression_controller.lua")
local registry = dofile_once("mods/noita_kilpakentta/files/scripts/arena/arena_registry.lua")

local M = {
	active = false,
	phase = "idle",        -- idle | starting | progression | fight | fight_over | round_over | waiting | match_over
	phase_no = 0,          -- progression phases so far this match
	state = nil,           -- scoring state
	t = nil,               -- tuning, frozen at match start
	seed = 0, solo = false,
	next_frame = 0,        -- starting / fight_over / round_over: when the next step starts
	deadline = 0,          -- round_break: latest start of the next fight
	round_losers = {},     -- round_over: the losers, for the draft that follows
	wait_since = nil,      -- waiting: since when fewer than two players are left (0.3.9)
}
M.WAIT_GRACE = 60 * 60     -- frames a match waits for someone to (re)join before the last one standing wins

local function roster_set(app)
	local set = {}
	for _, p in ipairs(app.net.roster()) do set[p] = true end
	return set
end

-- everyone but the host has clicked Ready (the host's own Start match click counts as ready; alone you just start)
function M.all_ready(app)
	local roster = app.net.roster()
	if #roster == 0 then return false end
	local me = app.net.my_peer_id()
	for _, p in ipairs(roster) do
		if p ~= me and not mclient.ready[p] then return false end
	end
	return true
end

-- returns ok, reason. force (test shortcuts): nobody has to be Ready.
function M.can_start(app, force)
	if not app.net.is_host() then return false, "only the host starts matches" end
	if M.active then return false, "a match is already running" end
	if not force and not M.all_ready(app) then return false, "waiting for everyone to click Ready" end
	-- 0.3.9 (user choice "block starts until right"): EW lobby setup, everyone's world and version (core/app.lua)
	local blocked = app.start_blocked and app.start_blocked()
	if blocked then return false, blocked end
	return true, nil
end

-- the participants who are in the session right now (the sparring side is not a player)
function M.fighters(app)
	local present, out = roster_set(app), {}
	for _, p in ipairs(M.state and M.state.participants or {}) do
		if p ~= scoring.SPARRING and present[p] then table.insert(out, p) end
	end
	return out
end

-- 0.3.9 (user choice "watch, then join next round"): players in the session who are not in the match - they joined
-- late, or restarted their game and lost their place - join at the next draft with the starting loadout and no orbs.
-- Only once their game is ready (arena world, same version, not an EW ghost). Not in solo matches (sparring side).
local function admit_newcomers(app)
	if M.solo or not M.state then return 0 end
	local n = 0
	for _, peer in ipairs(app.net.roster()) do
		if not scoring.is_participant(M.state, peer) and (not app.peer_ready or app.peer_ready(peer)) then
			scoring.add(M.state, peer)
			app.net.send(protocol.LOADOUT, { seed = M.seed, t = M.t }, peer)
			log.info("host: %s joins the match (no orbs, starting loadout)", tostring(peer))
			log.screen("%s joins the match", app.net.peer_name(peer))
			n = n + 1
		end
	end
	if n > 0 then M.broadcast_state(app) end
	return n
end

-- 0.3.9: where the match wants everyone now - "fight" (fights and their result pauses), "lobby" (drafts, waiting for
-- players), nil (no match, or the second before fight 1 / the opening draft: no rule - a new match on another map
-- goes straight from one arena to the next)
function M.where()
	if not M.active or M.phase == "starting" then return nil end
	if M.phase == "fight" or M.phase == "fight_over" or M.phase == "round_over" then return "fight" end
	return "lobby"
end

function M.broadcast_state(app)
	if M.state then app.net.send(protocol.MATCH_STATE, scoring.snapshot(M.state)) end
end

-- 0.3.18 (user: "Add a UI element to allow you to change the amount of rounds that you have to play before drafting
-- again (and adjusting the UI accordingly)"; answer: fight wins per orb, the host's -/+ in the waiting room). The Mod
-- Setting changes, so it stays for later matches. A match that exists takes the new value at once when nobody holds a
-- piece of the current orb (always so between rounds), else when the current round ends; everyone's orbs follow the
-- next match_state (the pieces of an orb = its fight wins).
M.pending_points = nil

local function apply_points(app, n)
	M.state.points_to_win = n
	if M.t then M.t.points_to_win_round = n end
	M.pending_points = nil
	M.broadcast_state(app)
	log.info("host: %d fight win(s) per orb from now on", n)
end

local function orb_in_progress()
	for _, v in pairs(M.state and M.state.points or {}) do
		if v > 0 then return true end
	end
	return false
end

-- what the host's game uses now (a pending change shows as the new value)
function M.points_setting()
	if M.pending_points then return M.pending_points end
	if M.state and M.state.points_to_win then return M.state.points_to_win end
	local v = math.floor((tonumber(config.setting("points_to_win_round", config.defaults.points_to_win_round)) or 4) + 0.5)
	return math.max(config.POINTS_MIN, math.min(config.POINTS_MAX, v))
end

function M.set_points_to_win(app, n)
	if not app.net.is_host() then return false end
	n = math.max(config.POINTS_MIN, math.min(config.POINTS_MAX, math.floor((tonumber(n) or 4) + 0.5)))
	ModSettingSetNextValue("noita_kilpakentta.points_to_win_round", n, false)
	ModSettingSet("noita_kilpakentta.points_to_win_round", n)
	if M.state then
		if orb_in_progress() then
			M.pending_points = n
			log.info("host: %d fight win(s) per orb from the next round", n)
		else
			apply_points(app, n)
		end
	end
	return true
end

-- opts (test shortcut new_test_match): { quick = true: no opening draft, fight 1 right away; arena = id: every fight of
-- this match on that arena ("" = random); keep_inventory = true: no starting loadout - everyone keeps what they carry }
function M.start_match(app, force, opts)
	local ok, why = M.can_start(app, force)
	if not ok then
		log.screen("Can't start the match: %s", why)
		return false
	end
	M.t = config.read_tuning()
	if opts and opts.quick then M.t.start_with_progression = false end
	if opts and opts.arena ~= nil then M.t.arena_fixed = opts.arena end
	local roster = app.net.roster()
	M.solo = (#roster == 1)
	local participants = {}
	for _, p in ipairs(roster) do table.insert(participants, p) end
	if M.solo then table.insert(participants, scoring.SPARRING) end
	M.state = scoring.new(participants, M.t)
	M.pending_points = nil                           -- the setting was just read (config.read_tuning)
	M.seed = (GameGetFrameNum() * 7919 + 104729) % 2147483647
	M.active, M.phase, M.phase_no = true, "starting", 0
	M.next_frame = GameGetFrameNum() + ((opts and opts.quick) and 60 or 180)   -- a moment for loadouts before fight 1
	if fights.session and not fights.match then
		fights.stop(app)                             -- test fights were running: everyone back to the waiting room
	else
		fights.kill_sparring()
		fights.session = false
	end
	log.info("host: match start (%s participants, seed %s, round = %s points, match = %s rounds)", #participants,
		M.seed, M.state.points_to_win, M.state.rounds_to_win)
	app.net.send(protocol.MATCH_START, { seed = M.seed, solo = M.solo, t = M.t, snapshot = scoring.snapshot(M.state),
		keep_inventory = (opts and opts.keep_inventory) == true })
	return true
end

-- 0.3.17 (user 2026-12-06: "there should be the option to continue the game to 5 games or to start a new game";
-- answer: the host picks, Continue adds 2 orbs - again and again if wanted): the finished match goes on. Scores, orbs,
-- wands, perks and upgrades all stay; the target goes up by `extra` orbs and the round's draft follows (everyone but
-- the winner of the last orb gets the loser bonus, as after any round). "New game" is a plain match start
-- (start_match: everything is reset - player/reset.lua via the match loadout).
M.EXTEND_BY = 2
function M.can_extend(app)
	if not app.net.is_host() then return false, "only the host can do that" end
	if M.active then return false, "a match is running" end
	if not (M.state and M.state.over and M.state.winner) then return false, "no finished match to continue" end
	local blocked = app.start_blocked and app.start_blocked()
	if blocked then return false, blocked end
	return true, nil
end

function M.extend_match(app, extra)
	local ok, why = M.can_extend(app)
	if not ok then
		log.screen("Can't continue the match: %s", why)
		return false
	end
	local s = M.state
	local winner = s.winner
	s.rounds_to_win = s.rounds_to_win + (extra or M.EXTEND_BY)
	s.over, s.winner = false, nil
	s.round_no = s.round_no + 1                        -- the match-winning round didn't count up (scoring.record_fight)
	s.fights_in_round = 0
	local losers = {}
	for _, p in ipairs(s.participants) do
		if p ~= winner and p ~= scoring.SPARRING then table.insert(losers, p) end
	end
	M.active, M.phase = true, "round_over"
	fights.session = false
	log.info("host: the match goes on - first to %d orbs now", s.rounds_to_win)
	app.net.send(protocol.MATCH_EXTEND, { snapshot = scoring.snapshot(s), rounds_to_win = s.rounds_to_win, losers = losers,
		winner = winner or false })
	M.start_progression(app, losers)
	return true
end

-- the progression phase in the waiting room (Phase 5); losers = {} for the opening phase
function M.start_progression(app, losers)
	admit_newcomers(app)                             -- latecomers and restarted players come in here
	M.phase = "progression"
	M.phase_no = M.phase_no + 1
	progression.start(app, { phase_no = M.phase_no, round_no = M.state.round_no, losers = losers or {}, seed = M.seed,
		t = M.t, on_done = function(a) if M.active then M.start_next_fight(a) end end })
end

-- fewer than two players left in a multiplayer match: everyone waits in the waiting room for someone to (re)join
local function start_waiting(app)
	M.phase, M.wait_since = "waiting", GameGetFrameNum()
	log.info("host: match waits for players (%d left)", #M.fighters(app))
	log.screen("Waiting for another player to join - the match ends in %d s otherwise", M.WAIT_GRACE / 60)
end

function M.start_next_fight(app)
	local fighters = M.fighters(app)
	if not M.solo and #fighters < 2 then
		start_waiting(app)
		return
	end
	M.phase = "fight"
	local ok = fights.start_fight(app, nil, nil, {
		match = { round_no = M.state.round_no, fight_no = M.state.fight_no + 1 },
		solo_sparring = M.solo, t = M.t, on_over = function(a, winner, desc) M.on_fight_over(a, winner, desc) end,
		fighters = fighters,
	})
	if ok == false then
		log.screen("The next fight could not start - match stopped")
		M.abort(app, "no arena available")
	end
end

-- after a result (a fight, or a test shortcut): the next fight of the round, the round end + draft, or the match end
local function handle_result(app, r)
	-- 0.3.18: a fight-wins change made while an orb was being built takes effect now that the round is over
	if M.pending_points and (r.round_over or r.match_over) and not orb_in_progress() then
		M.state.points_to_win = M.pending_points
		if M.t then M.t.points_to_win_round = M.pending_points end
		log.info("host: %d fight win(s) per orb from now on", M.pending_points)
		M.pending_points = nil
	end
	M.broadcast_state(app)
	local now = GameGetFrameNum()
	if r.match_over then
		M.phase, M.active = "match_over", false
		fights.session = false
		log.info("host: match over, winner %s", tostring(r.match_winner))
		app.net.send(protocol.MATCH_END, { winner = r.match_winner, standings = scoring.standings(M.state),
			snapshot = scoring.snapshot(M.state) })
	elseif r.round_over then
		log.info("host: round %s over, winner %s", M.state.round_no - 1, tostring(r.round_winner))
		app.net.send(protocol.ROUND_END, { round_no = M.state.round_no - 1, winner = r.round_winner, losers = r.losers,
			snapshot = scoring.snapshot(M.state) })
		-- the completed orb shows on everyone's board first; the draft (and the trip to the waiting room) follows
		M.phase, M.round_losers = "round_over", r.losers or {}
		M.next_frame = now + (M.t.round_result_delay or 5) * 60
	else
		M.phase = "fight_over"
		M.next_frame = now + (M.t.fight_result_delay or 4) * 60
	end
end

-- fight_controller calls this on the host when a match fight ends
function M.on_fight_over(app, winner, desc)
	if not M.active then return end
	local w = winner
	if M.solo and not w then w = scoring.SPARRING end   -- you died: the sparring side takes the point
	handle_result(app, scoring.record_fight(M.state, w or false))
end

-- test shortcuts: stop the current fight without a result (no point for anyone)
local function cancel_fight(app)
	fights.on_over = nil
	if fights.phase == "countdown" or fights.phase == "live" then
		fights.end_fight(app, false, "Fight cancelled (test shortcut)")
	end
	fights.kill_sparring()
end

local function ensure_match(app)
	if M.active then return true end
	return M.start_match(app, true), "could not start a match"
end

-- Test shortcut: the between-rounds stage (spells -> perk -> wand upgrade -> test window) right now. In a fight the
-- fight is dropped without a result; afterwards the match goes on with the next fight.
function M.force_progression(app)
	if not app.net.is_host() then return false, "only the host can do that" end
	if M.active and M.phase == "progression" then return false, "the draft is already running" end
	local ok, why = ensure_match(app)
	if not ok then return false, why end
	cancel_fight(app)
	log.info("host: test shortcut - draft now")
	M.start_progression(app, {})
	return true
end

-- Test shortcut: drop the running match (no result, nobody is sent anywhere first) and start a new one straight into
-- fight 1 - scores and orbs reset, no opening draft. Everyone keeps their wands and items (0.3.8 bug report: switching
-- maps this way replaced the wand you had built with the starting one). arena = the id every fight of the new match
-- uses ("" = random from the pool; nil = Mod Settings > Test shortcuts > Map).
function M.new_test_match(app, arena)
	if not app.net.is_host() then return false, "only the host can do that" end
	if arena == nil then arena = config.arena_choice() end
	if arena ~= "" and not registry.get(arena) then return false, "arena '" .. tostring(arena) .. "' not found" end
	if M.active then
		progression.abort()
		cancel_fight(app)
		M.active, M.phase = false, "idle"
		log.info("host: test shortcut - the running match is dropped")
	elseif fights.session then
		cancel_fight(app)                -- test fights: end them quietly (no trip to the waiting room in between)
		fights.session = false
	end
	return M.start_match(app, true, { quick = true, arena = arena, keep_inventory = true })
end

-- Test shortcut: `peer` (default: the host) wins the current round outright -> round end -> the draft.
function M.win_round(app, peer)
	if not app.net.is_host() then return false, "only the host can do that" end
	local ok, why = ensure_match(app)
	if not ok then return false, why end
	if M.phase == "progression" then return false, "the draft is running - finish or skip it first" end
	if M.phase == "round_over" then return false, "the round has just ended - the draft starts in a moment" end
	cancel_fight(app)
	peer = peer or app.net.my_peer_id()
	local r = scoring.award_round(M.state, peer)
	if not r then return false, "you are not in this match" end
	log.info("host: test shortcut - %s takes round %s", tostring(peer), M.state.round_no)
	handle_result(app, r)
	return true
end

-- a participant left (quit, crashed, restarted their game): they lose their place and orbs; if they come back they
-- join at the next draft like any newcomer (0.3.9, user choice). A fight in progress counts them as eliminated
-- (fight_controller.check_end); with fewer than two players left the match waits for someone (start_waiting).
local function check_leavers(app)
	local present = roster_set(app)
	for _, p in ipairs(M.state.participants) do
		if p ~= scoring.SPARRING and not present[p] then
			log.info("host: %s left the match", tostring(p))
			log.screen("%s left the match", app.net.peer_name(p))
			scoring.remove(M.state, p)
			M.broadcast_state(app)
			return
		end
	end
end

local function finish_match(app, winner, reason)
	M.phase, M.active = "match_over", false
	if fights.phase == "countdown" or fights.phase == "live" then fights.force_end(app) end
	fights.session = false
	log.info("host: match over (%s), winner %s", reason, tostring(winner))
	app.net.send(protocol.MATCH_END, { winner = winner or false, standings = scoring.standings(M.state),
		snapshot = scoring.snapshot(M.state), reason = reason })
end

-- host, every frame
function M.tick(app)
	if not M.active or not app.net.is_host() then return end
	local now = GameGetFrameNum()
	if now % 30 == 0 then check_leavers(app) end
	if not M.active then return end
	if M.phase == "starting" and now >= M.next_frame then
		if M.t.start_with_progression ~= false then M.start_progression(app, {}) else M.start_next_fight(app) end
	elseif M.phase == "fight_over" and now >= M.next_frame then
		M.start_next_fight(app)
	elseif M.phase == "round_over" and now >= M.next_frame then
		M.start_progression(app, M.round_losers)
	elseif M.phase == "progression" then
		progression.tick(app)
	elseif M.phase == "waiting" and now % 30 == 15 then
		if admit_newcomers(app) > 0 or #M.fighters(app) >= 2 then
			M.wait_since = nil
			M.start_progression(app, {})           -- the newcomers draft, then the match goes on
		elseif now - (M.wait_since or now) > M.WAIT_GRACE then
			finish_match(app, M.fighters(app)[1], "everyone else left")
		end
	end
end

-- host: skip the current progression sub-phase (picks are made at random for whoever hasn't picked)
function M.skip_break(app)
	if M.active and M.phase == "progression" then progression.skip(app) end
end

function M.abort(app, reason)
	if not M.active then return end
	M.active, M.phase = false, "idle"
	progression.abort()
	fights.kill_sparring()
	fights.session = false
	app.net.send(protocol.MATCH_END, { winner = false, standings = scoring.standings(M.state),
		snapshot = scoring.snapshot(M.state), reason = reason or "stopped by the host" })
end

return M
