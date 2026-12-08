-- Match scoring (Phase 3), pure Lua - no game API calls, so it is easy to reason about and test.
-- Participants are peer ids; in a solo match the opponent is the pseudo-participant "sparring" (the sparring enemies).
--   fight win  -> +1 point;   points_to_win_round points -> the round (+1 round, everyone's points reset)
--   rounds_to_win (duel: 2 participants, ffa: 3+) rounds -> the match
--   draw (nobody survived) -> no point; the fight is replayed when draw_replays is on
local M = {}

M.SPARRING = "sparring"

-- participants: array of ids (order = display order); rules: { points_to_win_round, rounds_to_win_match_duel,
-- rounds_to_win_match_ffa, draw_replays_fight }
function M.new(participants, rules)
	local s = {
		participants = {}, points = {}, rounds = {}, names = {},
		round_no = 1, fight_no = 0, fights_in_round = 0,
		points_to_win = rules.points_to_win_round or 4,
		draw_replays = rules.draw_replays_fight ~= false,
		history = {},          -- { round_no, fight_no, winner|false }
		over = false, winner = nil,
	}
	for _, p in ipairs(participants) do
		table.insert(s.participants, p)
		s.points[p], s.rounds[p] = 0, 0
	end
	local duel = #s.participants <= 2
	s.rounds_to_win = duel and (rules.rounds_to_win_match_duel or 5) or (rules.rounds_to_win_match_ffa or 3)
	return s
end

function M.is_participant(s, p)
	return s.points[p] ~= nil
end

-- 0.3.9 (user choice "watch, then join next round"): a player who joins a running match - late, or after restarting
-- their game - comes in with no points and no orbs. The match length (rounds_to_win) stays as it was set at the start.
function M.add(s, p)
	if M.is_participant(s, p) then return false end
	table.insert(s.participants, p)
	s.points[p], s.rounds[p] = 0, 0
	return true
end

-- Record a finished fight. winner = participant id, or false/nil for a draw.
-- Returns { draw, replay, round_over, round_winner, losers = {...}, match_over, match_winner }.
function M.record_fight(s, winner)
	local r = { draw = false, replay = false, round_over = false, losers = {}, match_over = false }
	s.fight_no = s.fight_no + 1
	s.fights_in_round = s.fights_in_round + 1
	if not winner or not M.is_participant(s, winner) then
		table.insert(s.history, { round_no = s.round_no, fight_no = s.fight_no, winner = false })
		r.draw, r.replay = true, s.draw_replays
		return r
	end
	table.insert(s.history, { round_no = s.round_no, fight_no = s.fight_no, winner = winner })
	s.points[winner] = s.points[winner] + 1
	if s.points[winner] >= s.points_to_win then
		r.round_over, r.round_winner = true, winner
		s.rounds[winner] = s.rounds[winner] + 1
		for _, p in ipairs(s.participants) do
			if p ~= winner then table.insert(r.losers, p) end
			s.points[p] = 0
		end
		if s.rounds[winner] >= s.rounds_to_win then
			r.match_over, r.match_winner = true, winner
			s.over, s.winner = true, winner
		else
			s.round_no = s.round_no + 1
			s.fights_in_round = 0
		end
	end
	return r
end

-- Test shortcut: `winner` takes the current round outright (it counts as one fight won). Same result as
-- record_fight; nil when `winner` is not in the match.
function M.award_round(s, winner)
	if not M.is_participant(s, winner) then return nil end
	s.points[winner] = math.max(s.points[winner], s.points_to_win - 1)
	return M.record_fight(s, winner)
end

-- A participant left: drop them. If only one remains they win the match. Returns the match winner or nil.
-- A participant left. Returns how many participants remain. (0.3.9: the match controller decides what happens next -
-- it waits a while for someone to join before the last one standing wins; see match_controller check_leavers.)
function M.remove(s, p)
	if not M.is_participant(s, p) then return #s.participants end
	for i, q in ipairs(s.participants) do
		if q == p then table.remove(s.participants, i) break end
	end
	s.points[p], s.rounds[p] = nil, nil
	return #s.participants
end

-- Standings: participants sorted by rounds, then points (ties keep display order).
function M.standings(s)
	local list = {}
	for i, p in ipairs(s.participants) do
		table.insert(list, { id = p, rounds = s.rounds[p], points = s.points[p], order = i })
	end
	table.sort(list, function(a, b)
		if a.rounds ~= b.rounds then return a.rounds > b.rounds end
		if a.points ~= b.points then return a.points > b.points end
		return a.order < b.order
	end)
	return list
end

-- Plain snapshot for the network (match_state message). `results` counts recorded fights (draws included) and
-- `last_winner` is the latest one's winner (false = draw): the clients' orb board animates each new result.
function M.snapshot(s)
	local last = s.history[#s.history]
	return {
		participants = s.participants, points = s.points, rounds = s.rounds, round_no = s.round_no,
		fight_no = s.fight_no, points_to_win = s.points_to_win, rounds_to_win = s.rounds_to_win,
		over = s.over, winner = s.winner or false,
		results = #s.history, last_winner = last and last.winner or false,
	}
end

return M
