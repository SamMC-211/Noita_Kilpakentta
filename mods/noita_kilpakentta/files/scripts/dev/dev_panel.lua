-- The in-game dev panel (Mod Settings -> Developer tools). Tabs: Fight / Arenas / Player / Info.
-- Values come from Mod Settings (config.read_tuning); buttons apply them instantly. See TESTING.md.
-- 0.3.17 (core/access.lua; user: "Non-hosts should not be allowed to have the developer mod options"): in another
-- player's game the panel is "Kilpakentta info" - the Info tab's lines, read-only: no tabs, no tools, no All sight.
-- 0.3.18 (user: "The dev panel & the waiting room UI needs to be cleaned up so it looks better like an actual addition
-- to the game rather than hokey text"): a framed panel in the game's own style (ui/widgets.lua) - title row with the
-- fold button and All sight, the game's tabs, buttons in a grid, status lines wrapped to the panel and cut at the
-- bottom of the screen. Folded it is only its title row (it used to run a long hint line into the orb rows).
-- 0.3.20 (user, screenshot noita_QcUtSwlPSn: "remove the large button for 'all sight: on' it makes the dev menu much
-- larger than it needs to be, also align the Kilpakentta dev menu vertically next to the shield UI element"; answer:
-- right under the shield tile): the title row is the fold button and the title only - All sight is a switch in the
-- Info tab's World buttons - and the panel's left edge lines up with the shield tile (ui/shield_hud.lua), a few px
-- under it. The Player tab has the host's wand-editing switch again (user: "the hosts option in the dev menu should
-- turn it on/off for everyone"): it sets the Mod Setting, and every game follows within 2 s (player/wand_editing.lua).
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local loadout = dofile_once("mods/noita_kilpakentta/files/scripts/player/loadout.lua")
local death = dofile_once("mods/noita_kilpakentta/files/scripts/player/death.lua")
local controller = dofile_once("mods/noita_kilpakentta/files/scripts/match/fight_controller.lua")
local client = dofile_once("mods/noita_kilpakentta/files/scripts/match/fight_client.lua")
local registry = dofile_once("mods/noita_kilpakentta/files/scripts/arena/arena_registry.lua")
local arena_preview = dofile_once("mods/noita_kilpakentta/files/scripts/dev/arena_preview.lua")
local tools = dofile_once("mods/noita_kilpakentta/files/scripts/dev/dev_tools.lua")
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local environment = dofile_once("mods/noita_kilpakentta/files/scripts/world/environment.lua")
local world_mode = dofile_once("mods/noita_kilpakentta/files/scripts/world/world_mode.lua")
local lobby = dofile_once("mods/noita_kilpakentta/files/scripts/world/lobby.lua")
local orbs = dofile_once("mods/noita_kilpakentta/files/scripts/arena/orbs.lua")
local fountains = dofile_once("mods/noita_kilpakentta/files/scripts/arena/fountains.lua")
local turrets = dofile_once("mods/noita_kilpakentta/files/scripts/match/turrets.lua")
local saws = dofile_once("mods/noita_kilpakentta/files/scripts/arena/saws.lua")
local streams = dofile_once("mods/noita_kilpakentta/files/scripts/arena/streams.lua")
local seamines = dofile_once("mods/noita_kilpakentta/files/scripts/arena/seamines.lua")
local polymorph = dofile_once("mods/noita_kilpakentta/files/scripts/player/polymorph.lua")
local back_fill = dofile_once("mods/noita_kilpakentta/files/scripts/arena/back_fill.lua")
local sync = dofile_once("mods/noita_kilpakentta/files/scripts/match/sync.lua")
local W = dofile_once("mods/noita_kilpakentta/files/scripts/ui/widgets.lua")
local mcontrol = dofile_once("mods/noita_kilpakentta/files/scripts/match/match_controller.lua")
local pclient = dofile_once("mods/noita_kilpakentta/files/scripts/progression/progression_client.lua")
local pool_editor = dofile_once("mods/noita_kilpakentta/files/scripts/ui/pool_editor.lua")
local upgrades = dofile_once("mods/noita_kilpakentta/files/scripts/progression/upgrades.lua")
local effect_mirror = dofile_once("mods/noita_kilpakentta/files/scripts/player/effect_mirror.lua")
local hit_markers = dofile_once("mods/noita_kilpakentta/files/scripts/ui/hit_markers.lua")
local access = dofile_once("mods/noita_kilpakentta/files/scripts/core/access.lua")
local music = dofile_once("mods/noita_kilpakentta/files/scripts/audio/music.lua")
local wand_editing = dofile_once("mods/noita_kilpakentta/files/scripts/player/wand_editing.lua")
local shield_hud = dofile_once("mods/noita_kilpakentta/files/scripts/ui/shield_hud.lua")
local kit = dofile_once("mods/noita_kilpakentta/files/scripts/player/kit.lua")                    -- 0.3.20
local custom_perks = dofile_once("mods/noita_kilpakentta/files/scripts/perks/custom_perks.lua")   -- 0.3.20
local grace = dofile_once("mods/noita_kilpakentta/files/scripts/player/grace.lua")                 -- 0.3.23
local divine = dofile_once("mods/noita_kilpakentta/files/scripts/perks/divine.lua")                -- 0.3.24
local ducks = dofile_once("mods/noita_kilpakentta/files/scripts/perks/ducks.lua")                  -- 0.3.25
local reflux = dofile_once("mods/noita_kilpakentta/files/scripts/perks/reflux.lua")                -- 0.3.29

-- 0.3.20: right under the shield tile, the frames' outer edges in line (the game's nine-piece frame is drawn about
-- 2 px outside the rectangle it is given)
local M = { tab = "fight", collapsed = false, x = shield_hud.X + 2, y = shield_hud.Y + shield_hud.SIZE + 6,
	fold_n = nil,           -- the fight the panel was folded for (see fold_for_fights)
	open_before = nil,      -- was it open before the fights began? (restored in the waiting room)
	right = nil }           -- 0.3.20: the panel's right edge this frame (nil: not drawn) - the waiting room panel keeps clear
