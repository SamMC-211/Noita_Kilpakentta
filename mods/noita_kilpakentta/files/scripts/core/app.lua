-- The Noita Kilpakentta "app": one object both run modes forward their hooks to.
--   EW mode        : files/ew_module.lua forwards EW hooks here (net = ew_adapter).
--   standalone mode: init.lua forwards vanilla callbacks here (net = net_local; this client is the host).
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local death = dofile_once("mods/noita_kilpakentta/files/scripts/player/death.lua")
local controller = dofile_once("mods/noita_kilpakentta/files/scripts/match/fight_controller.lua")
local client = dofile_once("mods/noita_kilpakentta/files/scripts/match/fight_client.lua")
local zone = dofile_once("mods/noita_kilpakentta/files/scripts/arena/death_zone.lua")
local hud = dofile_once("mods/noita_kilpakentta/files/scripts/ui/hud.lua")
local gui_util = dofile_once("mods/noita_kilpakentta/files/scripts/ui/gui.lua")
local dev_panel = dofile_once("mods/noita_kilpakentta/files/scripts/dev/dev_panel.lua")
local dev_tools = dofile_once("mods/noita_kilpakentta/files/scripts/dev/dev_tools.lua")
local environment = dofile_once("mods/noita_kilpakentta/files/scripts/world/environment.lua")
local world_mode = dofile_once("mods/noita_kilpakentta/files/scripts/world/world_mode.lua")
local lobby = dofile_once("mods/noita_kilpakentta/files/scripts/world/lobby.lua")
local statues = dofile_once("mods/noita_kilpakentta/files/scripts/world/statues.lua")
local mclient = dofile_once("mods/noita_kilpakentta/files/scripts/match/match_client.lua")
local mcontrol = dofile_once("mods/noita_kilpakentta/files/scripts/match/match_controller.lua")
local match_ui = dofile_once("mods/noita_kilpakentta/files/scripts/ui/match_ui.lua")
local pclient = dofile_once("mods/noita_kilpakentta/files/scripts/progression/progression_client.lua")
local pcontrol = dofile_once("mods/noita_kilpakentta/files/scripts/progression/progression_controller.lua")
local pick_panel = dofile_once("mods/noita_kilpakentta/files/scripts/ui/pick_panel.lua")
local pool_editor = dofile_once("mods/noita_kilpakentta/files/scripts/ui/pool_editor.lua")
local shield = dofile_once("mods/noita_kilpakentta/files/scripts/player/shield.lua")
local shield_hud = dofile_once("mods/noita_kilpakentta/files/scripts/ui/shield_hud.lua")
local orbs = dofile_once("mods/noita_kilpakentta/files/scripts/arena/orbs.lua")
local fountains = dofile_once("mods/noita_kilpakentta/files/scripts/arena/fountains.lua")
local turrets = dofile_once("mods/noita_kilpakentta/files/scripts/match/turrets.lua")
local saws = dofile_once("mods/noita_kilpakentta/files/scripts/arena/saws.lua")
local seamines = dofile_once("mods/noita_kilpakentta/files/scripts/arena/seamines.lua")
local polymorph = dofile_once("mods/noita_kilpakentta/files/scripts/player/polymorph.lua")
local transition = dofile_once("mods/noita_kilpakentta/files/scripts/ui/transition.lua")
local orb_hud = dofile_once("mods/noita_kilpakentta/files/scripts/ui/orb_hud.lua")
local lobby_orbs = dofile_once("mods/noita_kilpakentta/files/scripts/world/lobby_orbs.lua")
local sync = dofile_once("mods/noita_kilpakentta/files/scripts/match/sync.lua")
local effect_mirror = dofile_once("mods/noita_kilpakentta/files/scripts/player/effect_mirror.lua")
local hit_markers = dofile_once("mods/noita_kilpakentta/files/scripts/ui/hit_markers.lua")
local access = dofile_once("mods/noita_kilpakentta/files/scripts/core/access.lua")
local music = dofile_once("mods/noita_kilpakentta/files/scripts/audio/music.lua")
local wand_editing = dofile_once("mods/noita_kilpakentta/files/scripts/player/wand_editing.lua")
local widgets = dofile_once("mods/noita_kilpakentta/files/scripts/ui/widgets.lua")
local kit = dofile_once("mods/noita_kilpakentta/files/scripts/player/kit.lua")                  -- 0.3.20
local host_pools = dofile_once("mods/noita_kilpakentta/files/scripts/progression/host_pools.lua")  -- 0.3.20
local custom_perks = dofile_once("mods/noita_kilpakentta/files/scripts/perks/custom_perks.lua")    -- 0.3.20
local edit_warning = dofile_once("mods/noita_kilpakentta/files/scripts/ui/edit_warning.lua")        -- 0.3.21
local grace = dofile_once("mods/noita_kilpakentta/files/scripts/player/grace.lua")                  -- 0.3.23
local divine = dofile_once("mods/noita_kilpakentta/files/scripts/perks/divine.lua")                 -- 0.3.24
local ducks = dofile_once("mods/noita_kilpakentta/files/scripts/perks/ducks.lua")                   -- 0.3.25
local reflux = dofile_once("mods/noita_kilpakentta/files/scripts/perks/reflux.lua")                 -- 0.3.29

