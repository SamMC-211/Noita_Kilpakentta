-- HOST side of a single fight (Phases 1-2): picks the arena + spawn slots, broadcasts fight_start with the host's
-- tuning, tracks who is alive, spawns solo sparring enemies, decides the winner, auto-starts the next fight.
-- Phase 3's match_controller (points/rounds/match) will drive this instead of the dev panel.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local util = dofile_once("mods/noita_kilpakentta/files/scripts/core/util.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local registry = dofile_once("mods/noita_kilpakentta/files/scripts/arena/arena_registry.lua")
local loader = dofile_once("mods/noita_kilpakentta/files/scripts/arena/arena_loader.lua")
local sparring = dofile_once("mods/noita_kilpakentta/files/scripts/match/sparring.lua")
local turrets = dofile_once("mods/noita_kilpakentta/files/scripts/match/turrets.lua")
local saws = dofile_once("mods/noita_kilpakentta/files/scripts/arena/saws.lua")
local music = dofile_once("mods/noita_kilpakentta/files/scripts/audio/music.lua")
local pools = dofile_once("mods/noita_kilpakentta/files/scripts/progression/pools.lua")   -- 0.3.20

local H = {
	session = false, n = 0, phase = "idle",       -- idle | countdown | live | over
	start_frame = 0, live_frame = nil, over_frame = nil,
	roster = {}, alive = {}, solo = false, t = nil, arena_id = nil, origin = nil, slots = nil,
	recent = {}, scores = {}, last_result = nil,     -- the sparring enemies live in match/sparring.lua
	used_sites = {},                               -- wild arenas: arena id -> { [site index] = fight n }
	match = nil,                                   -- match fight: { round_no, fight_no } (match_controller)
	on_over = nil,                                 -- match fight: function(app, winner, desc) called at the end
	here = nil,                                    -- wild arena "fight here": { x, y } centre for the NEXT fight only
	auto_next_override = nil, sparring_override = nil,
	client_is_live = nil,                          -- function(n) -> bool (local client reached FIGHT)
	-- 0.3.24 Divine Intervention (perks/divine.lua): the holy bombs of this fight, owner -> { until_frame, x, y,
	-- answered = { peer -> true }, done }. While one is undecided the fight's end waits (user: "Wait for the bomb").
	divine = {},
}
H.DIVINE_WAIT = 60 + 180        -- frames after the fuse: the players' second to answer, the network - then no hit after all

local function count(set)
	local n = 0
	for _ in pairs(set) do n = n + 1 end
	return n
end

