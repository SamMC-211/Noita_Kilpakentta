-- CLIENT side of a match (Phase 3), on every player (host included): ready flags, the score snapshot for the HUD,
-- round breaks and the match end (back to the waiting room). Match-start hooks run here too (Phase 4 loadout).
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")

local C = {
	phase = "idle",       -- idle | match (fights running) | round_break | match_over
	ready = {},           -- peer -> true
	match = nil,          -- scoring snapshot (participants, points, rounds, round_no, fight_no, points_to_win, ...)
	round = nil,          -- last round_end payload
	result = nil,         -- match_end payload
	seed = 0, t = nil, solo = false,
	deadline = nil,       -- round break: frame the next fight starts at the latest
	on_start_hooks = {},  -- function(app, payload) run at match start (loadout, Phase 4)
	return_to_lobby = nil -- function(app), set by app.lua (fight_client.return_to_lobby)
}

function C.in_match()
	return C.phase ~= "idle" and C.phase ~= "match_over"
end

-- in the waiting room right now? (no match, a round break, or the match is over)
function C.waiting()
	return C.phase ~= "match"
end

function C.set_ready(app, v)
	app.net.send(protocol.READY, { ready = v == true })
end

function C.on_ready(app, p, sender)
	if type(p) == "table" then C.ready[sender] = p.ready == true end
end

function C.on_match_start(app, p)
	if type(p) ~= "table" then return end
	C.phase, C.ready, C.match, C.round, C.result = "match", {}, p.snapshot, nil, nil
	C.seed, C.t, C.solo = p.seed or 0, p.t, p.solo == true
	for _, fn in ipairs(C.on_start_hooks) do log.guard("match start hook", fn, app, p) end
	GamePrintImportant("The match begins", string.format("first to %d orbs - %d fight wins complete an orb",
		p.snapshot and p.snapshot.rounds_to_win or 0, p.snapshot and p.snapshot.points_to_win or 0))
	log.info("match start (seed %s)", tostring(C.seed))
end

function C.on_match_state(app, p)
	if type(p) == "table" then C.match = p end
end

-- 0.3.9 (match/sync.lua): the host runs a match this game doesn't know about - it joined late or restarted. It gets
-- the orb rows and the match phase now; it plays from the next draft on (the host lets it in, protocol "loadout").
function C.join_running(app, m)
	if type(m) ~= "table" then return end
	C.phase, C.match, C.seed = "match", m.snapshot or C.match, m.seed or C.seed
	log.info("match: following the host's running match (seed %s)", tostring(m.seed))
end

-- a match fight starts (from fight_start's `match` field)
function C.on_fight_start(app, p)
	if type(p) == "table" and p.match then C.phase = "match" end
end

local function name_of(app, id)
	if id == "sparring" then return "The sparring enemies" end
	if not id then return "Nobody" end
	return app.net.peer_name(id)
end
C.name_of = name_of

-- 0.3.5: no trip to the waiting room here - the orb board shows the completed orb first; the draft's first phase
-- message (PHASE, round_result_delay s later) brings everyone to the waiting room (app.lua).
function C.on_round_end(app, p)
	if type(p) ~= "table" then return end
	C.phase, C.ready, C.round, C.match, C.deadline = "round_break", {}, p, p.snapshot or C.match, p.deadline_frame
	log.info("round %s won by %s", tostring(p.round_no), tostring(p.winner))
end

-- 0.3.5: a won match shows the final orb board first; ui/transition.lua takes everyone to the waiting room after it
-- (a stopped match goes there at once).
function C.on_match_end(app, p)
	if type(p) ~= "table" then return end
	C.phase, C.ready, C.result, C.match = "match_over", {}, p, p.snapshot or C.match
	if not p.winner then GamePrintImportant("Match stopped", p.reason or "") end
end

-- 0.3.17: the host continued the finished match (match_controller.extend_match) - everyone keeps everything, the
-- round's draft follows right away
function C.on_match_extend(app, p)
	if type(p) ~= "table" then return end
	C.phase, C.ready, C.result, C.match = "round_break", {}, nil, p.snapshot or C.match
	C.round = { round_no = (p.snapshot and p.snapshot.round_no or 2) - 1, winner = p.winner or false, losers = p.losers or {} }
	GamePrintImportant("The match goes on", string.format("first to %d orbs", tonumber(p.rounds_to_win) or 0))
	log.info("match goes on: first to %s orbs", tostring(p.rounds_to_win))
end

return C