local App = {
	mode = nil,        -- "ew" | "standalone"
	net = nil,         -- ew_adapter (EW mode) or net_local (standalone): send/on/is_host/roster/peer_*
	player = nil,      -- local player entity id
	frame = 0,
	gui = nil,
	settings = nil,    -- lobby settings (Phase 10); fights currently use config.read_tuning() from the host
	peer_info = {},    -- peer -> { version, protocol, world } (peer_info messages)
	arrival = nil,     -- 0.3.9: { since, held = {x, y}|nil } from the spawn until the world check let us into the room
	lethal_seen = 0,   -- 0.3.9: lethal blows the damage hook stopped that we have handled (Globals nk_lethal_n)
	spawned = false,   -- 0.3.14: the local player has spawned this session (a later "spawn" = the same player back)
	was_polymorphed = false,   -- 0.3.14: last frame the local player was a creature (player/polymorph.lua)
}

-- names of the players in roster order (statue labels etc.)
function App.player_names()
	local names = {}
	for _, peer in ipairs(App.net.roster()) do table.insert(names, App.net.peer_name(peer)) end
	if #names == 0 then names[1] = "you" end
	return names
end

-- my position in the roster (1-based), for lobby spots
function App.my_slot()
	local me = App.net.my_peer_id()
	for i, peer in ipairs(App.net.roster()) do
		if peer == me then return i end
	end
	return 1
end

function App.send_peer_info()
	App.net.send(protocol.PEER_INFO, { version = config.VERSION_LABEL, protocol = config.PROTOCOL, world = world_mode.label() })
end