M.W = 246                   -- panel width: four of the game's tabs fit inside
local TABS = { { "fight", "Fight" }, { "arena", "Arenas" }, { "player", "Player" }, { "info", "Info" } }

-- In a fight the cursor is where you aim, and a shot aimed at the open panel presses the button under it (0.3.8 bug
-- report: wands replaced by the starting ones mid-fight - "New match on this map" and "Give loadout" sit right in the
-- aiming area). So every fight starts with the panel folded; [+] opens it for that fight. Back in the waiting room it
-- is as it was before the fights.
local function fold_for_fights(fight)
	if fight and fight.n ~= M.fold_n then
		if M.fold_n == nil then M.open_before = not M.collapsed end
		M.fold_n, M.collapsed = fight.n, true
	elseif not fight and M.fold_n ~= nil then
		M.collapsed = not M.open_before
		M.fold_n, M.open_before = nil, nil
	end
end

local function setting_bool(id, default)
	return config.setting(id, default) == true
end

-- ------------------------------------------------------------------------------------------- layout helper
-- One column of contents inside the panel: lines wrap to its width; once the screen's bottom is near, further lines
-- are counted instead of drawn ("+N more lines").
local function column(gui, x, y, w)
	local _, sh = GuiGetScreenDimensions(gui)
	return { gui = gui, x = x, y = y, w = w, max_y = sh - 14, hidden = 0 }
end

local function room(c, h)
	return c.y + (h or W.LINE) <= c.max_y
end

local function line(c, s, color)
	for _, l in ipairs(W.wrap(c.gui, s, c.w)) do
		if room(c) then
			W.text(c.gui, c.x, c.y, l, color or W.C.text)
			c.y = c.y + W.LINE
		else
			c.hidden = c.hidden + 1
		end
	end
end