local function pick_arena(t, requested)
	if requested then
		local a = registry.get(requested)
		if a then return a end
		log.warn("requested arena '%s' not found", requested)
	end
	if t.arena_fixed and t.arena_fixed ~= "" then
		local a = registry.get(t.arena_fixed)
		if a then return a end
		log.warn("'Always use arena' = '%s' not found - using the pool", t.arena_fixed)
	end
	local pool = registry.filter(config.split_csv(t.arena_tags))
	local candidates = {}
	for _, a in ipairs(pool) do
		if (a.players_max or 4) >= #H.roster then table.insert(candidates, a) end
	end
	if #candidates == 0 then candidates = pool end
	if #candidates == 0 then return nil end
	local fresh = {}
	for _, a in ipairs(candidates) do
		if not util.contains(H.recent, a.id) then table.insert(fresh, a) end
	end
	if #fresh == 0 then
		H.recent = {}
		fresh = candidates
	end
	SetRandomSeed(GameGetFrameNum(), H.n * 7919 + 17)
	local a = fresh[Random(1, #fresh)]
	table.insert(H.recent, a.id)
	return a
end

local function assign_spawns(arena, roster)
	local n = #arena.spawns
	local slots = {}
	if #roster == 2 and n >= 2 then
		local bi, bj, best = 1, 2, -1
		for i = 1, n do
			for j = i + 1, n do
				local a, b = arena.spawns[i], arena.spawns[j]
				local d = (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2
				if d > best then bi, bj, best = i, j, d end
			end
		end
		if H.n % 2 == 0 then bi, bj = bj, bi end
		slots[roster[1]], slots[roster[2]] = bi, bj
	else
		local idx = {}
		for i = 1, n do idx[i] = i end
		util.shuffle(idx, H.n * 31 + 7, GameGetFrameNum())
		for k, peer in ipairs(roster) do slots[peer] = idx[((k - 1) % n) + 1] end
	end
	return slots
end

function H.kill_sparring()
	sparring.kill_all()
end

-- every spawn point no player uses, as world spots, farthest from the (solo) player first; wanted = how many get an
-- enemy (the first ones)
local function sparring_spots(arena)
	local used = {}
	for _, idx in pairs(H.slots or {}) do used[idx] = true end
	local free = {}
	for i = 1, #arena.spawns do
		if not used[i] then table.insert(free, i) end
	end
	local ps = arena.spawns[(H.slots and H.slots[H.roster[1]]) or 1]
	table.sort(free, function(a, b)
		local A, B = arena.spawns[a], arena.spawns[b]
		return (A.x - ps.x) ^ 2 + (A.y - ps.y) ^ 2 > (B.x - ps.x) ^ 2 + (B.y - ps.y) ^ 2
	end)
	local spots = {}
	for k, idx in ipairs(free) do
		local x, y = loader.spawn_world_pos(arena, H.origin[1], H.origin[2], idx)
		spots[k] = { x = x, y = y }
	end
	return spots, math.min(H.t.sparring_max or 8, #free)
end

-- one enemy on every spawn point no player uses (user: solo on a 4-spawn arena = 3 enemies); match/sparring.lua
-- places each one only where the arena has really loaded, keeps it there and in the arena, and tracks its death
function H.spawn_sparring(arena)
	local spots, wanted = sparring_spots(arena)
	if wanted == 0 then
		log.screen("No free spawn point for a sparring enemy on this arena")
		return
	end
	local kinds = {}
	for k = 1, wanted do
		local kind = H.t.sparring_enemy or "shotgunner"
		if kind == "mixed" then
			SetRandomSeed(H.n * 13 + k, GameGetFrameNum())
			kind = config.sparring_enemies[Random(1, #config.sparring_enemies)]
		end
		kinds[k] = kind
	end
	sparring.start(H.n, arena, H.origin[1], H.origin[2], spots, kinds)
	log.info("host: %d sparring enemies queued on %d free spawn points", wanted, #spots)
end

function H.sparring_alive()
	return sparring.alive()
end

-- world positions of the fighters still in this fight (turret targets)
function H.fighter_positions(app)
	local list = {}
	for peer in pairs(H.alive) do
		local e = app.net.peer_entity(peer)
		if e and EntityGetIsAlive(e) then
			local x, y = EntityGetTransform(e)
			table.insert(list, { x, y })
		end
	end
	return list
end

-- here (optional): { x, y } world centre for a wild arena (dev "fight here"); ignored by designed arenas
-- opts (optional, match_controller): { match = {round_no, fight_no}, t = frozen tuning, solo_sparring, on_over,
--   fighters = {peer...} (0.3.9: the match's participants who are here - anyone else watches as a spectator) }
-- Returns true when the fight started.
function H.start_fight(app, requested_arena, here, opts)
	if not app.net.is_host() then
		log.screen("Only the host can start fights")
		return false
	end
	-- 0.3.9 (user choice "block starts until right"): wrong EW lobby setup, a player in an old save, a different
	-- version... - say which, start nothing. (Only what the host starts: the next fight of a running match always goes
	-- ahead - its starters were checked when the match began; latecomers only watch until they are let in.)
	local blocked = not (opts and opts.match) and app.start_blocked and app.start_blocked()
	if blocked then
		log.screen("Can't start: %s", blocked)
		return false
	end
	local t = (opts and opts.t) and config.deep_copy(opts.t) or config.read_tuning()
	-- 0.3.20: the custom perks' numbers and the creatures of Monstrous Return - the host's, fresh for every fight (a
	-- match freezes the rest of its tuning at its start)
	t.perks = config.read_perk_tuning()
	t.creature_pool = pools.load_string(pools.CREATURES)
	if H.auto_next_override ~= nil then t.auto_next = H.auto_next_override end
	if H.sparring_override ~= nil then t.sparring_enabled = H.sparring_override end
	H.match = opts and opts.match or nil
	H.on_over = opts and opts.on_over or nil
	if H.match then
		t.auto_next = false                            -- the match controller decides what comes next
		if opts.solo_sparring then t.sparring_enabled = true end
	end
	H.roster = (opts and opts.fighters) or app.net.roster()
	local arena = pick_arena(t, requested_arena)
	if not arena then
		log.screen("No arenas available - run tools/arena/generate.py --all")
		return false
	end
	H.kill_sparring()
	turrets.stop_firing()                              -- every game removes its own copies (fight_client)
	saws.stop_host()
	H.n = H.n + 1
	H.session = true
	H.t = t
	H.used_sites[arena.id] = H.used_sites[arena.id] or {}
	if here then H.here = here end
	local ox, oy, site = loader.origin_for(H.n, arena, t.placement, H.used_sites[arena.id], loader.is_wild(arena) and H.here or nil)
	H.arena_id, H.origin = arena.id, { ox, oy }
	if site then log.info("host: wild arena %s uses site %s (%s)", arena.id, site, loader.sites_for(arena)[site].biome) end
	H.slots = assign_spawns(arena, H.roster)
	H.alive = {}
	for _, peer in ipairs(H.roster) do H.alive[peer] = true end
	H.divine = {}
	H.solo = (#app.net.roster() == 1)
	H.phase, H.start_frame, H.live_frame, H.over_frame = "countdown", GameGetFrameNum(), nil, nil
	-- 0.3.12: the sparring enemies' spawn points stream in during the countdown, so all of them stand there at FIGHT!
	if H.solo and t.sparring_enabled then
		local spots, wanted = sparring_spots(arena)
		local first = {}
		for k = 1, wanted do first[k] = spots[k] end
		sparring.preload(H.n, first)
	end
	log.info("host: fight %s on %s at %s,%s (%s players)", H.n, arena.id, ox, oy, #H.roster)
	-- kept: the host's state message repeats it to anyone who missed it (scripts/core/app.lua, protocol "state")
	H.payload = { n = H.n, arena = arena.id, ox = ox, oy = oy, slots = H.slots, t = t, solo = H.solo, match = H.match or false,
		music = music.pick_for_fight() or false }      -- 0.3.18: the fight's songs, the same for everyone (audio/music.lua)
	app.net.send(protocol.FIGHT_START, H.payload)
	return true
end

function H.end_fight(app, winner, desc)
	if H.phase ~= "countdown" and H.phase ~= "live" then return end
	H.phase, H.over_frame = "over", GameGetFrameNum()
	sparring.drop_anchors()                             -- nothing more to stream in for this fight
	turrets.stop_firing()                               -- the arena's turrets stop with the fight
	saws.stop_host()                                    -- no more discs (every game removes its own at fight_end)
	local key = winner or ((H.solo and sparring.total() > 0) and "sparring" or "none")
	H.scores[key] = (H.scores[key] or 0) + 1
	H.last_result = desc
	log.info("host: fight %s over - %s", H.n, desc)
	app.net.send(protocol.FIGHT_END, { n = H.n, winner = winner or false, desc = desc, scores = H.scores,
		match = H.match or false })
	if H.on_over then
		local cb = H.on_over
		H.on_over = nil
		log.guard("match: fight over", cb, app, winner or false, desc)
	end
end

function H.check_end(app)
	if H.phase ~= "live" then return end
	local present = {}
	for _, peer in ipairs(app.net.roster()) do present[peer] = true end
	for peer in pairs(H.alive) do
		if not present[peer] then
			H.alive[peer] = nil
			log.info("host: %s left the session", peer)
		end
	end
	-- 0.3.24: a Divine Intervention bomb is still undecided - its kill would bring its owner back into this fight
	if H.divine_pending(app, GameGetFrameNum()) then return end
	local alive_n = count(H.alive)
	if H.solo then
		if alive_n == 0 then
			H.end_fight(app, false, (sparring.total() > 0) and "Sparring partner wins" or "You died")
		elseif sparring.total() > 0 and sparring.remaining() == 0 then          -- every enemy really died
			H.end_fight(app, H.roster[1], "You win!")
		end
	elseif alive_n <= 1 then
		local winner = next(H.alive)
		H.end_fight(app, winner or false, winner and (app.net.peer_name(winner) .. " wins!") or "Draw - nobody survived")
	end
end

-- 0.3.24 Divine Intervention: true while a bomb of this fight has not been decided (a bomb whose answers are late counts
-- as a miss once H.DIVINE_WAIT is up)
function H.divine_pending(app, now)
	local waiting = false
	for owner, b in pairs(H.divine) do
		if not b.done then
			if now <= b.until_frame then
				waiting = true
			else
				b.done = true
				log.warn("host: Divine Intervention - not every player answered about %s's bomb in time: no return",
					app.net.peer_name(owner))
			end
		end
	end
	return waiting
end

-- protocol "divine" (perks/divine.lua): a bomb is down (hold the end), what it did in a player's game (the first hit
-- brings its owner back: alive again here, "revive" to everyone), or every player it could reach answered "missed"
function H.on_divine(app, p, sender)
	if not app.net.is_host() or type(p) ~= "table" or p.n ~= H.n then return end
	if p.k == "bomb" then
		if H.phase ~= "live" then return end
		H.divine[sender] = { until_frame = GameGetFrameNum() + (tonumber(p.f) or 120) + H.DIVINE_WAIT, x = p.x, y = p.y,
			answered = {}, done = false }
		log.info("host: %s's holy bomb is down - the fight's end waits for it", app.net.peer_name(sender))
		return
	end
	if p.k ~= "result" then return end
	local owner = p.owner
	local b = owner ~= nil and H.divine[owner] or nil
	if not b or b.done then return end
	if p.hit then
		b.done = true
		local here = false
		for _, peer in ipairs(app.net.roster()) do
			if peer == owner then here = true end
		end
		if H.phase == "live" and here and not H.alive[owner] then
			H.alive[owner] = true
			local hp = (H.t and H.t.perks and H.t.perks.divine_hp) or 0.5
			log.info("host: %s's holy bomb took %s - %s is back in the fight", app.net.peer_name(owner),
				tostring(p.who or app.net.peer_name(sender)), app.net.peer_name(owner))
			app.net.send(protocol.DIVINE, { k = "revive", n = H.n, peer = owner, x = b.x, y = b.y, hp = hp })
		else
			log.info("host: %s's holy bomb took a life, but no return (%s)", app.net.peer_name(owner),
				H.phase ~= "live" and ("the fight is " .. H.phase) or (not here and "they left") or "they are alive")
		end
	else
		b.answered[sender] = true
		local all = true
		if H.solo then
			all = (sender == owner)                          -- solo: the owner's own game counts the enemies
		else
			for peer in pairs(H.alive) do
				if peer ~= owner and not b.answered[peer] then all = false end
			end
		end
		if all then
			b.done = true
			log.info("host: %s's holy bomb took no life", app.net.peer_name(owner))
		end
	end
	H.check_end(app)
end

function H.on_died(app, payload, sender)
	if not app.net.is_host() or type(payload) ~= "table" or payload.n ~= H.n then return end
	if H.alive[sender] then
		H.alive[sender] = nil
		log.info("host: %s eliminated (%s)", app.net.peer_name(sender), payload.desc or "")
	end
	H.check_end(app)
end

function H.tick(app)
	if not app.net.is_host() then return end
	local now = GameGetFrameNum()
	-- strays: sparring enemies of other fights (or old saves) that streamed back in are removed
	if now % 20 == 0 then sparring.sweep((H.session and H.phase == "live") and H.n or nil, H.session and H.n or nil) end
	if not H.session then return end
	if H.phase == "countdown" then
		local elapsed = now - H.start_frame
		local ok = elapsed >= (H.t.countdown or 3) * 60
		if H.solo and H.client_is_live then ok = ok and H.client_is_live(H.n) end
		if ok or elapsed > ((H.t.countdown or 3) * 60 + 330) then
			H.phase, H.live_frame = "live", now
			if H.solo and H.t.sparring_enabled then H.spawn_sparring(registry.get(H.arena_id)) end
			turrets.start_firing(H.n, now)            -- arenas with a turret (all modes): the host picks the targets
			saws.start_host(H.n, now)                 -- arenas with saw spawners: the host launches the discs
		end
	elseif H.phase == "live" then
		sparring.update(now)
		turrets.host_update(app, now, H.fighter_positions(app))
		saws.host_update(app, now)
		H.check_end(app)
		-- wild arenas: the biome keeps producing creatures (spawners, worms...) - clear them now and then
		local arena = registry.get(H.arena_id)
		if loader.is_wild(arena) and (now - (H.live_frame or now)) % 120 == 60 then
			loader.cleanup_creatures(arena, H.origin[1], H.origin[2])
		end
	elseif H.phase == "over" then
		if H.t.auto_next and not H.match and now - H.over_frame >= (H.t.auto_next_delay or 5) * 60 then H.start_fight(app) end
	end
end

function H.force_end(app)
	H.end_fight(app, false, "Fight ended by host")
end

-- 0.3.9: the fight the host's state message describes - its fight_start payload and phase - or nil
function H.current()
	if not H.session or not H.payload then return nil end
	if H.phase ~= "countdown" and H.phase ~= "live" and H.phase ~= "over" then return nil end
	return H.payload, H.phase
end

function H.stop(app)
	H.kill_sparring()
	turrets.stop_firing()
	saws.stop_host()
	H.session, H.phase = false, "idle"
	H.here, H.match, H.on_over = nil, nil, nil
	app.net.send(protocol.FIGHTS_STOPPED, { n = H.n })
end

function H.status_lines(app)
	if not H.session then return { "No test fights running" } end
	local lines = { string.format("Fight %d on %s - %s", H.n, H.arena_id or "?", H.phase) }
	local names = {}
	for peer in pairs(H.alive) do table.insert(names, app.net.peer_name(peer)) end
	table.insert(lines, "Alive: " .. (#names > 0 and table.concat(names, ", ") or "nobody")
		.. ((H.solo and sparring.total() > 0) and string.format("  | sparring %d alive, %d to beat", sparring.alive(),
			sparring.remaining()) or ""))
	local sc = {}
	for k, v in pairs(H.scores) do
		local label = (k == "sparring" or k == "none") and k or app.net.peer_name(k)
		table.insert(sc, label .. " " .. v)
	end
	if #sc > 0 then table.insert(lines, "Wins: " .. table.concat(sc, ", ")) end
	if H.last_result then table.insert(lines, "Last: " .. H.last_result) end
	return lines
end

return H
