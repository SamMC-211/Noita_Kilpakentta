-- HOST side of the progression phase (Phase 5; GAME_DESIGN.md §6, user choices 2026-12-02).
-- 0.3.21 (user 2026-12-07: "change the drafting to have all 3 selection rounds happen in sequence instead of having to
-- wait for all players to be done with a section of the draft before being able to start the next section. Players were
-- starting to edit their wands while waiting for a player to be done with a section only to drop a spell in the middle
-- of editing when the next portion of the draft was finally able to trigger"): two stages, not one per pick -
--   draft  every player goes through the spell draft -> perk -> upgrade at their own pace, each pick on its own timer
--          (answer: "Each pick keeps its own timer"; progression/progression_client.lua runs the sequence). A player who
--          is done is free: their test window starts at once (they can edit and click Ready). The draft stage ends
--          when everyone is done - or at the latest when all three timers (+ a moment) have run out.
--   edit   the test window: ends when everyone is Ready (Ready clicked early counts), at most edit_window seconds
--          from the moment the LAST player finished picking.
-- The host's pools for all three picks (and the item column of the spell draft, 0.3.21) travel with the draft message.
-- Runs in the shared waiting room. Losers of the last round get the bonus; the opening phase has none.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local mclient = dofile_once("mods/noita_kilpakentta/files/scripts/match/match_client.lua")
local spell_pool = dofile_once("mods/noita_kilpakentta/files/scripts/progression/spell_pool.lua")
local pools = dofile_once("mods/noita_kilpakentta/files/scripts/progression/pools.lua")

local P = {
	active = false, kind = nil, deadline = 0, phase_no = 0, round_no = 0,
	losers = {}, seed = 0, t = nil, on_done = nil,
	done = {},             -- draft stage: peer -> true once all their picks are made
}

P.STEPS = { "spells", "perk", "card" }
P.GRACE = 4               -- seconds past the three timers before the draft stage ends regardless (auto-picks travel)

-- the three picks' timers (seconds), the host's
local function timers(t)
	return { spells = t.timer_spell_pick or 45, perk = t.timer_perk_pick or 25, card = t.timer_card_pick or 25 }
end

-- the host's pools, read fresh at every draft (edits apply from the next one)
local function current_pools()
	return {
		spells = spell_pool.load_string(),
		perk = pools.load_string(pools.PERKS),
		card = pools.load_string(pools.UPGRADES),
		items = pools.load_string(pools.ITEMS),      -- 0.3.21: the spell draft's item column
	}
end

local function everyone(app, set)
	for _, peer in ipairs(app.net.roster()) do
		if not set[peer] then return false end
	end
	return true
end

local function begin_draft(app)
	local now = GameGetFrameNum()
	local tm = timers(P.t)
	P.kind, P.done = "draft", {}
	P.deadline = now + (tm.spells + tm.perk + tm.card + P.GRACE) * 60
	mclient.ready = {}                     -- nobody is Ready yet (a player's own test window starts when they are done)
	app.net.send(protocol.PHASE, { kind = "draft", phase_no = P.phase_no, round_no = P.round_no, losers = P.losers,
		deadline_frame = P.deadline, host_frame = now, seed = P.seed + P.phase_no * 7919, steps = P.STEPS, timers = tm,
		pools = current_pools(), items = P.t.item_pick ~= false })
	log.info("host: draft %s - spells, perk, upgrade in sequence for everyone (at most %d s)", P.phase_no,
		tm.spells + tm.perk + tm.card)
end

local function begin_edit(app, why)
	local now = GameGetFrameNum()
	P.kind = "edit"
	P.deadline = now + (P.t.edit_window or 60) * 60
	app.net.send(protocol.PHASE, { kind = "edit", phase_no = P.phase_no, round_no = P.round_no,
		deadline_frame = P.deadline, host_frame = now })
	log.info("host: test window (%s)", why)
end

local function finish(app)
	P.active, P.kind = false, nil
	app.net.send(protocol.PHASE, { kind = "done", phase_no = P.phase_no })
	if P.on_done then
		local cb = P.on_done
		P.on_done = nil
		log.guard("progression done", cb, app)
	end
end

-- opts: { phase_no, round_no, losers = {peer...}, seed, t, on_done = function(app) }
function P.start(app, opts)
	P.active = true
	P.phase_no, P.round_no = opts.phase_no or 1, opts.round_no or 1
	P.losers, P.seed, P.t, P.on_done = opts.losers or {}, opts.seed or 1, opts.t or {}, opts.on_done
	log.info("host: progression phase %s (losers: %s)", P.phase_no, #P.losers)
	begin_draft(app)
end

-- every pick message: the last one of a player ("done") counts here
function P.on_picked(app, p, sender)
	if not P.active or type(p) ~= "table" or P.kind ~= "draft" then return end
	if p.kind == "done" and (p.phase_no == nil or p.phase_no == P.phase_no) then P.done[sender] = true end
end

-- host, every frame
function P.tick(app)
	if not P.active then return end
	local now = GameGetFrameNum()
	if P.kind == "draft" then
		if everyone(app, P.done) then
			begin_edit(app, "everyone has picked")
		elseif now >= P.deadline then
			begin_edit(app, "the draft's time is up - the rest is picked at random")
		end
	elseif P.kind == "edit" then
		if everyone(app, mclient.ready) or now >= P.deadline then finish(app) end
	end
end

-- host (Skip): the draft - everyone's remaining picks are made at random - or the test window, ends now
function P.skip(app)
	if P.active then P.deadline = GameGetFrameNum() end
end

function P.abort()
	P.active, P.on_done, P.kind = false, nil, nil
end

return P