local function heading(c, s)
	if not room(c, W.LINE + 4) then return end
	c.y = c.y + 2
	W.text(c.gui, c.x, c.y, s, W.C.title)
	c.y = c.y + W.LINE + 1
end

-- buttons side by side in equal columns; items = { { id, label, fn, opts }, ... } (nil entries leave a gap)
local function grid(c, cols, items)
	local cw = math.floor((c.w - (cols - 1) * W.GAP) / cols)
	local i = 0
	for k = 1, #items do
		local it = items[k]
		local col = i % cols
		if col == 0 and i > 0 then c.y = c.y + W.BUTTON_H + 3 end
		if it then
			if not room(c, W.BUTTON_H) then c.hidden = c.hidden + 1 return end
			local o = it[4] or {}
			o.w = o.w or cw
			local label = W.fit(c.gui, it[2], o.w - 8)
			if W.button(c.gui, it[1], c.x + col * (cw + W.GAP), c.y, label, o) then it[3]() end
		end
		i = i + 1
	end
	c.y = c.y + W.BUTTON_H + 4
end

local function finish(c)
	if c.hidden > 0 then
		W.text(c.gui, c.x, math.min(c.y, c.max_y), string.format("+%d more line(s) - see logger.txt", c.hidden), W.C.dim)
		c.y = math.min(c.y, c.max_y) + W.LINE
	end
	return c.y
end

-- ------------------------------------------------------------------------------------------- Fight tab
-- the full loop (rounds + drafts) and its test shortcuts
local function draw_match(c, app)
	heading(c, "Match")
	if not app.net.is_host() then
		line(c, mcontrol.active and "A match is running." or "Only the host starts matches.", W.C.warn)
		return
	end
	if mcontrol.active then
		line(c, "Running - " .. tostring(mcontrol.phase), W.C.good)
		local row = { { 120, "Stop the match", function() mcontrol.abort(app, "stopped by the host") end,
			{ tooltip = { "Stop the match", "No result; everyone goes back to the waiting room." } } } }
		if mcontrol.phase == "progression" then
			-- 0.3.21: the picks run per player now - Skip ends the whole draft (random picks for what is left) or the test window
			table.insert(row, { 122, "Skip draft / test", function() mcontrol.skip_break(app) end,
				{ tooltip = { "Skip", "Ends the draft (everyone's remaining picks are made at random)\nor the test window, for everyone, now." } } })
		end
		grid(c, 2, row)
	else
		line(c, "Fights, rounds and drafts - the full loop.", W.C.dim)
		grid(c, 2, { { 124, "Start match", function() app.run_test_shortcut("start_match") end,
			{ tooltip = { "Start match", "Starts right away (nobody needs to click Ready).\nAlone you play against the sparring enemies." } } } })
	end
	grid(c, 3, {
		{ 126, "Draft now", function() app.run_test_shortcut("force_draft") end,
			{ tooltip = { "Draft now", "The between-rounds stage right away: spells, perk, upgrade, test window.\nStarts a match first if none is running; a fight in progress is dropped without a result." } } },
		{ 128, "Win round", function() app.run_test_shortcut("win_round") end,
			{ tooltip = { "Win this round", "You take the current round outright (counts as a fight win) - then the round-end draft.\nStarts a match first if none is running." } } },
		{ 130, "Draft pools", function() app.open_pool_editor() end,
			{ tooltip = { "Draft pools", "Which spells (in which column), perks and upgrades the picks offer (outside fights)." } } },
	})
end

