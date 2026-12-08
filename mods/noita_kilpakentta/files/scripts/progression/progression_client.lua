-- CLIENT side of the progression phase (Phase 5 framework + the Phase 6 spell draft rules), on every player:
-- builds this player's offers, freezes the player while a pick panel is open (user choice), applies the picks,
-- auto-picks just before a pick's time runs out, collects everyone's picks for the summary strip.
--   spells: pick spell_picks (2, +loser bonus) of the offered cards (2 per column); optionally freeze 1 more spell for
--           the next offer (which then shows freeze_penalty fewer spells). 0.3.17 (user: "The first round of drafting
--           should allow for 3 spells to be picked"): a player's first draft of a match takes opening_spell_picks (3).
--           0.3.21 (user: "I want it to be another column in the spell select portion of the draft phase, not its own
--           round"; answer: an item counts as one of your picks): the last column holds items (player/kit.lua): they
--           come back, full, at every fight start; two at most - taking more asks which go (0.3.20 answer "Pick which
--           one to drop"; at the deadline the oldest go). Items can't be frozen.
--   perk / card: pick 1 of 3 (+1 offer for round losers), from the host's perk / upgrade pool (0.3.17); "card" is the
--           upgrade pick - wand upgrades and player upgrades (progression/upgrades.lua)
-- 0.3.21 (user: "have all 3 selection rounds happen in sequence instead of having to wait for all players to be done
-- with a section of the draft before being able to start the next section"): the host sends one "draft" message; this
-- game runs spells -> perk -> upgrade straight after one another, each pick on its own timer from when it opens (answer
-- "Each pick keeps its own timer"). Done with all three, the player is free - their test window starts at once (edit,
-- test-fire, click Ready) while the others finish. The host's "edit" message starts the shared countdown (a player
-- still picking then gets random picks for the rest).
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local loadout = dofile_once("mods/noita_kilpakentta/files/scripts/player/loadout.lua")
local offers = dofile_once("mods/noita_kilpakentta/files/scripts/progression/offers.lua")
local upgrades = dofile_once("mods/noita_kilpakentta/files/scripts/progression/upgrades.lua")
local kit = dofile_once("mods/noita_kilpakentta/files/scripts/player/kit.lua")

local C = {
	kind = nil,            -- nil (no progression) | spells | perk | card (this player's open pick) | edit (all picks made)
	phase = nil,           -- the host's draft payload (deadline on this game's clock)
	t = {},
	step = 0,              -- 0.3.21: which of phase.steps is open
	step_deadline = nil,   -- 0.3.21: this pick's own deadline (this game's clock)
	edit_deadline = nil,   -- 0.3.21: the shared test window's end (nil until the host starts it)
	offers = {}, picked = nil, panel_open = false,
	selected = {},         -- spells: offer index -> true
	freeze = nil,          -- spells: offer index to freeze for the next offer
	picks_allowed = 1,
	frozen_next = nil,     -- spell id carried into the next spell offer (one phase only)
	tier = nil,
	summary = {},          -- peer -> { spells = {names}, perk = {names}, card = {names}, frozen_name, done }
	frozen = false,
	is_loser = false,
	opening = false,       -- spells: this is this player's first draft of the match (opening_spell_picks)
	drafts_done = 0,       -- spell drafts this player has finished in this match (0.3.17)
	swap = nil,            -- 0.3.21: items over the two slots - { spells, items, keep = {id...}, need, marked = {id -> true} }
	AUTO_PICK_EARLY = 30,  -- frames before a pick's deadline at which an undecided player picks at random
}

local STEP_TITLES = { spells = "spells", perk = "perk", card = "upgrade" }

local function set_frozen(player, on)
	if on == C.frozen or not putil.alive(player) then return end
	C.frozen = on
	putil.lock(player, on)
	local inv = EntityGetFirstComponentIncludingDisabled(player, "InventoryGuiComponent")
	if inv then EntitySetComponentIsEnabled(player, inv, not on) end
end

-- the host's frames -> this game's (every game counts its own frames)
local function local_deadline(p)
	if p.deadline_frame and p.host_frame then return GameGetFrameNum() + (p.deadline_frame - p.host_frame) end
	return p.deadline_frame
end

function C.step_count() return C.phase and C.phase.steps and #C.phase.steps or 0 end
function C.step_title(kind) return STEP_TITLES[kind or C.kind] or tostring(kind or C.kind) end

-- opens pick number C.step (or, past the last one, frees the player)
local start_step

local function next_step(app)
	C.step = C.step + 1
	local kind = C.phase and C.phase.steps and C.phase.steps[C.step]
	if not kind then
		-- every pick made: free to move, edit and test while the others finish - this player's test window is on
		C.kind, C.offers, C.panel_open, C.picked, C.swap, C.step_deadline = "edit", {}, false, nil, nil, nil
		set_frozen(putil.get_local_player(), false)
		app.net.send(protocol.PICKED, { kind = "done", phase_no = C.phase and C.phase.phase_no })
		GamePrint("Your picks are done - edit and try your wands, then click Ready")
		return
	end
	start_step(app, kind)
end

start_step = function(app, kind)
	local p = C.phase
	local me = app.net.my_peer_id()
	local player = putil.get_local_player()
	local pools_of = p.pools or {}
	C.kind, C.picked, C.selected, C.freeze, C.swap = kind, nil, {}, nil, nil
	C.step_deadline = GameGetFrameNum() + math.max(5, (p.timers and p.timers[kind]) or 25) * 60
	-- each pick its own seed (offers are deterministic per seed and player)
	local step_phase = { phase_no = p.phase_no, seed = (p.seed or 1) + C.step * 131 }
	local bonus_type = C.t.loser_bonus or "extra_spell_pick"
	local bonus_amount = C.t.loser_bonus_amount or 1
	if kind == "spells" then
		C.offers, C.tier = offers.spell_offer(step_phase, me, C.t, C.frozen_next, pools_of.spells,
			{ items = p.items ~= false, item_pool = pools_of.items, have = kit.drafted })
		C.frozen_next = nil
		-- the first draft of the match (the opening one, or a newcomer's first) takes opening_spell_picks
		C.opening = C.drafts_done == 0
		local base = C.opening and (C.t.opening_spell_picks or 3) or (C.t.spell_picks or 2)
		C.picks_allowed = base + ((C.is_loser and bonus_type == "extra_spell_pick") and bonus_amount or 0)
		C.picks_allowed = math.min(C.picks_allowed, #C.offers)
	else
		local extra = (C.is_loser and bonus_type == "extra_offer_per_category") and 1 or ((C.is_loser and 1) or 0)
		C.offers = offers.generate(kind, step_phase, me, C.t, extra, pools_of[kind], player)
		C.picks_allowed = 1
	end
	if #C.offers == 0 then
		-- nothing to offer (an empty pool): on to the next pick
		log.info("pick %s: nothing to offer - skipped", kind)
		app.net.send(protocol.PICKED, { kind = kind, ids = {}, names = {}, phase_no = p.phase_no })
		next_step(app)
		return
	end
	C.panel_open = true
	set_frozen(player, true)
end

function C.on_phase(app, p, t)
	if type(p) ~= "table" then return end
	local q = {}                          -- a copy: the payload table may still be on its way to the other players
	for k, v in pairs(p) do q[k] = v end
	q.deadline_frame = local_deadline(p)
	q.host_frame = nil
	if q.kind == "draft" then
		C.phase, C.t, C.summary, C.step, C.edit_deadline = q, t or {}, {}, 0, nil
		local me = app.net.my_peer_id()
		C.is_loser = false
		for _, l in ipairs(q.losers or {}) do
			if l == me then C.is_loser = true end
		end
		next_step(app)
	elseif q.kind == "edit" then
		-- the shared test window: its countdown starts now. Still picking? The rest is picked at random.
		C.edit_deadline = q.deadline_frame
		if C.kind and C.kind ~= "edit" then
			log.info("the draft's time is up - your remaining picks are made at random")
			C.finish_all(app)
		end
		if C.kind ~= "edit" then C.kind = "edit" end
	end
end

-- spells: toggle an offer in / out of the selection
function C.toggle(i)
	if C.kind ~= "spells" or C.picked or C.swap or not C.offers[i] then return end
	if C.selected[i] then
		C.selected[i] = nil
		return
	end
	local n = 0
	for _ in pairs(C.selected) do n = n + 1 end
	if n >= C.picks_allowed then return end
	C.selected[i] = true
	if C.freeze == i then C.freeze = nil end
end

function C.toggle_freeze(i)
	if C.kind ~= "spells" or C.picked or C.swap or not C.offers[i] or C.selected[i] then return end
	if C.offers[i].item then return end                -- 0.3.21: items can't be frozen
	if C.t.freeze_enabled == false then return end
	C.freeze = (C.freeze == i) and nil or i
end

function C.selected_count()
	local n = 0
	for _ in pairs(C.selected) do n = n + 1 end
	return n
end

-- one pick done: everyone sees it, then the next pick opens at once
local function finish(app, ids, names, frozen_id, frozen_name)
	app.net.force_update_inventory()
	app.net.send(protocol.PICKED, { kind = C.kind, ids = ids, names = names, frozen = frozen_id or false,
		frozen_name = frozen_name or false, phase_no = C.phase and C.phase.phase_no })
	log.info("picked %s: %s%s", tostring(C.kind), table.concat(ids, ","), frozen_id and (" (froze " .. frozen_id .. ")") or "")
	C.panel_open = false
	next_step(app)
end

-- spells: give the chosen spells and items. drops = the drafted items given up for the new ones
local function apply_spells(app, spells, items, keep)
	local player = putil.get_local_player()
	if not putil.alive(player) then return end
	local ids, names = {}, {}
	local spell_ids = {}
	for _, o in ipairs(spells) do
		table.insert(spell_ids, o.id)
		table.insert(ids, o.id)
		table.insert(names, o.name)
	end
	if #spell_ids > 0 then loadout.give_spells(player, spell_ids) end
	if #items > 0 then
		local new = {}
		for _, o in ipairs(items) do
			table.insert(new, o.id)
			table.insert(ids, o.id)
			table.insert(names, o.name)
		end
		kit.set_drafted(app, player, keep or kit.drafted, new)
	end
	local fr = C.freeze and C.offers[C.freeze] or nil
	C.frozen_next = fr and fr.id or nil
	C.picked = ids
	C.drafts_done = C.drafts_done + 1
	finish(app, ids, names, fr and fr.id, fr and fr.name)
end

-- spells: confirm the selection (items beyond the two slots: first ask which go - C.choose_drop)
function C.confirm(app)
	if C.kind ~= "spells" or C.picked or C.swap then return end
	if C.selected_count() < C.picks_allowed then return end
	local spells, items = {}, {}
	for i, o in ipairs(C.offers) do
		if C.selected[i] then table.insert(o.item and items or spells, o) end
	end
	local over = #kit.drafted + #items - kit.MAX_DRAFTED
	if #items > 0 and over > 0 then
		-- the ones on the table: what you hold, then the new ones; click `need` of them to give up
		local cands = {}
		for _, id in ipairs(kit.drafted) do table.insert(cands, { id = id, held = true }) end
		for _, o in ipairs(items) do table.insert(cands, { id = o.id, held = false }) end
		C.swap = { spells = spells, items = items, cands = cands, need = over, marked = {} }
		return
	end
	apply_spells(app, spells, items, nil)
end

-- 0.3.21: the slots are full - mark candidate k to give up (again: unmark); nil = back to the cards. With `need`
-- marked, the selection is applied.
function C.choose_drop(app, k)
	local s = C.swap
	if not s then return end
	if not k then
		C.swap = nil
		return
	end
	local c = s.cands[k]
	if not c then return end
	s.marked[k] = (not s.marked[k]) or nil
	local n = 0
	for _ in pairs(s.marked) do n = n + 1 end
	if n < s.need then return end
	-- the held ones not given up, oldest first; the new ones not given up are taken
	local keep, items = {}, {}
	for i, cand in ipairs(s.cands) do
		if not s.marked[i] then
			if cand.held then table.insert(keep, cand.id) end
		end
	end
	for _, o in ipairs(s.items) do
		local given_up = false
		for i, cand in ipairs(s.cands) do
			if s.marked[i] and not cand.held and cand.id == o.id then given_up = true end
		end
		if not given_up then table.insert(items, o) end
	end
	C.swap = nil
	apply_spells(app, s.spells, items, keep)
end

-- perk / card: pick offer i
function C.choose(app, i)
	local o = C.offers[i]
	if not o or C.picked or C.kind == "spells" or C.kind == "edit" then return end
	local player = putil.get_local_player()
	if not putil.alive(player) then return end
	C.picked = { o.id }
	if C.kind == "perk" then
		dofile_once("data/scripts/perks/perk.lua")
		perk_pickup(0, player, o.id, true, false, true)
	elseif C.kind == "card" then
		upgrades.apply(app, player, o.id)                -- a wand upgrade (every wand) or a player upgrade (0.3.17)
	end
	finish(app, { o.id }, { o.name })
end

-- the open pick, made at random (time's up). Items over the slots: the oldest held ones go.
local function auto_pick(app, now)
	if not C.kind or C.kind == "edit" or C.picked or #C.offers == 0 then return end
	SetRandomSeed(now, #C.offers + C.step * 17)
	if C.kind == "spells" then
		if C.swap then
			local s = C.swap
			for k, c in ipairs(s.cands) do
				local n = 0
				for _ in pairs(s.marked) do n = n + 1 end
				if n >= s.need or not C.swap then break end
				if c.held and not s.marked[k] then C.choose_drop(app, k) end
			end
			if C.swap then                                  -- still short: give up new ones too
				for k in ipairs(C.swap.cands) do
					if C.swap and not C.swap.marked[k] then C.choose_drop(app, k) end
				end
			end
			return
		end
		local guard = 0
		while C.selected_count() < C.picks_allowed and guard < 200 do
			C.toggle(Random(1, #C.offers))
			guard = guard + 1
		end
		C.freeze = nil
		C.confirm(app)
		if C.swap then auto_pick(app, now) end
	else
		C.choose(app, Random(1, #C.offers))
	end
end

-- the host's draft time is up (or Skip): every pick still open is made at random, now
function C.finish_all(app)
	local now = GameGetFrameNum()
	local guard = 0
	while C.kind and C.kind ~= "edit" and guard < 10 do
		auto_pick(app, now + guard)
		guard = guard + 1
	end
end

function C.on_picked(app, p, sender)
	if type(p) ~= "table" or sender == nil then return end
	local s = C.summary[sender] or {}
	C.summary[sender] = s
	if p.kind == "done" then
		s.done = true
	elseif p.kind then
		s[p.kind] = p.names or {}
		if p.frozen_name then s.frozen_name = p.frozen_name end
	end
end

-- progression finished (next fight starts) or the match ended
function C.close(app)
	C.kind, C.phase, C.offers, C.panel_open, C.picked = nil, nil, {}, false, nil
	C.selected, C.freeze, C.swap, C.step, C.step_deadline, C.edit_deadline = {}, nil, nil, 0, nil, nil
	set_frozen(putil.get_local_player(), false)
end

-- a new match (or this player joins a running one with the starting loadout): no freeze carried over, and the next
-- draft is his first (opening_spell_picks)
function C.reset_match()
	C.frozen_next = nil
	C.drafts_done = 0
end

-- every frame
function C.update(app, now)
	if not C.kind or C.kind == "edit" then return end
	local player = putil.get_local_player()
	if C.panel_open and not C.picked then
		set_frozen(player, true)
		if C.step_deadline and now >= C.step_deadline - C.AUTO_PICK_EARLY then
			auto_pick(app, now)
			GamePrint("Time's up - picked at random")
		end
	end
end

return C
