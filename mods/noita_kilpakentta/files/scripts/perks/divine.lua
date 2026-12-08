-- Divine Intervention (0.3.24, custom perk NK_DIVINE - perks/custom_perk_defs.lua). User 2026-12-07: "a custom perk
-- that releases a holy bomb on death, the holy bomb should detonate after 1 second and (granted there are more than 1
-- players left) if the holy bomb kills anyone, you respawn into the arena fight with 50% health ... this should work in
-- the single player testing as well as with other players". Answers: the fight's end waits for the bomb; the game's real
-- holy bomb; back where you fell; once per fight; with Monstrous Return the creature comes first and the bomb drops when
-- it dies; a blow that turns the victim into their own Monstrous Return creature counts; the bomb stays where you fell.
--
-- How it travels (Entangled Worlds decides every hit on a player in that player's own game):
--   1. the owner is eliminated (match/fight_client.lua on_eliminated, BEFORE "died"): protocol "divine" k="bomb" with
--      the spot. Every game loads its own copy of the bomb there (entities/nk_divine_bomb.xml: hangs in place, goes off
--      after the fuse - 2 s, the host's setting), never sent by Entangled Worlds. The host holds the fight's end for it (match/fight_controller.lua) -
--      a 1-on-1 would otherwise be over the moment the owner fell.
--   2. each game's copy goes off. A blow that would eliminate that game's player close to the blast (player/death.lua
--      blame - before Monstrous Return) is the bomb's: credited to the owner, k="result" hit=true. A player it spared
--      answers hit=false a second after the blast. Solo test fights: the owner's own game answers - did a sparring
--      enemy (or a dev enemy) in reach die.
--   3. the host, on the first hit: the owner is alive again and k="revive" goes to everyone; the owner's game brings
--      them back where they fell with the host's share of their max HP and the grace bubble (fight_client.on_revive).
--      Every player answered "missed" (or no answer in time): the hold ends.
-- Once per fight: one bomb, one return - after it the next death is final.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local custom_perks = dofile_once("mods/noita_kilpakentta/files/scripts/perks/custom_perks.lua")
local sparring = dofile_once("mods/noita_kilpakentta/files/scripts/match/sparring.lua")

local D = {
	used_n = nil,          -- the fight whose bomb this game's player has dropped (once per fight)
	bombs = {},            -- owner peer -> { n, owner, x, y, r, born, blast, ent, cands, reported, hit }
	fight = nil,           -- fight_client's fight as of the last frame
	drops = 0, returns = 0, last = "",   -- dev panel
}
D.ID = "NK_DIVINE"
D.FILE = "mods/noita_kilpakentta/files/entities/nk_divine_bomb.xml"
D.FUSE = 120             -- frames from the fall to the blast unless the fight's tuning says otherwise (0.3.25, user:
                         -- "the detonation time on the holy bomb should be upped to 2 seconds"; host setting divine_fuse)
D.ANSWER = 60            -- frames after the blast: a player still standing answers "missed"; until then a lethal blow
                         -- close to the blast is the bomb's
D.REACH_MARGIN = 24      -- px beyond the blast radius that still count (a body's size; a creature's player put back)
D.BOMB_DY = -4           -- the bomb hangs this far above the fallen player's feet
D.RING_EVERY = 3         -- frames between two rounds of the warning ring's sparks
D.RING_POINTS = 28
D.ENEMY_TAGS = { "nk_sparring", "nk_dev_enemy" }   -- solo: the kills that count (players are never in a solo fight)

local function perk_tuning(fight)
	local p = fight and fight.t and fight.t.perks
	if type(p) == "table" then return p end
	return config.read_perk_tuning()
end

local function my_id(app) return app.net.my_peer_id() end

local function in_fight(f, ctx)
	return f ~= nil and not f.watching and not ctx.eliminated and not ctx.spectating
end

-- ------------------------------------------------------------------------------------------- the owner's game
-- match/fight_client.lua on_eliminated, before the trip to the spectators and before "died". True = a bomb is down.
function D.drop(app, fight, player)
	if not custom_perks.has(D.ID) then return false end
	local function no(why)
		log.info("Divine Intervention: no bomb - %s", why)
		return false
	end
	if not fight or fight.phase ~= "live" then return no("the fight is " .. tostring(fight and fight.phase)) end
	if fight.watching then return no("watching this fight") end
	if D.used_n == fight.n then return no("used already this fight") end
	if not putil.alive(player) then return no("no player body") end
	local x, y = EntityGetTransform(player)
	local t = perk_tuning(fight)
	D.used_n = fight.n
	D.drops = D.drops + 1
	D.last = "bomb dropped"
	log.info("Divine Intervention: holy bomb where you fell, %d,%d (fight %s)", x, y, tostring(fight.n))
	-- every game (this one too: handlers run on the sender) loads its copy - D.on_message
	app.net.send(protocol.DIVINE, { k = "bomb", n = fight.n, x = x, y = y, d = t.divine_damage or 8,
		r = t.divine_radius or 180, f = t.divine_fuse or D.FUSE })
	GamePrintImportant("Divine Intervention", "A holy bomb where you fell - if it takes a life, you rise again")
	return true
end

-- ------------------------------------------------------------------------------------------- every game: the bombs
-- the fallen player as the bomb's shooter (the kills are credited to them): their own body in their game, this game's
-- copy of them elsewhere
local function shooter_of(app, owner)
	if owner == my_id(app) then return putil.get_local_player() end
	return app.net.peer_entity(owner)
end

local function spawn(app, owner, p, now)
	local old = D.bombs[owner]
	if old and old.ent and EntityGetIsAlive(old.ent) then putil.kill_quietly(old.ent) end
	local x, y = tonumber(p.x) or 0, tonumber(p.y) or 0
	local r = tonumber(p.r) or 180
	local dmg = tonumber(p.d) or 8
	local fuse = math.max(1, math.floor(tonumber(p.f) or D.FUSE))
	local b = { n = p.n, owner = owner, x = x, y = y + D.BOMB_DY, r = r, born = now, blast = now + fuse, cands = {},
		reported = false, hit = false }
	local e = EntityLoad(D.FILE, b.x, b.y)
	if e and e ~= 0 then
		if app.net.LOCAL_ONLY_TAG then EntityAddTag(e, app.net.LOCAL_ONLY_TAG) end   -- every game has its own
		local pc = EntityGetFirstComponentIncludingDisabled(e, "ProjectileComponent")
		if pc then
			local who = shooter_of(app, owner)
			if who and who ~= 0 and EntityGetIsAlive(who) then
				ComponentSetValue2(pc, "mWhoShot", who)
				ComponentSetValue2(pc, "mEntityThatShot", who)
				local gd = EntityGetFirstComponentIncludingDisabled(who, "GenomeDataComponent")
				if gd then ComponentSetValue2(pc, "mShooterHerdId", ComponentGetValue2(gd, "herd_id")) end
			else
				log.warn("Divine Intervention: no body of %s here - the bomb's kills can't name them (the spot still counts)",
					app.net.peer_name(owner))
			end
			ComponentSetValue2(pc, "lifetime", fuse)        -- the fuse (the file's 120 frames is the default)
			ComponentObjectSetValue2(pc, "config_explosion", "damage", dmg)
			ComponentObjectSetValue2(pc, "config_explosion", "explosion_radius", r)
		end
		b.ent = e
	else
		log.warn("Divine Intervention: the bomb could not be loaded (%s)", D.FILE)
	end
	D.bombs[owner] = b
	log.info("Divine Intervention: %s's holy bomb at %d,%d - %d px, %.0f damage, goes off in %.1f s",
		app.net.peer_name(owner), b.x, b.y, r, dmg * 25, fuse / 60)
end

function D.on_message(app, p, sender)
	if type(p) ~= "table" then return end
	local now = GameGetFrameNum()
	if p.k == "bomb" then
		local f = D.fight
		if not f or p.n ~= f.n or f.phase == "over" then
			log.info("Divine Intervention: %s's bomb is for fight %s - not this game's (%s)", app.net.peer_name(sender),
				tostring(p.n), f and tostring(f.n) or "no fight")
			return
		end
		spawn(app, sender, p, now)
	elseif p.k == "result" then
		if p.hit then
			D.last = string.format("%s's bomb took %s", app.net.peer_name(p.owner), tostring(p.who or app.net.peer_name(sender)))
			log.info("Divine Intervention: %s", D.last)
		else
			log.debug("Divine Intervention: %s's bomb missed in %s's game", app.net.peer_name(p.owner), app.net.peer_name(sender))
		end
	elseif p.k == "revive" then
		D.last = string.format("%s rose again", app.net.peer_name(p.peer))
		if p.peer == my_id(app) then D.returns = D.returns + 1 end
	end
end

-- the solo kills that count: sparring (and dev) enemies in reach of the blast
local function near_enemies(b)
	local out = {}
	for _, tag in ipairs(D.ENEMY_TAGS) do
		for _, e in ipairs(EntityGetInRadiusWithTag(b.x, b.y, b.r + D.REACH_MARGIN, tag) or {}) do
			if EntityGetIsAlive(e) then
				local name = EntityGetName(e)
				table.insert(out, { id = e, name = (name ~= nil and name ~= "") and name or tag })
			end
		end
	end
	return out
end

local function answer(app, b, hit, who)
	b.reported, b.hit = true, hit
	app.net.send(protocol.DIVINE, { k = "result", n = b.n, owner = b.owner, hit = hit, who = who })
end

-- solo, the owner's own game: did an enemy that stood in reach die?
local function solo_check(app, b, now)
	for _, c in ipairs(b.cands) do
		if sparring.died(c.id) or not EntityGetIsAlive(c.id) then
			log.info("Divine Intervention: the bomb took %s (solo)", c.name)
			answer(app, b, true, c.name)
			return
		end
	end
	if now > b.blast + D.ANSWER then
		log.info("Divine Intervention: the bomb took no enemy (%d in reach)", #b.cands)
		answer(app, b, false)
	end
end

-- the warning ring: where the blast will reach, drawn while the fuse burns
local function ring(b, now)
	local age = now - b.born
	if age % D.RING_EVERY ~= 0 then return end
	local spin = age * 0.03
	for i = 1, D.RING_POINTS do
		local a = spin + i / D.RING_POINTS * 2 * math.pi
		GameCreateCosmeticParticle("spark_yellow", b.x + math.cos(a) * b.r, b.y + math.sin(a) * b.r, 1, 0, 0, 0,
			0.12, 0.2, true, true, false, false, 0, 0)
	end
end

-- every frame. ctx = { fight, eliminated, spectating }
function D.update(app, now, ctx)
	local f = ctx.fight
	D.fight = f
	local mine = my_id(app)
	for owner, b in pairs(D.bombs) do
		if not f or f.n ~= b.n or f.phase == "over" then
			-- the fight ended first (or the next one began): no blast after it
			if b.ent and EntityGetIsAlive(b.ent) then putil.kill_quietly(b.ent) end
			D.bombs[owner] = nil
		elseif now < b.blast then
			ring(b, now)
			if f.solo and owner == mine then b.cands = near_enemies(b) end
		elseif not b.reported then
			if owner == mine then
				if f.solo then solo_check(app, b, now) else b.reported = true end   -- with players: their games answer
			elseif now > b.blast + D.ANSWER then
				-- this game's player is still standing (or wasn't in the fight): a miss here
				if in_fight(f, ctx) then
					answer(app, b, false)
				else
					b.reported = true
				end
			end
		elseif now > b.blast + D.ANSWER + 600 then
			D.bombs[owner] = nil
		end
	end
end

-- ------------------------------------------------------------------------------------------- every game: its player
-- death.blame: a blow that would eliminate THIS game's player. Another player's holy bomb that has just gone off in
-- reach takes the credit (the host brings its owner back) - unless the blow is plainly someone else's.
function D.blame(app, player, killer, desc)
	local mine = my_id(app)
	if not putil.alive(player) then return killer, desc end
	local now = GameGetFrameNum()
	local x, y = EntityGetTransform(player)
	for owner, b in pairs(D.bombs) do
		if owner ~= mine and not b.reported and now >= b.blast - 2 and now <= b.blast + D.ANSWER
			and (not killer or killer == owner) then
			local dx, dy = x - b.x, y - b.y
			local reach = b.r + D.REACH_MARGIN
			if dx * dx + dy * dy <= reach * reach then
				local name = app.net.peer_name(owner)
				log.info("Divine Intervention: %s's holy bomb took this player (%s)", name, tostring(desc))
				answer(app, b, true, app.net.peer_name(mine))
				return owner, "killed by " .. name .. "'s holy bomb"
			end
		end
	end
	return killer, desc
end

-- dev panel
function D.status(now)
	local f = D.fight
	local n = 0
	for _ in pairs(D.bombs) do n = n + 1 end
	local has = custom_perks.has(D.ID)
	if not has and n == 0 and D.last == "" then return nil end
	local state = has and ((f and D.used_n == f.n) and "used this fight" or "ready") or "-"
	return string.format("Divine Intervention: %s; bombs here %d; dropped %d, returns %d%s", state, n, D.drops, D.returns,
		D.last ~= "" and ("; " .. D.last) or "")
end

return D