local function draw_fight(c, app)
	draw_match(c, app)
	if not mcontrol.active then
		heading(c, "Test fights")
		line(c, "Endless practice - no rounds or drafts.", W.C.dim)
		if app.net.is_host() then
			local sel = arena_preview.selected_id()
			local items = { { 140, "Random arena", function() controller.start_fight(app) end,
				{ tooltip = { "Start a test fight", "On a random arena from the pool." } } } }
			if sel then
				table.insert(items, { 142, "On " .. sel, function() controller.start_fight(app, sel) end,
					{ tooltip = { "Start a test fight", "On the arena chosen in the Arenas tab." } } })
				if registry.is_wild(registry.get(sel)) then
					table.insert(items, { 144, sel .. " HERE", function()
						local p = putil.get_local_player()
						if putil.alive(p) then
							local px, py = EntityGetTransform(p)
							controller.start_fight(app, sel, { px, py })
						end
					end, { tooltip = { "Start it here", "A frame around the terrain you are standing in." } } })
				end
			end
			if controller.session then
				table.insert(items, { 146, "End this fight", function() controller.force_end(app) end })
				table.insert(items, { 148, "Stop test fights", function() controller.stop(app) end })
			end
			grid(c, 2, items)
			if room(c, W.BUTTON_H) then
				local auto = controller.auto_next_override
				if auto == nil then auto = setting_bool("auto_next", true) end
				local cw = math.floor((c.w - W.GAP) / 2)
				local new_auto = W.toggle(c.gui, 150, c.x, c.y, "Auto-next", auto, { w = cw,
					tooltip = { "Auto-next fight", "Test fights only: the next one starts by itself." } })
				if new_auto ~= auto then controller.auto_next_override = new_auto end
				if #app.net.roster() == 1 then
					local sp = controller.sparring_override
					if sp == nil then sp = setting_bool("sparring_enabled", true) end
					local new_sp = W.toggle(c.gui, 152, c.x + cw + W.GAP, c.y, "Sparring", sp, { w = cw,
						tooltip = { "Sparring enemies", "Solo test fights: vanilla enemies on the free spawn points." } })
					if new_sp ~= sp then controller.sparring_override = new_sp end
				end
				c.y = c.y + W.BUTTON_H + 4
			end
		else
			line(c, "Only the host starts fights.", W.C.warn)
		end
	end
	heading(c, "Status")
	for _, l in ipairs(controller.status_lines(app)) do line(c, l, W.C.dim) end
	for _, l in ipairs({ orbs.status() or false, fountains.status() or false, turrets.status() or false,
		saws.status() or false, streams.status(GameGetFrameNum()) or false, seamines.status() or false,
		polymorph.status() or false, grace.status(GameGetFrameNum()) or false,
		divine.status(GameGetFrameNum()) or false, ducks.status(GameGetFrameNum()) or false,
		reflux.status(GameGetFrameNum()) or false }) do
		if l then line(c, l, W.C.good) end
	end
	if client.fight then
		line(c, string.format("You: %s%s", client.fight.phase, death.eliminated and " (eliminated)" or ""), W.C.accent)
	end
end

