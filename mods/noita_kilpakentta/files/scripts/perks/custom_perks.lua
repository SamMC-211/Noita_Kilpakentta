-- What the mod's own perks do (0.3.20, perks/custom_perk_defs.lua; user 2026-12-07, "Custom Perks"). The perks
-- themselves are plain entries in the game's perk list; this file, run every frame by the app, gives them their
-- effect. Each game handles its own player; what the others must see or feel travels as protocol "perk_fx".
--
-- Monstrous Return (NK_COMEBACK; answer: the creature until it dies):
--   * once per fight, a blow that would eliminate this player instead turns them into a creature from the host's pool
--     (the strongest of the game's chaotic-polymorph creatures by default; pool editor: right click the perk). It is
--     the game's own polymorph (no time limit): Entangled Worlds shows the creature to the others and sends its
--     attacks, the creature has its own HP, and player/polymorph.lua keeps it until it dies (or the fight ends). Its
--     killing blow then eliminates the player as usual, with the kill to whoever struck it.
--   * the pool editor's "Try" turns you into a creature of the list in the waiting room, for the game's normal
--     polymorph time (10 s): M.preview.
--   * 0.3.31, the clock (user: "the player has 30 seconds to kill another player upon killing another player their timer
--     for staying as a monster gets extended another 30 seconds, if their timer runs out they die, if all players die
--     while the monster is still alive then the player that is the monster wins the round"; answers: eliminations count,
--     two monsters fight on): from the moment the creature appears it has comeback_frames (host's, 30 s). Every player
--     it knocks out of the fight adds comeback_bonus (30 s) - this game hears of it from the "died" message (its killer
--     is us). A Divine Intervention victim counts (it was knocked out, even if its bomb brings it back); a blow that only
--     turns someone into their own creature is no elimination, so it doesn't. Solo: a sparring enemy's death counts.
--     When the time is up the creature goes and the player is eliminated (their holy bomb drops, if they have one). The
--     win needs nothing new: the creature is still "alive" for the host (fight_controller), so if everyone else falls
--     it is the last one standing; two creatures fight on until one is left (or both run out: a draw).
-- Child of the Deep (NK_AQUATIC):
--   * the perk itself (perk_list_append.lua) stops drowning and lowers the swim drag (about twice as fast in water);
--     in water this game pushes its player on in the direction held (host's speed setting);
--   * in water during a live fight, tentacles (the game's Tentacles perk projectile) lash at every enemy within reach,
--     each one every few seconds. Hits are decided in the victim's own game (Entangled Worlds), so every game does the
--     lashing on its own: this game's player lashes at the copies of the others here (and at sparring enemies), and
--     every other game's copy of this player lashes at THAT game's player - the "water" state travels as perk_fx.
-- Mending Sigil (NK_STILLNESS; answer: moving or casting resets it, repeatable, hits don't):
--   * standing still for a moment raises the Shield perk's shield and starts drawing a big sigil outward under the
--     player; when it is complete (host's setting, 8 s) the player heals to full, and it starts over. Moving or casting
--     breaks it. Every game draws the sigil (and the shield's look) on its copy of the player - perk_fx "sigil".
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local polymorph = dofile_once("mods/noita_kilpakentta/files/scripts/player/polymorph.lua")
local pools = dofile_once("mods/noita_kilpakentta/files/scripts/progression/pools.lua")
local offers = dofile_once("mods/noita_kilpakentta/files/scripts/progression/offers.lua")
local sparring = dofile_once("mods/noita_kilpakentta/files/scripts/match/sparring.lua")   -- 0.3.31: solo kills

local M = {
	fight = nil,           -- fight_client's fight this frame (nil outside fights)
	-- 0.3.31 Monstrous Return's clock: { n, until_frame, kills, id, spar_left } while this game's player is the creature
	monster = nil,
	timeout = nil,         -- { n, since }: the time ran out - eliminate the player once they are back in their body
	quiet_n = nil,         -- the fight whose "no comeback" note is not shown (the clock ran out: said already)
	feed = nil,            -- function(text): the fight's kill feed (app.lua sets it: match/fight_client.lua)
	remote = {},           -- peer -> { water = frame of the last "on" | nil, sigil = { t0, dur, ent, shield } | nil,
	                       --           next_lash = frame }
	sigil = nil,           -- this game's own channel: { t0, dur, ent, shield }
	still_frames = 0, last_x = nil, last_y = nil,
	water_on = false, water_sent = -9999,
	next_lash = {},        -- target entity -> frame (this game's own lashes)
	heals = 0, lashes = 0, -- dev panel
}
-- 0.3.22: the polymorph effects are per creature (creature catalog pe / re, tools/data/build_catalogs.py)
M.COMEBACK_CHECK = 90                  -- frames: a comeback creature that hasn't appeared by then -> eliminated after all
M.LOAD_DELAY = 2                       -- 0.3.26: frames between the killing blow and loading the polymorph (see try_comeback)
M.LOAD_TRIES = 3                       -- 0.3.26: the polymorph is loaded again if the game dropped it, up to this many times
M.RETRY_EVERY = 15                     -- frames between those tries
M.SIGIL_FILE = "mods/noita_kilpakentta/files/entities/nk_sigil.xml"
M.SIGIL_BANDS = 16                     -- the sigil is drawn outward in this many rings (tools/ui/make_perk_gfx.py)
M.SHIELD_FILE = "data/entities/misc/perks/shield.xml"
M.TENTACLE_FILE = "data/entities/misc/perks/revenge_tentacle_tentacle.xml"
M.TENTACLE_SPEED = 900                 -- as the game's Tentacles perk shoots it
M.GRACE = 20                           -- frames standing still before the sigil starts
M.STILL_EPS = 0.35                     -- px per frame that still counts as standing still
M.WATER_REFRESH = 120                  -- frames: "still in water" repeated (a missed message heals itself)
M.WATER_STALE = 300                    -- frames without a refresh: the other player left the water
M.PREVIEW_FRAMES = 600                 -- the game's normal polymorph time (data/entities/misc/effect_polymorph.xml)
M.PUSH = 7                             -- px/s added per frame in water at +100 % (Child of the Deep)
M.SWIM_MAX = 120                       -- px/s top speed in water at +0 % (x (1 + speed setting))

-- ------------------------------------------------------------------------------------------- helpers
function M.count(id)
	return tonumber(GlobalsGetValue("PERK_PICKED_" .. id .. "_PICKUP_COUNT", "0")) or 0
end

function M.has(id) return M.count(id) > 0 end

local function tuning(fight)
	local p = fight and fight.t and fight.t.perks
	if type(p) == "table" then return p end
	return config.read_perk_tuning()
end

local function local_only(app, e)
	if e and e ~= 0 and app.net.LOCAL_ONLY_TAG then EntityAddTag(e, app.net.LOCAL_ONLY_TAG) end
end

local function kill(e)
	if e and e ~= 0 and EntityGetIsAlive(e) then EntityKill(e) end
end

-- the game's shoot_projectile (data/scripts/lib/utilities.lua), without loading that file
local function shoot(who, file, x, y, vx, vy)
	local e = EntityLoad(file, x, y)
	if not e or e == 0 then return nil end
	GameShootProjectile(who, x, y, x + vx, y + vy, e, false)
	local pc = EntityGetFirstComponentIncludingDisabled(e, "ProjectileComponent")
	if pc then
		ComponentSetValue2(pc, "mWhoShot", who)
		local gd = EntityGetFirstComponentIncludingDisabled(who, "GenomeDataComponent")
		if gd then ComponentSetValue2(pc, "mShooterHerdId", ComponentGetValue2(gd, "herd_id")) end
	end
	local vc = EntityGetFirstComponentIncludingDisabled(e, "VelocityComponent")
	if vc then ComponentSetValue2(vc, "mVelocity", vx, vy) end
	return e
end

-- ------------------------------------------------------------------------------------------- Monstrous Return
-- a creature id from the host's pool (the fight's tuning carries it), or nil when the pool is empty
local function pick_creature(fight)
	local o = pools.parse(fight and fight.t and fight.t.creature_pool or "")
	local ids = {}
	for id, c in pairs(offers.all_creatures()) do
		if pools.is_on(o, id, pools.creature_default(c)) then table.insert(ids, id) end
	end
	if #ids == 0 then return nil end
	table.sort(ids)
	SetRandomSeed(GameGetFrameNum(), #ids * 977 + (fight and fight.n or 0))
	return ids[Random(1, #ids)]
end

-- the game's own polymorph, from one of our per-creature effect files; returns true when the effect is on.
-- 0.3.22 (user: "clicking 'Try' on any enemy is only making me a sheep instead of the chosen enemy"; "after dying I
-- didn't come back as a monster"): the game polymorphs the moment the effect is loaded, so the target must be in the
-- file - it used to be set afterwards, and every polymorph became the file's default, a sheep (also the comeback's,
-- which then died at once of the same damage).
-- 0.3.23 (user: "After dying in a test match I still did not come back"): the protection goes at once now
-- (player_util), and whatever still protects is logged - a drafted perk that protects from polymorph is the player's own
-- pick and stays, so the polymorph can't take (the caller says why).
local function polymorph_into(player, effect_file)
	local removed = putil.remove_polymorph_protection(player)
	local perk, other = putil.polymorph_protection_left(player)
	if perk > 0 or other > 0 then
		log.warn("polymorph: still protected after removing %d (%d from a drafted perk, %d other)", removed, perk, other)
		if perk > 0 then return false, "a perk you picked protects you from polymorph" end
	end
	local eff = effect_file and LoadGameEffectEntityTo(player, effect_file)
	if not eff or eff == 0 then
		log.warn("polymorph effect could not be loaded (%s)", tostring(effect_file))
		putil.ensure_polymorph_protection(player)
		return false, "the polymorph effect could not be loaded"
	end
	log.info("polymorph: %s loaded (protection removed: %d)", tostring(effect_file), removed)
	return true
end

-- what the body looks like to the polymorph (on screen and in the log when a comeback fails)
local function body_report(player)
	if not putil.alive(player) then return "no body" end
	local hp, max_hp = putil.get_hp(player)
	local perk, other = putil.polymorph_protection_left(player)
	return string.format("HP %.0f/%.0f, polymorph effects on you %d, polymorph protections %d (perk) + %d, all-protection %d",
		hp * 25, max_hp * 25, GameGetGameEffectCount(player, "POLYMORPH"), perk, other,
		GameGetGameEffectCount(player, "PROTECTION_ALL"))
end

-- death.intercept: a blow that would eliminate this game's player. True = they came back as a creature instead.
-- 0.3.23: every reason not to is logged ("Monstrous Return: no comeback - ..."), when the player has the perk.
-- 0.3.26 (user: "If the monstrous return is the only perk I have then it is still not triggering on death"): the comeback
-- now runs like the waiting room's Try, which works. The body is healed out of its dying state (a killing blow leaves it at
-- 1 HP) and takes no damage while it turns (Globals nk_turning_until, player/damage_hook.lua); the polymorph is loaded a
-- couple of frames later (M.update), from the same effect file as Try (600 frames - player/polymorph.lua keeps topping it
-- up while the comeback lasts), and loaded again if the game dropped it. Every step is on screen, not only in the log:
-- the release game (noita.exe) never writes the mod's log lines anywhere.
function M.try_comeback(app, player, killer, desc)
	if not M.has("NK_COMEBACK") then return false end
	local f = M.fight
	local function no(why)
		log.screen("Monstrous Return: no comeback - %s", why)
		return false
	end
	if not f then return no("no fight running") end
	if f.phase ~= "live" then return no("the fight is " .. tostring(f.phase)) end
	if f.watching then return no("watching this fight") end
	if polymorph.comeback_n == f.n then                       -- once per fight
		if M.failed_n == f.n or M.quiet_n == f.n then return false end   -- failed just now / time ran out: said already
		return no("used already this fight")
	end
	if not putil.alive(player) then return no("no player body (a creature already?)") end
	local id = pick_creature(f)
	local c = id and offers.all_creatures()[id]
	if not c then return no("the host's creature pool is empty") end
	if not c.pe or c.pe == "" then return no("no polymorph file for " .. tostring(id)) end
	local now = GameGetFrameNum()
	polymorph.comeback_n = f.n                                -- player/polymorph.lua keeps this creature
	putil.heal_full(player)                                   -- out of the dying state (the body comes back only to fall)
	GlobalsSetValue("nk_turning_until", tostring(now + M.COMEBACK_CHECK))   -- no damage while it turns
	-- the creature must show up within a moment; if it doesn't, the elimination goes ahead (M.update)
	M.pending = { load_at = now + M.LOAD_DELAY, until_frame = now + M.COMEBACK_CHECK, killer = killer, desc = desc,
		id = id, file = c.pe, tries = 0, next_try = 0, since = now }
	M.turning_until = M.pending.until_frame               -- 0.3.25: see M.turning
	local name = offers.creature_name(id)
	local t = tuning(f)
	GamePrintImportant("Monstrous Return", string.format("You rise again as %s - %d s to take a life (+%d s for each)",
		name, math.floor((t.comeback_frames or 1800) / 60 + 0.5), math.floor((t.comeback_bonus or 1800) / 60 + 0.5)))
	log.info("Monstrous Return: %s (instead of %s) - %s", id, tostring(desc), body_report(player))
	return true
end

-- 0.3.25: a comeback has just started - the player's body is being swapped for the creature (until the creature's first
-- frame). Blows on the body meanwhile (core/app.lua) are not a death: the comeback has happened already.
function M.turning(now)
	return M.turning_until ~= nil and (now or GameGetFrameNum()) <= M.turning_until
end

-- the pool editor's "Try": this creature for the normal polymorph time, in the waiting room. ok, why
function M.preview(app, id)
	local c = offers.all_creatures()[id]
	if not c then return false, "unknown creature" end
	if M.fight then return false, "only in the waiting room" end
	local player = putil.get_local_player()
	if not putil.alive(player) then return false, "you are a creature already" end
	local lobby = dofile_once("mods/noita_kilpakentta/files/scripts/world/lobby.lua")
	if not lobby.inside then return false, "only in the waiting room" end
	polymorph.preview_until = GameGetFrameNum() + M.PREVIEW_FRAMES + 120
	local ok, why = polymorph_into(player, c.pe)
	if not ok then
		polymorph.preview_until = nil
		return false, why or "the polymorph didn't take"
	end
	log.info("creature preview: %s for %d s", id, M.PREVIEW_FRAMES / 60)
	return true
end

-- ------------------------------------------------------------------------------------------- Monstrous Return's clock (0.3.31)
local function secs(frames) return math.max(0, math.ceil((frames or 0) / 60)) end

-- the creature has appeared: its clock starts (the others hear of it - their kill feed)
local function clock_start(app, f, now, id, t)
	local dur = t.comeback_frames or 1800
	M.monster = { n = f.n, until_frame = now + dur, kills = 0, id = id, bonus = t.comeback_bonus or 1800,
		spar_left = f.solo and sparring.remaining() or nil }
	log.info("Monstrous Return: the clock runs - %d s to take a life (+%d s for each)", secs(dur), secs(M.monster.bonus))
	app.net.send(protocol.PERK_FX, { k = "monster", n = f.n, left = dur, id = id })
end

-- a kill of the creature's: more time
local function clock_add(app, why, now)
	local m = M.monster
	if not m then return end
	m.kills = m.kills + 1
	m.until_frame = m.until_frame + m.bonus
	local left = m.until_frame - now
	log.info("Monstrous Return: %s - +%d s, %d s left (%d kill(s))", why, secs(m.bonus), secs(left), m.kills)
	if m.bonus > 0 then GamePrint(string.format("Monstrous Return: +%d s (%s) - %d s left", secs(m.bonus), why, secs(left))) end
	app.net.send(protocol.PERK_FX, { k = "monster", n = m.n, left = left, kill = true })
end

-- protocol "died" (every game hears every elimination, with the killer the victim's game saw): ours? More time.
function M.on_died(app, p, sender)
	local m = M.monster
	if not m or type(p) ~= "table" or p.n ~= m.n then return end
	local me = app.net.my_peer_id()
	if sender == me or not p.killer or p.killer ~= me then return end
	clock_add(app, "you took " .. tostring(app.net.peer_name(sender)), GameGetFrameNum())
end

-- every frame (M.update): the clock of this game's creature, and the elimination once its time is up
local function clock_update(app, player, now, ctx)
	local f = ctx.fight
	local m = M.monster
	if m then
		local creature = putil.get_polymorphed()
		if not f or f.n ~= m.n or f.phase ~= "live" or ctx.eliminated then
			M.monster = nil                                    -- the fight is over (a win, if it was the last one standing)
		elseif not creature then
			M.monster = nil                                    -- the creature fell: its killing blow eliminates as usual
			log.info("Monstrous Return: the creature fell with %d s left (%d kill(s))", secs(m.until_frame - now), m.kills)
		else
			-- solo test fights: a sparring enemy's death counts as a kill
			if m.spar_left then
				local r = sparring.remaining()
				while r < m.spar_left do
					m.spar_left = m.spar_left - 1
					clock_add(app, "a sparring enemy fell", now)
				end
				m.spar_left = r
			end
			if now >= m.until_frame then
				M.monster = nil
				M.timeout = { n = m.n, since = now }
				log.info("Monstrous Return: time ran out (%d kill(s)) - out of the fight", m.kills)
				GamePrintImportant("Time's up", "Your creature ran out of time - you are out of this fight")
				app.net.send(protocol.PERK_FX, { k = "monster", n = m.n, out = true })
				polymorph.end_now(creature, "Monstrous Return: time ran out", now)
			end
		end
	end
	local to = M.timeout
	if to then
		if not f or f.n ~= to.n or f.phase ~= "live" or ctx.eliminated then
			M.timeout = nil
		elseif putil.alive(player) then
			-- back in the body: out of the fight (death.lua: the holy bomb of Divine Intervention drops as for any fall)
			M.timeout = nil
			M.quiet_n = to.n
			dofile_once("mods/noita_kilpakentta/files/scripts/player/death.lua").eliminate(player, false,
				"Monstrous Return: time ran out")
		elseif now - to.since > 30 then
			polymorph.end_now(nil, "Monstrous Return: time ran out", now)   -- still a creature: ask the game again
		end
	end
end

-- the HUD's second line while this game's player is the creature: text, colour (nil = nothing to show)
function M.monster_line(now)
	local m = M.monster
	if not m then return nil end
	local left = m.until_frame - (now or GameGetFrameNum())
	local s = secs(left)
	local text = string.format("MONSTROUS RETURN: %d s to take a life", s)
	if m.bonus > 0 then text = text .. string.format("  (+%d s each)", secs(m.bonus)) end
	if s <= 10 then
		local blink = math.floor((now or 0) / 15) % 2 == 0
		return text, { 1, blink and 0.3 or 0.55, blink and 0.3 or 0.45 }
	end
	return text, { 1, 0.75, 0.35 }
end

-- ------------------------------------------------------------------------------------------- Mending Sigil (visuals)
-- the sigil (and the shield) on `body`: a fresh visual, drawn from its centre
local function sigil_visual(app, body, real_shield)
	local x, y = EntityGetTransform(body)
	local s = { ent = EntityLoad(M.SIGIL_FILE, x, y), shield = nil, bands = 0 }
	if s.ent and s.ent ~= 0 then
		local_only(app, s.ent)
		EntityAddChild(body, s.ent)
	end
	-- the Shield perk's shield: on our own player it blocks for real; on a copy it shows (and blocks there too, the same
	-- shots the other player's own game blocks)
	local sh = EntityLoad(M.SHIELD_FILE, x, y)
	if sh and sh ~= 0 then
		local_only(app, sh)
		EntityAddTag(sh, "nk_sigil_shield")
		EntityAddChild(body, sh)
		s.shield = sh
	end
	return s
end

local function sigil_free(s)
	if not s then return end
	kill(s.ent)
	kill(s.shield)
end

-- the rings drawn so far: band k lights up at k/BANDS of the way (each a ring further out)
local function sigil_draw(s, now)
	if not s or not s.ent or not EntityGetIsAlive(s.ent) then return end
	local want = math.min(M.SIGIL_BANDS, 1 + math.floor((now - s.t0) / math.max(1, s.dur) * M.SIGIL_BANDS))
	while s.bands < want do
		s.bands = s.bands + 1
		local c = EntityGetFirstComponentIncludingDisabled(s.ent, "ParticleEmitterComponent", string.format("nk_band_%02d", s.bands))
		if c then EntitySetComponentIsEnabled(s.ent, c, true) end
	end
end

-- ------------------------------------------------------------------------------------------- Mending Sigil (own player)
local function sigil_stop(app, why)
	if not M.sigil then return end
	sigil_free(M.sigil)
	M.sigil = nil
	app.net.send(protocol.PERK_FX, { k = "sigil", on = false })
	log.debug("Mending Sigil: broken (%s)", why or "?")
end

local function sigil_start(app, player, now, dur)
	sigil_free(M.sigil)
	M.sigil = sigil_visual(app, player, true)
	M.sigil.t0, M.sigil.dur = now, dur
	app.net.send(protocol.PERK_FX, { k = "sigil", on = true, d = dur })
end

local function stillness_update(app, player, now, ctx, t)
	local able = M.has("NK_STILLNESS") and putil.alive(player) and not ctx.eliminated and not ctx.spectating
		and not putil.is_locked(player)
	if not able then
		if M.sigil then sigil_stop(app, "can't act") end
		M.still_frames, M.last_x = 0, nil
		return
	end
	local x, y = EntityGetTransform(player)
	local moved = M.last_x ~= nil and (math.abs(x - M.last_x) > M.STILL_EPS or math.abs(y - M.last_y) > M.STILL_EPS)
	M.last_x, M.last_y = x, y
	local controls = putil.comp(player, "ControlsComponent")
	local casting = controls ~= nil and ComponentGetValue2(controls, "mButtonDownFire") == true
	if moved or casting then
		M.still_frames = 0
		if M.sigil then sigil_stop(app, moved and "moved" or "cast") end
		return
	end
	M.still_frames = M.still_frames + 1
	local dur = t.stillness_frames or 480
	if not M.sigil then
		if M.still_frames >= M.GRACE then sigil_start(app, player, now, dur) end
		return
	end
	sigil_draw(M.sigil, now)
	if now - M.sigil.t0 >= M.sigil.dur then
		putil.heal_full(player)
		M.heals = M.heals + 1
		GameCreateCosmeticParticle("spark_white_bright", x, y - 4, 60, 0, -40, 0, 0.4, 0.9, true, true, false, true, 0, -20)
		log.info("Mending Sigil: healed to full (%d)", M.heals)
		sigil_start(app, player, now, dur)                     -- again, as long as they stand still
	end
end

-- ------------------------------------------------------------------------------------------- Child of the Deep
local function water_name(id)
	if not id or id < 0 then return false end
	local name = CellFactory_GetName(id)
	return name ~= nil and (string.sub(name, 1, 5) == "water" or name == "swamp")
end

-- the player is in water (swimming, or the head under it)
local function in_water(player)
	local dm = putil.comp(player, "DamageModelComponent")
	if not dm or not water_name(ComponentGetValue2(dm, "mLiquidMaterialWeAreIn")) then return false end
	local pc = putil.comp(player, "CharacterPlatformingComponent")
	local swimming = pc ~= nil and (ComponentGetValue2(pc, "mFramesSwimming") or 0) > 0
	return swimming or ComponentGetValue2(dm, "mAirAreWeInWater") == true
end

-- push on in the direction held (the lower drag alone isn't "significantly" faster)
local function swim_push(player, t)
	local controls = putil.comp(player, "ControlsComponent")
	local cd = putil.comp(player, "CharacterDataComponent")
	if not controls or not cd then return end
	local dx, dy = 0, 0
	if ComponentGetValue2(controls, "mButtonDownLeft") then dx = dx - 1 end
	if ComponentGetValue2(controls, "mButtonDownRight") then dx = dx + 1 end
	if ComponentGetValue2(controls, "mButtonDownUp") or ComponentGetValue2(controls, "mButtonDownJump")
		or ComponentGetValue2(controls, "mButtonDownFly") then dy = dy - 1 end
	if ComponentGetValue2(controls, "mButtonDownDown") then dy = dy + 1 end
	if dx == 0 and dy == 0 then return end
	local speed = t.aquatic_speed or 1
	local push = M.PUSH * speed
	local vmax = M.SWIM_MAX * (1 + speed)
	local vx, vy = ComponentGetValue2(cd, "mVelocity")
	vx, vy = vx + dx * push, vy + dy * push
	local v = math.sqrt(vx * vx + vy * vy)
	if v > vmax then vx, vy = vx / v * vmax, vy / v * vmax end
	ComponentSetValue2(cd, "mVelocity", vx, vy)
end

-- a tentacle from `from` at `target`, if within reach and not lashed at too recently (per target)
local function lash(app, from, target, now, t, book)
	if not target or target == from or not EntityGetIsAlive(target) then return end
	local fx, fy = EntityGetTransform(from)
	local tx, ty = EntityGetTransform(target)
	local dx, dy = tx - fx, (ty - 4) - fy
	local d = math.sqrt(dx * dx + dy * dy)
	if d < 1 or d > (t.aquatic_range or 90) then return end
	if (book[target] or 0) > now then return end
	book[target] = now + (t.aquatic_every or 72)
	local e = shoot(from, M.TENTACLE_FILE, fx, fy - 4, dx / d * M.TENTACLE_SPEED, dy / d * M.TENTACLE_SPEED)
	if not e then return end
	local_only(app, e)                                     -- every game lashes on its own: never sent anywhere
	local mult = t.aquatic_damage or 1
	if mult ~= 1 then
		local pc = EntityGetFirstComponentIncludingDisabled(e, "ProjectileComponent")
		if pc then ComponentSetValue2(pc, "damage", ComponentGetValue2(pc, "damage") * mult) end
	end
	M.lashes = M.lashes + 1
end

local function live(ctx)
	local f = ctx.fight
	return f ~= nil and f.phase == "live" and not f.watching
end

local function aquatic_update(app, player, now, ctx, t)
	local wet = M.has("NK_AQUATIC") and putil.alive(player) and not ctx.eliminated and not ctx.spectating
		and in_water(player)
	if wet then swim_push(player, t) end
	-- the others' games lash at their own players from their copy of ours: tell them while we are in water
	local share = wet and live(ctx)
	if share ~= M.water_on or (share and now - M.water_sent >= M.WATER_REFRESH) then
		M.water_on, M.water_sent = share, now
		app.net.send(protocol.PERK_FX, { k = "water", on = share })
	end
	if not share then return end
	-- this game's lashes: at the copies of the other players here (they can't be hurt here - it shows), and at
	-- sparring enemies and dummies (solo: real)
	local me = app.net.my_peer_id()
	for _, peer in ipairs(app.net.roster()) do
		if peer ~= me then lash(app, player, app.net.peer_entity(peer), now, t, M.next_lash) end
	end
	local x, y = EntityGetTransform(player)
	for _, tag in ipairs({ "nk_sparring", "nk_dev_enemy", "nk_dummy" }) do
		for _, e in ipairs(EntityGetInRadiusWithTag(x, y, t.aquatic_range or 90, tag) or {}) do
			lash(app, player, e, now, t, M.next_lash)
		end
	end
end

-- ------------------------------------------------------------------------------------------- the others' perks here
function M.on_message(app, p, sender)
	if type(p) ~= "table" or sender == nil or sender == app.net.my_peer_id() then return end
	local r = M.remote[sender] or { next_lash = {} }
	M.remote[sender] = r
	local now = GameGetFrameNum()
	if p.k == "monster" then
		-- 0.3.31: another player's Monstrous Return clock (their game keeps it): the kill feed says so
		local f = M.fight
		if not f or p.n ~= f.n then return end
		local who = app.net.peer_name(sender)
		local left = math.ceil((tonumber(p.left) or 0) / 60)
		local text
		if p.out then
			text = who .. ": the creature's time ran out"
		else
			text = p.kill and string.format("%s: more time as a creature (%d s left)", who, left)
				or string.format("%s is a creature: %d s to take a life", who, left)
		end
		if M.feed then M.feed(text) end
		return
	elseif p.k == "water" then
		r.water = p.on and now or nil
	elseif p.k == "sigil" then
		sigil_free(r.sigil)
		r.sigil = nil
		if p.on then
			local body = app.net.peer_entity(sender)
			if body and EntityGetIsAlive(body) then
				r.sigil = sigil_visual(app, body, false)
				r.sigil.t0, r.sigil.dur, r.sigil.body = now, tonumber(p.d) or 480, body
			end
		end
	end
end

local function remote_update(app, player, now, ctx, t)
	local me_ok = putil.alive(player) and live(ctx) and not ctx.eliminated and not ctx.spectating
	for peer, r in pairs(M.remote) do
		local body = app.net.peer_entity(peer)
		-- the sigil follows their copy; a new copy (Entangled Worlds rebuilt it) or a gone one ends it here
		if r.sigil and (not body or body ~= r.sigil.body or not EntityGetIsAlive(body)) then
			sigil_free(r.sigil)
			r.sigil = nil
		end
		if r.sigil then sigil_draw(r.sigil, now) end
		-- their copy in water lashes at OUR player - the hit is decided here, in our game
		if r.water and now - r.water > M.WATER_STALE then r.water = nil end
		if r.water and me_ok and body and EntityGetIsAlive(body) then lash(app, body, player, now, t, r.next_lash) end
	end
end

-- ------------------------------------------------------------------------------------------- every frame
-- ctx = { fight, eliminated, spectating }
function M.update(app, player, now, ctx)
	M.fight = ctx.fight
	local t = tuning(ctx.fight)
	-- 0.3.22: Monstrous Return's creature has appeared - or, if it hasn't by now, the elimination goes ahead.
	-- 0.3.26: the polymorph is loaded here, a couple of frames after the killing blow, and again if the game dropped it
	local pend = M.pending
	if pend then
		local creature = putil.get_polymorphed()
		if creature then
			M.pending = nil
			M.turning_until = now                              -- the creature is here: its own blows count from now on
			GlobalsSetValue("nk_turning_until", "-1")
			-- 0.3.23 (user: "when you come back as an enemy you should have a 3 second grace period as well"): the
			-- creature's first seconds take no damage, inside the bubble (player/grace.lua; shooting ends it)
			log.info("Monstrous Return: you are %s now (%d frames after the blow, %d load(s))", tostring(pend.id),
				now - pend.since, pend.tries)
			dofile_once("mods/noita_kilpakentta/files/scripts/player/grace.lua").comeback(app, ctx.fight, now)
			if ctx.fight then clock_start(app, ctx.fight, now, pend.id, t) end   -- 0.3.31: the clock (grace included)
		elseif now > pend.until_frame then
			M.pending = nil
			M.turning_until = nil
			GlobalsSetValue("nk_turning_until", "-1")
			M.failed_n = ctx.fight and ctx.fight.n or nil
			log.screen("Monstrous Return failed: the game did not turn you into %s after %d load(s) - %s",
				tostring(pend.id), pend.tries, body_report(player))
			if putil.alive(player) then
				dofile_once("mods/noita_kilpakentta/files/scripts/player/death.lua").eliminate(player, pend.killer, pend.desc)
			end
		elseif putil.alive(player) and now >= pend.load_at and now >= pend.next_try then
			local dropped = pend.tries > 0 and GameGetGameEffectCount(player, "POLYMORPH") == 0
			if pend.tries == 0 or (dropped and pend.tries < M.LOAD_TRIES) then
				pend.tries = pend.tries + 1
				pend.next_try = now + M.RETRY_EVERY
				if pend.tries > 1 then
					log.screen("Monstrous Return: the game dropped the polymorph - trying again (%d) - %s", pend.tries,
						body_report(player))
				end
				local ok, why = polymorph_into(player, pend.file)
				if not ok then
					M.pending = nil
					M.turning_until = nil
					GlobalsSetValue("nk_turning_until", "-1")
					M.failed_n = ctx.fight and ctx.fight.n or nil
					log.screen("Monstrous Return failed: %s", why or "the polymorph didn't load")
					dofile_once("mods/noita_kilpakentta/files/scripts/player/death.lua").eliminate(player, pend.killer, pend.desc)
				end
			end
		end
	elseif GlobalsGetValue("nk_turning_until", "-1") ~= "-1" then
		GlobalsSetValue("nk_turning_until", "-1")             -- left over (a game saved mid-turn)
	end
	clock_update(app, player, now, ctx)                        -- 0.3.31: the creature's clock
	if putil.alive(player) then
		aquatic_update(app, player, now, ctx, t)
		stillness_update(app, player, now, ctx, t)
	else
		if M.sigil then sigil_stop(app, "no body (a creature?)") end
		if M.water_on then
			M.water_on = false
			app.net.send(protocol.PERK_FX, { k = "water", on = false })
		end
	end
	remote_update(app, player, now, ctx, t)
	if now % 600 == 0 then                                 -- forget lash timers of entities long gone
		for e in pairs(M.next_lash) do
			if not EntityGetIsAlive(e) then M.next_lash[e] = nil end
		end
	end
end

-- dev panel
function M.status_line()
	local own = {}
	for _, id in ipairs({ "NK_COMEBACK", "NK_AQUATIC", "NK_STILLNESS" }) do
		if M.has(id) then table.insert(own, id) end
	end
	local f = M.fight
	local comeback = not M.has("NK_COMEBACK") and "-" or ((f and polymorph.comeback_n == f.n) and "used this fight" or "ready")
	if M.monster then   -- 0.3.31: the creature's clock
		comeback = string.format("creature: %d s left, %d kill(s)", secs(M.monster.until_frame - GameGetFrameNum()), M.monster.kills)
	elseif M.timeout then
		comeback = "time ran out"
	end
	return string.format("Custom perks: %s; comeback %s, sigil %s, heals %d, in water %s, lashes %d",
		(#own > 0) and table.concat(own, ",") or "none", comeback, M.sigil and "drawing" or "-", M.heals,
		M.water_on and "yes" or "no", M.lashes)
end

return M