-- 0.3.9 (user choice "block starts until right"): everything that keeps the host from starting, in plain words - this
-- game's world, the Entangled Worlds lobby setup, and every other player's game (from their status messages). The
-- waiting room shows the list to the host; every start refuses while it isn't empty (match_controller.can_start,
-- fight_controller.start_fight).
function App.setup_problems()
	local out = {}
	if world_mode.state == "other" then
		table.insert(out, "your game is not the arena world (an old save?) - quit and start a NEW GAME")
	elseif not world_mode.ok() then
		table.insert(out, "your game is still checking its world")
	end
	for _, p in ipairs(App.net.setup_problems()) do table.insert(out, p) end
	if App.mode == "ew" and App.net.is_host() then          -- every other player's game: the host's list only
		for _, p in ipairs(sync.peer_problems(App)) do table.insert(out, p) end
	elseif access.is_guest() and type(sync.last) == "table" and type(sync.last.look) == "table" then
		-- 0.3.17: a guest's shader lighting must be the host's (the host's list says so too)
		local light = sync.lighting_problem(environment.shader_lighting, sync.last.look.lighting)
		if light then table.insert(out, "your " .. light) end
	end
	return out
end

-- nil = ready to start, else the first problem (+ how many more)
function App.start_blocked()
	local p = App.setup_problems()
	if #p == 0 then return nil end
	return p[1] .. ((#p > 1) and string.format("  (+%d more - see the waiting room)", #p - 1) or "")
end

-- a player in the session can join the running match (match_controller lets newcomers in at the next draft)
function App.peer_ready(peer)
	if App.mode ~= "ew" or peer == App.net.my_peer_id() then return true end
	return sync.peer_ready(App, peer)
end

local function describe_entity(e)
	local peer = App.net.peer_of_entity(e)
	if peer then return App.net.peer_name(peer), peer end
	local name = EntityGetName(e)
	if EntityHasTag(e, "nk_sparring") or EntityHasTag(e, "nk_dev_enemy") then
		return "sparring enemy " .. (name ~= "" and name or ""), false
	end
	if name == nil or name == "" then name = "something" end
	return name, false
end

function App.init(mode)
	if App.mode ~= nil then return end -- dofile_once cache shared across both entry points
	App.mode = mode
	App.net = (mode == "ew") and dofile_once("mods/noita_kilpakentta/files/scripts/net/ew_adapter.lua")
		or dofile_once("mods/noita_kilpakentta/files/scripts/net/net_local.lua")
	App.settings = config.copy_defaults()
	ModSettingSet("noita_kilpakentta.dev_command", "")   -- a shortcut clicked before quitting must not fire now

	-- messages (every handler also runs on the sender: EW "everywhere" RPCs / loopback)
	App.net.on(protocol.FIGHT_START, function(p)
		mclient.on_fight_start(App, p)
		client.on_fight_start(App, p)
	end)
	App.net.on(protocol.MATCH_START, function(p)
		pclient.close(App)                       -- a test shortcut can start a new match in the middle of a draft
		pclient.reset_match()
		mclient.on_match_start(App, p)
		transition.on_match_start(p)
		lobby_orbs.on_match_start()
	end)
	App.net.on(protocol.MATCH_STATE, function(p)
		mclient.on_match_state(App, p)
		transition.on_score(App, p, mclient.t)   -- a new result -> the orb board
	end)
	App.net.on(protocol.ROUND_END, function(p) mclient.on_round_end(App, p) end)
	App.net.on(protocol.MATCH_END, function(p)
		pclient.close(App)
		mclient.on_match_end(App, p)
		transition.on_match_end(App, p, mclient.t) -- final board, then the waiting room
	end)
	-- 0.3.17: the host continued the finished match (its draft's first phase message follows right behind)
	App.net.on(protocol.MATCH_EXTEND, function(p)
		pclient.close(App)
		mclient.on_match_extend(App, p)
		transition.on_match_extend(p)
	end)
	-- 0.3.17: a player's perks were reset (new game): rebuild our EW copy of that player once their perk list is empty there too
	App.net.on(protocol.PLAYER_RESET, function(p, sender)
		if sender ~= App.net.my_peer_id() and App.net.rebuild_peer_later then App.net.rebuild_peer_later(sender, 240) end
	end)
	App.net.on(protocol.FX, function(p, sender) effect_mirror.on_message(App, p, sender) end)   -- 0.3.17
	App.net.on(protocol.HIT, function(p, sender) hit_markers.on_message(App, p, sender) end)   -- 0.3.17
	App.net.on(protocol.POOLS, function(p) host_pools.on_message(App, p) end)                   -- 0.3.20
	App.net.on(protocol.PERK_FX, function(p, sender) custom_perks.on_message(App, p, sender) end)   -- 0.3.20
	custom_perks.feed = client.feed_line                         -- 0.3.31: the creatures' clocks in the kill feed
	App.net.on(protocol.GRACE, function(p, sender) grace.on_message(App, p, sender) end)             -- 0.3.23
	-- 0.3.24 Divine Intervention: the bombs (every game), what they did (the host acts), the owner's return
	App.net.on(protocol.DIVINE, function(p, sender)
		divine.on_message(App, p, sender)
		controller.on_divine(App, p, sender)
		if type(p) == "table" and p.k == "revive" then client.on_revive(App, p) end
	end)
	App.net.on(protocol.DUCKS, function(p, sender) ducks.on_message(App, p, sender) end)   -- 0.3.25: "Duck you!"
	App.net.on(protocol.REFLUX, function(p, sender) reflux.on_message(App, p, sender) end) -- 0.3.29: "Acid Reflux"
	App.net.on(protocol.READY, function(p, sender) mclient.on_ready(App, p, sender) end)
	App.net.on(protocol.PHASE, function(p)
		if type(p) ~= "table" then return end
		if p.kind == "done" then pclient.close(App) return end
		-- picks happen in the waiting room (a forced draft can arrive mid-fight)
		if client.fight then log.guard("return to lobby", client.return_to_lobby, App) end
		-- 0.3.21: nobody is Ready when a draft starts; a player done with their picks can click it straight away (their test
		-- window is on), so the test window's start no longer clears it
		if p.kind == "draft" then mclient.ready = {} end
		pclient.on_phase(App, p, mclient.t)
	end)
	App.net.on(protocol.SHIELD, function(p, sender) shield.on_message(App, p, sender) end)
	App.net.on(protocol.TURRET_FIRE, function(p) turrets.on_fire(p) end)   -- 0.3.12: every game replays the shot
	App.net.on(protocol.SAW_SPAWN, function(p) saws.on_spawn(p) end)        -- 0.3.13: every game launches its own disc
	App.net.on(protocol.SAW_STATE, function(p) saws.on_state(p, App.net.is_host()) end)
	App.net.on(protocol.SEAMINE_BLAST, function(p) seamines.on_blast(p) end)   -- 0.3.14: a blast in one game, in all
	App.net.on(protocol.PICKED, function(p, sender)
		pclient.on_picked(App, p, sender)
		pcontrol.on_picked(App, p, sender)
	end)
	mclient.return_to_lobby = function(app) client.return_to_lobby(app) end
	transition.return_to_lobby = function(app) client.return_to_lobby(app) end
	-- Phase 4: every player equips the same starting loadout when a match starts
	local loadout = dofile_once("mods/noita_kilpakentta/files/scripts/player/loadout.lua")
	table.insert(mclient.on_start_hooks, function(app, p) loadout.match_loadout(app, p) end)
	App.net.on(protocol.DIED, function(p, sender)
		client.on_died_message(App, p, sender)
		controller.on_died(App, p, sender)
		custom_perks.on_died(App, p, sender)   -- 0.3.31: a kill of a Monstrous Return creature's adds to its time
	end)
	App.net.on(protocol.FIGHT_END, function(p)
		client.on_fight_end(App, p)
		transition.on_fight_end(App, p, client.fight and client.fight.t)   -- test fights: fade before the next one
	end)
	App.net.on(protocol.FIGHTS_STOPPED, function() client.on_stopped(App) end)
	App.net.on(protocol.PEER_INFO, function(p, sender)
		if type(p) ~= "table" then return end
		App.peer_info[sender] = p
		if p.world == "other" then
			log.screen("%s's game is not the arena world (an old save?) - they must quit and start a NEW GAME",
				App.net.peer_name(sender))
		end
	end)
	-- 0.3.9 host authority (match/sync.lua): the host's word on where everyone must be, every game's own report,
	-- the starting loadout for a player who joins a running match
	App.net.on(protocol.STATE, function(p)
		sync.on_state(App, p, { client = client, mclient = mclient, transition = transition })
	end)
	App.net.on(protocol.STATUS, function(p, sender) sync.on_status(App, p, sender) end)
	App.net.on(protocol.LOADOUT, function(p)
		if type(p) ~= "table" then return end
		local loadout = dofile_once("mods/noita_kilpakentta/files/scripts/player/loadout.lua")
		pclient.reset_match()                    -- 0.3.17: this player's first draft of the match is next
		loadout.match_loadout(App, p)
		GamePrintImportant("You join the match", "starting wands - win fights to build your orbs")
	end)

	-- elimination flow
	death.describe_entity = describe_entity
	death.on_eliminated = function(killer, desc) client.on_eliminated(App, killer, desc) end
	-- 0.3.20: the custom perk Monstrous Return turns a death in a live fight into a creature, once per fight
	death.intercept = function(player, killer, desc) return custom_perks.try_comeback(App, player, killer, desc) end
	-- 0.3.24: a blow from another player's Divine Intervention bomb is credited to it (and brings them back)
	death.blame = function(player, killer, desc) return divine.blame(App, player, killer, desc) end
	controller.client_is_live = client.is_live
	if mode == "ew" then
		App.net.on_pvp_death = function(killer_peer) death.on_ew_pvp_death(killer_peer) end
	end
	log.info("app init (mode=%s, version=%s, protocol=%s)", mode, config.VERSION_LABEL, config.PROTOCOL)
end

function App.on_local_player_spawn(player_entity)
	-- 0.3.14 (CR-046): the game may report the player "spawned" again when it gives the player back after a polymorph. Mid-
	-- session that is the same player: no trip to the waiting room, and a killing blow still waiting stays waiting.
	if App.spawned then
		App.player = player_entity
		putil.ensure_damage_hook(player_entity)
		log.info("local player entity again: %s (after a polymorph?) - nothing reset", player_entity)
		return
	end
	App.spawned = true
	App.player = player_entity
	log.info("local player spawned: %s", player_entity)
	log.guard("kit", kit.load)                       -- 0.3.20: the drafted items of this run (Globals), if any
	-- standalone: intercept deaths for the whole run, not only during fights (a death before the first fight or
	-- after "Stop test fights" used to be a real Game Over). EW mode: EW's local health handles this.
	if App.mode ~= "ew" then log.guard("arm death interception", death.arm, player_entity) end
	putil.ensure_damage_hook(player_entity)          -- lobby protection, damage scaling, the lethal guard (Globals)
	App.lethal_seen = tonumber(GlobalsGetValue("nk_lethal_n", "0")) or 0   -- blows stopped before this session: done
	log.guard("repair hotbar", shield.repair_items, player_entity)   -- 0.3.2's hidden-wand flag, from old saves
	-- into the waiting room once the world check has passed (update_arrival); never into a game that isn't the
	-- arena world (0.3.9: an old save got the waiting room of another world built into it)
	App.arrival = { since = GameGetFrameNum() }
	log.guard("peer info", App.send_peer_info)
	-- visible confirmation in every build (the release build hides print() output)
	local mode = (App.mode == "ew") and "multiplayer (Entangled Worlds)" or "solo"
	-- 0.3.18: players don't need the dev panel (Developer tools is the testing host's), so no hint to switch it on
	if ModSettingGet("noita_kilpakentta.dev_mode") then
		GamePrint("Noita Kilpakentta " .. config.VERSION_LABEL .. " active (" .. mode .. ") - dev panel is on the left")
	else
		GamePrint("Noita Kilpakentta " .. config.VERSION_LABEL .. " active (" .. mode .. ")")
	end
end

-- the pool editor (spells, perks, upgrades; waiting room button, dev panel, Mod Settings shortcut) - anyone, outside fights
function App.open_pool_editor()
	local ok, why = pool_editor.open_editor(App, client.fight ~= nil)
	if not ok then log.screen("Draft pools: %s", why or "not possible right now") end
end

-- Test shortcuts (dev panel + Mod Settings > Test shortcuts). Host only (the pool editor: anyone).
function App.run_test_shortcut(cmd)
	if cmd == "pool_editor" then
		App.open_pool_editor()
		return
	end
	if not App.net.is_host() then
		log.screen("Only the host can use the test shortcuts")
		return
	end
	local ok, why
	if cmd == "start_match" then
		mcontrol.start_match(App, true)              -- says why itself when it can't
		return
	elseif cmd == "force_draft" then
		ok, why = mcontrol.force_progression(App)
	elseif cmd == "win_round" then
		ok, why = mcontrol.win_round(App)
	elseif cmd == "new_match" then
		ok, why = mcontrol.new_test_match(App)     -- Mod Settings > Test shortcuts > Map
	else
		ok, why = false, "unknown command " .. tostring(cmd)
	end
	if not ok then log.screen("Test shortcut: %s", why or "not possible right now") end
end

-- The Mod Settings buttons can't reach the game directly: they leave a command in the setting "dev_command", picked
-- up here once the menu is closed and the game runs again.
local function poll_settings_command(now)
	if now % 10 ~= 0 then return end
	local cmd = ModSettingGet("noita_kilpakentta.dev_command")
	if cmd == nil or cmd == "" then return end
	ModSettingSet("noita_kilpakentta.dev_command", "")
	App.run_test_shortcut(cmd)
end

-- Every frame, every client. Each part runs under log.guard: an error is logged once and counted (dev panel) instead
-- of flooding the screen, and one failing part does not stop the others.
local function update_world(now, player)
	if now % 30 == 0 then putil.ensure_homing_targets(App) end     -- 0.3.10: homing spells seek players too
	-- 0.3.14 (CR-046): polymorphed - the creature is "you" for the fight until the game gives the player back. A
	-- killing blow on it stays pending (lethal_seen untouched): the polymorph is ended, and the player is eliminated
	-- by check_lethal below as soon as they are back.
	local creature = (not putil.alive(player)) and putil.get_polymorphed() or nil
	if creature then
		local n_lethal = tonumber(GlobalsGetValue("nk_lethal_n", "0")) or 0
		local lethal = n_lethal > (App.lethal_seen or 0)
		-- 0.3.25 (user: with Divine Intervention and Monstrous Return "the first death was still the holy bomb and the second
		-- death wasn't even triggering a monster"): a blow that landed on the player's BODY while Monstrous Return was turning
		-- them (a shotgun's later pellets, a burn tick at 1 HP - the swap takes a frame or two) is not the creature's death.
		-- It used to end the new creature at once; the elimination that followed dropped the holy bomb, and Monstrous Return
		-- counted as used.
		if lethal and custom_perks.turning(now) and GlobalsGetValue("nk_lethal_on", "0") ~= tostring(creature) then
			log.info("Monstrous Return: a blow on your body while you turned - ignored, the creature fights on")
			App.lethal_seen = n_lethal
			lethal = false
		end
		polymorph.update(creature, now, client.fight, lethal, death.eliminated)
		client.update(App, creature)
		App.was_polymorphed = true
	elseif App.was_polymorphed and putil.alive(player) then
		App.was_polymorphed = false
		polymorph.restored(now)
		client.on_restored(App, player)
		-- 0.3.23 (user: "upon changing back to a normal player" you couldn't move): back in your body outside a fight with
		-- no panel open - nothing may keep it frozen (a fight's countdown or the spectators lock it again themselves)
		if not client.fight and not pclient.panel_open and not pool_editor.open then putil.unfreeze(player) end
	end
	if putil.alive(player) then
		if custom_perks.turning(now) then
			-- 0.3.25: Monstrous Return is turning this player (the creature isn't here yet): a blow on the body meanwhile is
			-- not a second death - it used to eliminate them ("used already this fight") and drop the holy bomb instead
			local n_lethal = tonumber(GlobalsGetValue("nk_lethal_n", "0")) or 0
			if n_lethal > (App.lethal_seen or 0) then
				log.info("Monstrous Return: a blow on your body while you turned - ignored")
				App.lethal_seen = n_lethal
			end
		else
			App.lethal_seen = death.check_lethal(player, App.lethal_seen)   -- 0.3.9: blows the damage hook stopped
		end
		polymorph.remember(player, now)   -- 0.3.23: a creature you become moves like this (upgrades included)
		client.update(App, player)
		if App.mode ~= "ew" then death.update(player) end
	end
	dev_tools.update()
	if putil.alive(player) then lobby.update(player, App.player_names(), now) end
	statues.update(now)
	pclient.update(App, now)
	shield.update(App, player, now, { fight = client.fight, can_block = App.can_block(player) })
	-- 0.3.30: a shot the game's own shields (Energy Shield spells, the Shield perk) bounce stays its shooter's - only the
	-- block takes shots over
	log.guard("shot owners", shield.keep_owners, now)
	orbs.update()                                          -- hazard orbs of the stamped arena (fight or dev preview)
	fountains.update(now)                                  -- heal fountains (fight from FIGHT!, or dev preview)
	effect_mirror.update(App, now)                         -- 0.3.17: the "personal" throwers follow each player's own game
	hit_markers.collect(App, now)                          -- 0.3.17: hits that counted here go to their shooter (and the
	                                                       -- damage hook's queue is emptied in solo games too)
	music.update(App, client.fight, now)                   -- 0.3.18: the host's song for the fight, from FIGHT!
	-- 0.3.19: every player can edit their wands at any time (or only in the waiting room: the host's setting)
	wand_editing.update(App, player, now, { fight = client.fight, in_lobby = lobby.inside, inventory_open = App.inventory_open() })
	-- 0.3.20: the mod's own perks (Monstrous Return's comeback runs through death.intercept)
	log.guard("custom perks", custom_perks.update, App, player, now,
		{ fight = client.fight, eliminated = death.eliminated, spectating = client.spectating })
	-- 0.3.23: the grace bubble - the arena's first seconds after FIGHT!, a Monstrous Return creature's (custom_perks)
	log.guard("grace", grace.update, App, now, putil.get_controlled(),
		{ fight = client.fight, eliminated = death.eliminated, spectating = client.spectating })
	-- 0.3.24: Divine Intervention's holy bombs in this game (their fuse, the blast, what they took)
	log.guard("Divine Intervention", divine.update, App, now,
		{ fight = client.fight, eliminated = death.eliminated, spectating = client.spectating })
	-- 0.3.25: "Duck you!" - an enemy's hit sends a flock of ducks at the nearest enemy
	log.guard("Duck you", ducks.update, App, now,
		{ fight = client.fight, eliminated = death.eliminated, spectating = client.spectating, dead = client.dead })
	-- 0.3.29: "Acid Reflux" - a stream of acid every 10 s (this game's player's clock; every player's stream poured here)
	log.guard("Acid Reflux", reflux.update, App, now,
		{ fight = client.fight, eliminated = death.eliminated, spectating = client.spectating })
end

-- 0.3.9: from the spawn until the world check has decided (scripts/world/world_mode.lua). A fresh game spawns at the
-- waiting room's spot, right above the strip the check looks at; a game spawned elsewhere (Entangled Worlds may place
-- a joining client by the host) is brought to that spot and held in the air until the strip has streamed in.
-- Arena world: into the waiting room. Not the arena world: left alone (a big notice says what to do).
local function update_arrival(now, player)
	local a = App.arrival
	if not a or not putil.alive(player) then return end
	local state = world_mode.state
	if state == "arena" then
		App.arrival = nil
		lobby.send_player(player, App.my_slot())
		App.send_peer_info()                               -- the others learn the verdict
		return
	elseif state == "other" then
		App.arrival = nil
		App.send_peer_info()
		return
	end
	-- held where we spawned (a fresh arena run spawns in the void where the room is about to be built - no falling)
	if not a.held then
		local x, y = EntityGetTransform(player)
		a.held = { x = x, y = y }
	end
	if not a.moved and now - a.since > 120 and not world_mode.probe_loaded() then
		local x, y = lobby.spawn_pos(App.my_slot())
		a.held, a.moved = { x = x, y = y }, true
		putil.teleport(player, x, y)
		log.info("world check: brought to the waiting room's spot so the ground under it streams in")
	end
	putil.pin(player, a.held.x, a.held.y)
end

-- a notice nobody can miss when this game can't take part (not the arena world), small while the check still runs
local function draw_world_notice(now)
	if world_mode.state == "other" then
		local _, sh = GuiGetScreenDimensions(App.gui)
		gui_util.text_centered(App.gui, sh / 2 - 26, "This game is not the Kilpakentta arena world (an older save?)", 1, 0.35, 0.35, 1.4)
		gui_util.text_centered(App.gui, sh / 2 - 6, "Quit to the main menu and start a NEW GAME (not Continue) -", 1, 0.85, 0.6)
		gui_util.text_centered(App.gui, sh / 2 + 6, "in multiplayer: start Noita from the Entangled Worlds app, then New Game.", 1, 0.85, 0.6)
	elseif world_mode.state == nil and App.arrival and now - App.arrival.since > 300 then
		gui_util.text_centered(App.gui, 40, "Kilpakentta: checking this game's world...", 0.8, 0.8, 0.8)
	end
end

local function inventory_open(player)
	local inv = putil.alive(player) and EntityGetFirstComponentIncludingDisabled(player, "InventoryGuiComponent")
	return inv and ComponentGetValue2(inv, "mActive") == true
end

-- the inventory (wand editing) is open: our own buttons must not catch clicks meant for it
function App.inventory_open()
	return inventory_open(putil.get_local_player())
end

-- the shield works in a live fight while you can act (not eliminated, not frozen, inventory closed)
function App.can_block(player)
	local f = client.fight
	return f ~= nil and f.phase == "live" and not death.eliminated and not client.spectating and putil.alive(player)
		and not putil.is_locked(player) and not inventory_open(player) and not pclient.panel_open and not pool_editor.open
end

-- Display-only GUI (fight HUD, shield tile, statue and orb labels): drawn non-interactive, so the cursor over it
-- still fires the wand (0.3.8 bug report: no casting with the cursor on the orb row or the closing zone's edge). The
-- option and the id scope stay outside the guard: an error can't leave them set for the buttons drawn after.
local function draw_passive(scope, what, fn, ...)
	GuiIdPushString(App.gui, scope)
	GuiOptionsAdd(App.gui, gui_util.NON_INTERACTIVE)
	log.guard(what, fn, ...)
	GuiOptionsRemove(App.gui, gui_util.NON_INTERACTIVE)
	GuiIdPop(App.gui)
end

local function draw_hud(now, player)
	if client.fight.phase == "live" then zone.draw(App.gui, client.fight, now) end
	local inv = inventory_open(player)
	-- 0.3.20: the timer moves to the side while the inventory is open; 0.3.31: a Monstrous Return creature's clock
	hud.draw(App.gui, App, client, now, inv, custom_perks.monster_line(now))
	-- match fights: everyone's round orbs - at the top centre for a moment at the start of each fight, and as a
	-- scoreboard while Tab is held / the inventory is open (0.3.18, ui/orb_hud.lua; 0.3.20: at the right then)
	if mclient.in_match() and mclient.match then
		orb_hud.draw(App.gui, App, mclient.match, { fight = client.fight, now = now,
			tab = orb_hud.tab_held(inv), inventory = inv })
	end
end

function App.on_world_update()
	App.frame = App.frame + 1
	local now = GameGetFrameNum()
	local player = putil.get_local_player()
	App.player = player
	if App.gui == nil then App.gui = GuiCreate() end
	GuiStartFrame(App.gui)

	log.guard("access", access.update, App)                  -- 0.3.17: solo / host / guest (developer tools are the host's)
	log.guard("environment", environment.update)
	log.guard("world check", world_mode.update, now)
	log.guard("arrival", update_arrival, now, player)
	log.guard("ew adapter", App.net.update, now)            -- EW: the PvP takeover, if it hasn't worked yet
	log.guard("status", sync.send_status, App, now, { client = client })
	log.guard("test shortcuts", poll_settings_command, now)
	log.guard("fight update", update_world, now, player)
	-- own guards: FIGHT! waits for the fade (transition.can_go_live), so nothing else may stop it from running
	log.guard("transition", transition.update, App, now, { fight = client.fight, lobby_ready = lobby.ready })
	log.guard("lobby orbs", lobby_orbs.update, App, now, client.fight ~= nil)
	-- GUI id push/pop stay outside the guards so an error can't leave the id stack unbalanced
	if client.fight then draw_passive("nk_hud", "hud", draw_hud, now, player) end
	draw_passive("nk_music", "music notice", music.draw_notice, App.gui, now, widgets)   -- 0.3.18: "Now playing"
	if #hit_markers.markers > 0 then draw_passive("nk_hit_markers", "hit markers", hit_markers.draw, App.gui, App, now) end
	if statues.count() > 0 then draw_passive("nk_statues", "statues", statues.draw, App.gui, now) end
	if not client.fight and #lobby_orbs.labels > 0 then
		draw_passive("nk_lobby_orbs", "lobby orb labels", lobby_orbs.draw, App.gui)
	end
	GuiIdPushString(App.gui, "nk_match_ui")
	log.guard("match ui", match_ui.draw, App.gui, App, now)
	GuiIdPop(App.gui)
	-- 0.3.21: the test window's end - a chime at 10 s, ticks and a big number for the last 5 (ui/edit_warning.lua)
	local edit_deadline = (pclient.kind == "edit" and not client.fight) and pclient.edit_deadline or nil
	log.guard("edit warning", edit_warning.update, now, edit_deadline)
	if edit_deadline then draw_passive("nk_edit_warning", "edit warning", edit_warning.draw, App.gui, now, edit_deadline, widgets) end
	GuiIdPushString(App.gui, "nk_pick_panel")
	log.guard("pick panel", pick_panel.draw, App.gui, App, now)
	GuiIdPop(App.gui)
	if pool_editor.open then
		GuiIdPushString(App.gui, "nk_pool_editor")
		log.guard("pool editor", pool_editor.draw, App.gui, App, now)
		GuiIdPop(App.gui)
	end
	local f = client.fight
	if f and (f.t == nil or f.t.shield_enabled ~= false) and not inventory_open(player) then
		draw_passive("nk_shield_hud", "shield hud", shield_hud.draw, App.gui, shield.state(now))
	end
	if ModSettingGet("noita_kilpakentta.dev_mode") then
		GuiIdPushString(App.gui, "nk_dev_panel")
		log.guard("dev panel", dev_panel.draw, App.gui, App)
		GuiIdPop(App.gui)
	else
		dev_panel.right = nil                              -- 0.3.20: the waiting room panel may use that room
	end
	-- the orb board and the fade to black, over everything (ui/transition.lua pushes its own id scope). It stays
	-- interactive on purpose: it never covers a live fight (FIGHT! waits for the fade-in), and while the screen is
	-- black it keeps clicks off the buttons hidden under it.
	log.guard("transition draw", transition.draw, App.gui, App, now)
	draw_passive("nk_world_notice", "world notice", draw_world_notice, now)
end

-- Every frame, host only (in standalone mode the single client is the host).
function App.on_world_update_host()
	log.guard("host tick", controller.tick, App)
	log.guard("match tick", mcontrol.tick, App)
	log.guard("lobby (host)", lobby.update_host, GameGetFrameNum())
	-- 0.3.9: the host's word on where everyone must be (match/sync.lua), every 2 s
	log.guard("host state", sync.host_tick, App, GameGetFrameNum(), { fights = controller, mcontrol = mcontrol })
	-- 0.3.20: the host's draft pools, for the guests' (read-only) pool editors
	log.guard("host pools", host_pools.tick, App, GameGetFrameNum())
end

function App.on_new_player_seen(peer_id, player_count)
	log.info("player seen: %s (count %s)", peer_id, player_count)
	log.guard("peer info", App.send_peer_info)    -- so the newcomer learns everyone's world too
end

return App