-- ------------------------------------------------------------------------------------------- Player tab
local function draw_player(c, app)
	local player = putil.get_local_player()
	if not putil.alive(player) then
		line(c, "No player entity", W.C.warn)
		return
	end
	grid(c, 2, {
		{ 300, "Give loadout", function()
			loadout.give_wands(player, config.read_tuning(), GameGetFrameNum(), app.net.my_peer_id())
			app.net.force_update_inventory()
			log.screen("Give loadout: your wands were replaced with the preset ones")
		end, { tooltip = { "Give loadout", "Your wands are replaced with the Mod Settings ones." } } },
		{ 302, "Give test spells", function()
			local n = loadout.give_spells(player, config.split_csv(config.setting("test_spells", "")))
			app.net.force_update_inventory()
			log.screen("gave %s test spells", n)
		end, { tooltip = { "Give test spells", "Mod Settings > Spells > Test spells." } } },
		{ 304, "Refill charges", function()
			log.screen("refilled %s spells", loadout.refill_charges(player))
			app.net.force_update_inventory()
		end, { tooltip = { "Refill spell charges", "Limited-use spells back to full." } } },
		{ 306, "HP from settings", function() putil.set_hp(player, config.read_tuning().starting_hp) end,
			{ tooltip = { "Set HP", "Max HP and HP from Mod Settings > Health & damage." } } },
		{ 308, "Heal", function() putil.heal_full(player) end },
		{ 310, "Cleanse effects", function() putil.cleanse(player) end },
		{ 312, "Training dummy", function() tools.spawn_dummy(player) end },
		{ 314, "Remove dummies", function() tools.remove_dummies() end },
		{ 316, "Sparring enemy", function() tools.spawn_sparring_here(player) end },
		{ 318, "Kill me (test)", function() tools.kill_me(app, player) end,
			{ tooltip = { "Kill me", "Tests the death / elimination path." } } },
	})
	-- 0.3.20: the host's wand-editing rule, for everyone (the Mod Setting Match & fights > Wand editing)
	if room(c, W.BUTTON_H) then
		local anywhere = wand_editing.host_rule() ~= "waiting_room"
		local new_on = W.toggle(c.gui, 320, c.x, c.y, "Wand editing anywhere", anywhere, { w = c.w,
			tooltip = { "Wand editing (everyone)", "ON: every player can edit their wands anywhere, at any time - also in fights.\nOFF: only in the waiting room. Every game follows within 2 s (Mod Settings > Match & fights > Wand editing)." } })
		if new_on ~= anywhere then wand_editing.set_host_rule(new_on and "anywhere" or "waiting_room") end
		c.y = c.y + W.BUTTON_H + 4
	end
	-- 0.3.20: the mod's own perks and the fight kit, for testing (T40)
	heading(c, "Custom perks / kit")
	grid(c, 2, {
		{ 340, "Monstrous Return", function() tools.grant_perk(player, "NK_COMEBACK") end,
			{ tooltip = { "Grant Monstrous Return", "Once per fight: a death in a live fight turns you into a creature instead." } } },
		{ 342, "Child of the Deep", function() tools.grant_perk(player, "NK_AQUATIC") end,
			{ tooltip = { "Grant Child of the Deep", "Fast in water, no drowning; in water in a fight, tentacles lash at enemies near you." } } },
		{ 344, "Mending Sigil", function() tools.grant_perk(player, "NK_STILLNESS") end,
			{ tooltip = { "Grant Mending Sigil", "Stand still: a shield and a sigil; when it is complete you heal to full." } } },
		{ 348, "Divine Intervention", function() tools.grant_perk(player, "NK_DIVINE") end,
			{ tooltip = { "Grant Divine Intervention", "Once per fight: where you fall a holy bomb goes off after 2 s - if it kills, you come back there\nwith half your health. Solo: a sparring enemy it kills counts." } } },
		{ 352, "Acid Reflux", function() tools.grant_perk(player, "NK_REFLUX") end,
			{ tooltip = { "Grant Acid Reflux", "Every 10 s in a fight: 3 s of acid where you aim. You take no damage from acid." } } },
		{ 350, "Duck you!", function() tools.grant_perk(player, "NK_DUCKS") end,
			{ tooltip = { "Grant Duck you!", "When an enemy hurts you in a fight, a Flock of Ducks flies at the nearest enemy (homing).\n7 s to recharge." } } },
		{ 346, "Fight kit now", function()
			if not access.refuse("fight kit") then
				kit.give(app, player, config.read_tuning().fight_potions, GameGetFrameNum())
			end
		end, { tooltip = { "Fight kit now", "What every fight start gives: a water flask, a random starting-list flask, your drafted items." } } },
	})
	heading(c, "You")
	local hp, max_hp = putil.get_hp(player)
	local cd = putil.comp(player, "CharacterDataComponent")
	local fly = cd and ComponentGetValue2(cd, "fly_time_max") or 0
	line(c, string.format("HP %.0f / %.0f   levitation %.1f s", hp * 25, max_hp * 25, fly), W.C.accent)
	line(c, wand_editing.status_line(client.fight), W.C.accent)
	line(c, "Upgrades: " .. upgrades.summary(), W.C.accent)
	line(c, upgrades.speed_line(player), W.C.dim)
	line(c, kit.status_line(), W.C.dim)                     -- 0.3.20
	line(c, custom_perks.status_line(), W.C.dim)            -- 0.3.20
	for _, l in ipairs(tools.dummy_lines()) do line(c, l, W.C.warn) end
	heading(c, "Spike helpers")
	grid(c, 3, {
		{ 330, "S4: cast -5", function() tools.spike_s4(app, player) end,
			{ tooltip = { "S4", "The held wand's cast delay -5." } } },
		{ 332, "S6: Bounce", function() tools.grant_perk(player, "BOUNCE") end,
			{ tooltip = { "S6", "Grants the perk BOUNCE." } } },
		{ 334, "S6: Glass C.", function() tools.grant_perk(player, "GLASS_CANNON") end,
			{ tooltip = { "S6", "Grants the perk GLASS_CANNON." } } },
	})
end

-- ------------------------------------------------------------------------------------------- Info tab
-- the World buttons (host / solo): first in the tab, so a long list of lines below can't push them off the screen
local function draw_world_buttons(c, app)
	grid(c, 2, {
		{ 400, "To the waiting room", function()
			local p = putil.get_local_player()
			if putil.alive(p) then lobby.send_player(p, app.my_slot()) end
		end },
		{ 402, "Rebuild the room", function() lobby.stamp() end,
			{ tooltip = { "Rebuild waiting room", "Stamps the waiting room again (repairs it)." } } },
	})
	if room(c, W.BUTTON_H) then
		-- 0.3.20: All sight lives here now (it was a big switch in the title row)
		local cw = math.floor((c.w - W.GAP) / 2)
		if W.button(c.gui, 404, c.x, c.y, W.fit(c.gui, "Time: " .. environment.mode(), cw - 8), { w = cw,
			tooltip = { "Time of day", "Click: the next one (noon, morning, evening, night, vanilla cycle)." } }) then
			environment.cycle()
		end
		local on = environment.all_sight()
		local new_on = W.toggle(c.gui, 410, c.x + cw + W.GAP, c.y, "All sight", on, { w = cw,
			tooltip = { "All sight", "Everything fully lit, everywhere - for everyone (the host's look).\nMod Settings > Developer > All sight." } })
		if new_on ~= on then environment.toggle_all_sight() end
		c.y = c.y + W.BUTTON_H + 4
	end
	if room(c, W.BUTTON_H) then
		local label = string.format("Arena brightness %d%%", environment.brightness())
		local th = select(2, W.size(c.gui, label))
		W.text(c.gui, c.x, c.y + math.floor((W.BUTTON_H - th) / 2 + 0.5), label)
		local bx = c.x + c.w - 2 * 34 - W.GAP
		if W.button(c.gui, 406, bx, c.y, "-10", { w = 34 }) then environment.step_brightness(-10) end
		if W.button(c.gui, 408, bx + 34 + W.GAP, c.y, "+10", { w = 34 }) then environment.step_brightness(10) end
		c.y = c.y + W.BUTTON_H + 4
	end
end

-- read_only (a guest, 0.3.17): the lines only - no teleport, no rebuild, no light or time controls
-- 0.3.26: the mod's last log lines (core/log.lua keeps them in memory). The release game (noita.exe) writes none of them
-- to logger.txt, so a screenshot of this view is the log: newest at the bottom, as many as fit.
local function draw_log(c)
	heading(c, "Recent log (newest at the bottom)")
	line(c, "noita.exe keeps no mod log - take a screenshot of this when something goes wrong.", W.C.dim)
	local colors = { warn = W.C.bad, screen = W.C.accent, debug = W.C.dim }
	local rows = {}
	local fit = math.floor((c.max_y - c.y) / W.LINE)
	for i = #log.recent, 1, -1 do
		local e = log.recent[i]
		local wrapped = W.wrap(c.gui, string.format("%d %s", e.f, e.t), c.w)
		if #rows + #wrapped > fit then break end
		for k = #wrapped, 1, -1 do table.insert(rows, 1, { wrapped[k], colors[e.l] or W.C.text }) end
	end
	if #rows == 0 then line(c, "(nothing yet)", W.C.dim) end
	for _, r in ipairs(rows) do
		W.text(c.gui, c.x, c.y, r[1], r[2])
		c.y = c.y + W.LINE
	end
end

local function draw_info(c, app, read_only)
	-- 0.3.26: Recent log (everyone - a guest's game has its own log)
	grid(c, 2, {
		{ 205, M.show_log and "Back to info" or "Recent log", function() M.show_log = not M.show_log end,
			{ tooltip = { "Recent log", "The mod's last log lines in this game. noita.exe writes them nowhere else." } } },
		{ 207, "Clear log", function() log.recent = {} end },
	})
	if M.show_log then
		draw_log(c)
		return
	end
	if not read_only then
		draw_world_buttons(c, app)
		heading(c, "This game")
	end
	line(c, string.format("Mode %s   version %s   protocol %s", app.mode, config.VERSION_LABEL, config.PROTOCOL))
	line(c, string.format("Host: %s   me: %s", tostring(app.net.is_host()), tostring(app.net.my_peer_id())))
	local names = {}
	for _, peer in ipairs(app.net.roster()) do
		table.insert(names, app.net.peer_name(peer) .. (client.dead[peer] and " (dead)" or ""))
	end
	line(c, "Players: " .. table.concat(names, ", "))
	for _, l in ipairs(app.net.status_lines()) do line(c, l, W.C.warn) end
	local player = putil.get_local_player()
	if putil.alive(player) then line(c, "My herd: " .. putil.herd_name(player), W.C.dim) end
	line(c, string.format("Arenas: %d   lighting: %s   placement: %s", #registry.list(),
		tostring(config.setting("arena_lighting", "no_fog")), tostring(config.setting("placement", "rotate"))), W.C.dim)
	for _, l in ipairs(back_fill.status_lines()) do line(c, l, W.C.dim) end      -- 0.3.15 (CR-047)
	line(c, effect_mirror.status_line(), W.C.dim)                               -- 0.3.17
	line(c, hit_markers.status_line(), W.C.dim)                                 -- 0.3.17
	line(c, music.status_line(), W.C.dim)                                       -- 0.3.18
	line(c, string.format("World check: %s   lobby %s", world_mode.label(),
		lobby.ready and "ready" or (lobby.stamped and "loading" or "not built")), W.C.good)
	-- 0.3.9 host authority (match/sync.lua): the host's last word, and what every game reports about itself
	local last = sync.last
	if last then
		local f = (type(last.fight) == "table") and string.format(" (fight %s, %s)", tostring(last.fight.n), tostring(last.fight_phase)) or ""
		line(c, "Host says: " .. tostring(last.where) .. f, W.C.accent)
	end
	for peer, st in pairs(sync.statuses) do
		local s = st.p
		line(c, string.format("%s: world %s, %s, %s%s%s", app.net.peer_name(peer), tostring(s.world), tostring(s.where),
			tostring(s.version), s.ghost and ", EW GHOST" or "", (s.takeover == false) and ", no PvP takeover" or ""), W.C.dim)
	end
	if read_only then
		line(c, string.format("Looks (the host's): time %s, brightness %d%%, all sight %s   lighting shader: %s",
			environment.mode(), environment.brightness(), environment.all_sight() and "on" or "off",
			tostring(environment.shader_lighting)), W.C.accent)
		return
	end
	heading(c, "Tuning (Mod Settings)")
	local t = config.read_tuning()
	line(c, string.format("HP %d, dmg x%.2f, lev %.1fs, countdown %ds, limit %ds", t.starting_hp,
		t.damage_multiplier, t.levitation_seconds, t.countdown, t.fight_time_limit), W.C.dim)
	line(c, string.format("Shield %.2f s up / %.1f s cooldown; %d fight win(s) per orb", t.shield_window,
		t.shield_cooldown, t.points_to_win_round), W.C.dim)
	for i, w in ipairs(t.wands) do
		line(c, string.format("Wand %d %s: cap %d, cast %df, recharge %df, mana %d/%d", i, w.name, w.capacity,
			w.cast_delay, w.recharge, w.mana_max, w.mana_charge), W.C.dim)
	end
end

-- one line under the title row when our hooks caught Lua errors (details: console / logger.txt, once per error)
local function draw_errors(c)
	local e = log.errors
	if e.count == 0 then return end
	line(c, string.format("Lua errors: %d (%d distinct) - last in %s, see logger.txt", e.count, e.distinct,
		e.last_where or "?"), W.C.bad)
	local msg = e.last or ""
	if #msg > 140 then msg = msg:sub(1, 137) .. "..." end
	line(c, msg, { 1, 0.65, 0.6 })
	grid(c, 2, { { 200, "Clear the counter", function()
		e.count, e.distinct, e.last, e.last_where, e.seen = 0, 0, nil, nil, {}
	end } })
end

-- ------------------------------------------------------------------------------------------- the panel
-- caller (app.lua) wraps this in GuiIdPushString/GuiIdPop
function M.draw(gui, app)
	fold_for_fights(client.fight)
	local guest = not access.dev_allowed()
	local title = guest and "Kilpakentta info" or "Kilpakentta dev"
	local hidden_by = nil
	if pclient.panel_open or pool_editor.open then hidden_by = "while you pick"
	elseif app.inventory_open() then hidden_by = "while the inventory is open" end
	-- the inventory / a pick panel / the pool editor lies over this panel: only the title row then (a click meant for
	-- a spell slot must not press "Start match" or "Give loadout")
	local folded = M.collapsed or hidden_by ~= nil
	-- folded: as narrow as its title row (the fold button and the title), so it stays clear of everything else
	local tw = W.size(gui, title)
	local row_w = 15 + 6 + tw + 2
	local pw = folded and (row_w + 2 * W.PAD) or M.W
	M.right = M.x + pw
	local key = folded and "dev_folded" or ("dev_" .. (guest and "guest" or M.tab))
	local x, y = W.panel_begin(gui, key, 1, M.x, M.y, pw, { min_h = W.BUTTON_H + 2 * W.PAD })
	local iw = pw - 2 * W.PAD
	-- title row: fold button, title (0.3.20: All sight moved into the Info tab)
	if W.button(gui, 4, x, y, folded and "+" or "-", { w = 15, disabled = hidden_by ~= nil,
		tooltip = { folded and "Open" or "Fold", client.fight and "In a fight a shot aimed at the open panel would press its buttons." or "" } }) then
		M.collapsed = not M.collapsed
	end
	local th = select(2, W.size(gui, title))
	W.text(gui, x + 21, y + math.floor((W.BUTTON_H - th) / 2 + 0.5), title, W.C.title)
	local c = column(gui, x, y + W.BUTTON_H + 5, iw)
	if folded then
		if hidden_by and room(c) then
			W.text(gui, x, c.y, "(" .. hidden_by .. ")", W.C.dim)
			c.y = c.y + W.LINE
		end
		W.panel_end(key, M.y, c.y - 3)
		return
	end
	draw_errors(c)
	if guest then
		line(c, "In another player's game the developer tools are the host's - this is the Info view.", W.C.dim)
		c.y = c.y + 2
		draw_info(c, app, true)
	else
		local picked = W.tabs(gui, 10, x, c.y + 2, TABS, M.tab)
		if picked then M.tab = picked end
		c.y = c.y + W.TAB_H + 2
		W.rule(gui, 8, x, c.y, iw)
		c.y = c.y + 4
		if M.tab == "fight" then draw_fight(c, app)
		elseif M.tab == "arena" then c.y = arena_preview.draw_tab(gui, app, c.x, c.y, c.w)
		elseif M.tab == "player" then draw_player(c, app)
		else draw_info(c, app, false) end
	end
	W.panel_end(key, M.y, finish(c))
end

return M
