-- Match UI (Phase 3): the waiting-room panel (ready-up, host Start Match, round break timer, standings).
-- Immediate-mode GUI, drawn by app.lua every frame for every player. In fights the scoreboard is the row of round
-- orbs (ui/orb_hud.lua, 0.3.5).
-- 0.3.18 (user: "The dev panel & the waiting room UI needs to be cleaned up so it looks better like an actual addition
-- to the game rather than hokey text"): one framed panel at the top centre in the game's own style (ui/widgets.lua):
-- title row, the players with their ready state, what keeps the host from starting, the host's "Fight wins per orb"
-- (user: "a UI element to allow you to change the amount of rounds that you have to play before drafting again"),
-- and real buttons. The panel itself never takes a click - only its buttons do (wands are test-fired in this room).
local mclient = dofile_once("mods/noita_kilpakentta/files/scripts/match/match_client.lua")
local mcontrol = dofile_once("mods/noita_kilpakentta/files/scripts/match/match_controller.lua")
local fclient = dofile_once("mods/noita_kilpakentta/files/scripts/match/fight_client.lua")
local lobby = dofile_once("mods/noita_kilpakentta/files/scripts/world/lobby.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")
local pclient = dofile_once("mods/noita_kilpakentta/files/scripts/progression/progression_client.lua")
local pool_editor = dofile_once("mods/noita_kilpakentta/files/scripts/ui/pool_editor.lua")
local config = dofile_once("mods/noita_kilpakentta/files/scripts/core/config.lua")
local sync = dofile_once("mods/noita_kilpakentta/files/scripts/match/sync.lua")
local W = dofile_once("mods/noita_kilpakentta/files/scripts/ui/widgets.lua")
local dev_panel = dofile_once("mods/noita_kilpakentta/files/scripts/dev/dev_panel.lua")

-- 0.3.20 (user, screenshot noita_fT8guXjTRp: "Trim the left side of the main UI element in the middle of the screen that
-- shows up in the lobby since it is sitting behind an inventory slot and allow it to be minimized similar to the dev
-- menu (as of right now it annoyingly covers too much screen right now)"):
--   * its left edge starts right of the hotbar's last slot (x ~180) - the right edge stays where it was - and right of
--     the open dev panel when there is one;
--   * a fold button on its title row: folded it is that row only (the title, the timer, and the Ready switch);
--   * while the inventory is open it is folded and sits under the inventory's spell row (which covers y 17-42).
local M = { start_armed_until = 0, new_armed_until = 0, collapsed = false }
M.CONFIRM_FRAMES = 180
M.W = 288                  -- panel width (0.3.20: 310 -> 288, trimmed on the left)
M.RIGHT_OFF = 155          -- its right edge this far right of the screen's centre (as before 0.3.20: 310 / 2)
M.HOTBAR_END = 186         -- the hotbar's eight slots end at x ~180
M.Y = 24                   -- under the top edge, clear of the hotbar's row
M.Y_INV = 46               -- 0.3.20: under the open inventory's spell row

-- the panel's left edge: right of the hotbar, and of the dev panel when that is drawn
local function left_edge(sw)
	local x0 = math.max(M.HOTBAR_END, math.floor(sw / 2 + M.RIGHT_OFF - M.W))
	if dev_panel.right then x0 = math.max(x0, dev_panel.right + 6) end
	return math.min(x0, sw - M.W - 4)
end

-- this game's player takes part in the running match (a latecomer watches until the host lets them in)
local function i_play(app)
	local me = app.net.my_peer_id()
	for _, p in ipairs(mclient.match and mclient.match.participants or {}) do
		if p == me then return true end
	end
	return false
end

-- the panel's column: wrapped lines and rows of buttons, top to bottom
local function column(gui, x, y, w)
	return { gui = gui, x = x, y = y, w = w }
end

local function line(c, s, color)
	c.y = W.paragraph(c.gui, c.x, c.y, c.w, s, color or W.C.text)
end

-- a name on the left, a state on the right
local function row(c, left, right, lc, rc)
	local rw = W.size(c.gui, right)
	W.text(c.gui, c.x + 4, c.y, W.fit(c.gui, left, c.w - rw - 14), lc or W.C.text)
	W.text(c.gui, c.x + c.w - rw, c.y, right, rc or W.C.dim)
	c.y = c.y + W.LINE
end

local function rule(c, id)
	c.y = c.y + 2
	W.rule(c.gui, id, c.x, c.y, c.w)
	c.y = c.y + 4
end

-- 0.3.9 (user choice "block starts until right"): the host sees everything that keeps a start from working
local function problems_block(c, app)
	local problems = app.setup_problems and app.setup_problems() or {}
	if #problems == 0 then return end
	rule(c, 20)
	line(c, app.net.is_host() and "Can't start yet:" or "Your game can't play yet:", W.C.bad)
	for i, p in ipairs(problems) do
		if i > 6 then
			line(c, string.format("... and %d more", #problems - 6), { 1, 0.65, 0.6 })
			break
		end
		line(c, "- " .. p, { 1, 0.72, 0.68 })
	end
end

-- 0.3.18: fight wins per orb - the host's -/+, everyone else sees the host's number
local function points_row(c, app, disabled)
	local label = "Fight wins per orb"
	if app.net.is_host() then
		local n = mcontrol.points_setting()
		local v = W.stepper(c.gui, 40, c.x, c.y, label, n, config.POINTS_MIN, config.POINTS_MAX, { disabled = disabled,
			tooltip = { label, "How many fight wins complete an orb (a round) - then everyone drafts.\nThe orbs split into this many pieces. Between rounds it takes effect at once." } })
		if v ~= n then mcontrol.set_points_to_win(app, v) end
		if mcontrol.pending_points then
			local s = "from the next round"
			W.text(c.gui, c.x + c.w - W.size(c.gui, s), c.y + 3, s, W.C.dim)
		end
		c.y = c.y + W.BUTTON_H + 4
	else
		local n = (mclient.match and mclient.match.points_to_win) or (sync.last and sync.last.points) or nil
		row(c, label, n and string.format("%d  (the host's)", n) or "the host's", W.C.text, W.C.title)
		c.y = c.y + 2
	end
end

-- 0.3.17 (user 2026-12-06): when someone has won the match the host chooses - Continue (everyone keeps everything, the
-- target goes up by mcontrol.EXTEND_BY orbs, the draft follows) or New game (two clicks: perks, upgrades, HP, wands,
-- spells and orbs reset, a fresh match starts). Nobody has to click Ready for either.
local function match_end_choice(c, app, now, disabled)
	local target = (mclient.match and mclient.match.rounds_to_win or 0) + mcontrol.EXTEND_BY
	if not app.net.is_host() then
		line(c, string.format("The host chooses: continue to %d orbs (everyone keeps everything) or a new game.", target),
			W.C.accent)
		return
	end
	local ok, why = mcontrol.can_extend(app)
	local okn, whyn = mcontrol.can_start(app, true)
	local armed = now < M.new_armed_until
	local bw = math.floor((c.w - W.GAP) / 2)
	if W.button(c.gui, 50, c.x, c.y, string.format("Continue: first to %d", target), { w = bw, disabled = disabled or not ok,
		color = W.C.good, tooltip = { "Continue", "Everyone keeps everything: orbs, wands, spells, perks and upgrades.\nThe draft follows right away (everyone but the winner gets the loser bonus)." } }) then
		mcontrol.extend_match(app)
	end
	if W.button(c.gui, 52, c.x + bw + W.GAP, c.y, armed and "Confirm: new game" or "New game", { w = bw,
		disabled = disabled or not okn, selected = armed, color = armed and W.C.warn or nil,
		tooltip = { "New game", "Perks, upgrades, HP, wands, spells and orbs all reset;\na fresh match starts with the opening draft." } }) then
		if armed then
			M.new_armed_until = 0
			mcontrol.start_match(app, true)
		else
			M.new_armed_until = now + M.CONFIRM_FRAMES
		end
	end
	c.y = c.y + W.BUTTON_H + 3
	if armed then line(c, "Click again: a new game - everything resets.", W.C.warn) end
	if not ok and why then line(c, "Continue: " .. why, W.C.dim) end
	if not okn and whyn then line(c, "New game: " .. whyn, W.C.dim) end
end

-- the panel's title and the line under it; nil = no panel now
local function heading(app, now)
	if pclient.kind == "edit" then
		-- 0.3.21: this player's picks are done; the shared countdown starts once everyone's are
		if pclient.edit_deadline then
			local left = math.max(0, math.ceil((pclient.edit_deadline - now) / 60))
			return "Test window", string.format("next fight in %d s", left),
				"Edit and try your wands, then click Ready."
		end
		local still = 0
		for _, peer in ipairs(app.net.roster()) do
			local s = pclient.summary[peer]
			if not (s and s.done) then still = still + 1 end
		end
		return "Test window", string.format("%d still picking", still),
			"Your picks are done - edit and try your wands, then click Ready."
	elseif mclient.phase == "round_break" then
		return string.format("Round %d to %s", mclient.round and mclient.round.round_no or 0,
			mclient.name_of(app, mclient.round and mclient.round.winner)), "", nil
	elseif mclient.phase == "match_over" and mclient.result then
		if mclient.result.winner then
			return mclient.name_of(app, mclient.result.winner) .. " won the match!", "", nil
		end
		return "Match stopped", "", (mclient.result.reason and (mclient.result.reason .. " - ") or "") .. "ready up for a new one."
	elseif mclient.phase == "idle" then
		return "Waiting room", string.format("%d player(s)", #app.net.roster()),
			"Click Ready; the host starts the match when everyone is ready."
	end
	return nil
end

-- 0.3.20: the title row - fold button, title, the line's right-hand text and, folded, the Ready switch (the test window
-- ends when everyone is Ready, so it stays in reach). Returns the next free y.
local function title_row(c, app, title, right, folded, inv, show_ready)
	local gui = c.gui
	if W.button(gui, 3, c.x, c.y, folded and "+" or "-", { w = 15, disabled = inv,
		tooltip = { folded and "Open" or "Fold", folded and "Show the whole waiting room panel."
			or "Only this line - the panel takes less room." } }) then
		M.collapsed = not M.collapsed
	end
	local th = select(2, W.size(gui, title))
	local ty = c.y + math.floor((W.BUTTON_H - th) / 2 + 0.5)
	local rx = c.x + c.w
	if folded and show_ready then
		local mine = mclient.ready[app.net.my_peer_id()] == true
		local bw = 52
		if W.button(gui, 66, rx - bw, c.y, mine and "Ready!" or "Ready", { w = bw, disabled = inv, selected = mine,
			color = mine and W.C.good or nil,
			tooltip = { mine and "Ready" or "Not ready", mine and "Click to take it back." or "Click when you are ready to play." } }) then
			mclient.set_ready(app, not mine)
		end
		rx = rx - bw - W.GAP
	end
	if right and right ~= "" then
		local rw = W.size(gui, right)
		W.text(gui, rx - rw, ty, right, W.C.dim)
		rx = rx - rw - 8
	end
	W.text(gui, c.x + 21, ty, W.fit(gui, title, rx - c.x - 21), W.C.title)
	c.y = c.y + W.BUTTON_H + 2
	if not folded then
		W.rule(gui, 2, c.x, c.y, c.w)
		c.y = c.y + 4
	end
	return c.y
end

-- in the waiting room: who is ready, the Ready toggle, the host's Start Match / Skip, standings
local function waiting_panel(gui, app, now)
	local player = putil.get_local_player()
	if not putil.alive(player) then return end
	local px, py = EntityGetTransform(player)
	if not lobby.contains(px, py) and mclient.phase == "idle" then return end   -- only in the room (or during breaks)
	local sw = GuiGetScreenDimensions(gui)
	local x0 = left_edge(sw)
	-- the open inventory (wand editing) lies over the top of the screen: folded, under its spell row, buttons off
	local inv = app.inventory_open()
	local y0 = inv and M.Y_INV or M.Y
	if mclient.phase == "match" and not i_play(app) and lobby.contains(px, py) then
		local x, y = W.panel_begin(gui, "wait_late", 1, x0, y0, M.W)
		local c = column(gui, x, y, M.W - 2 * W.PAD)
		c.y = W.title(gui, 2, c.x, c.y, c.w, "A match is running")
		line(c, "You join it at the next round - with the starting wands and no orbs.", W.C.warn)
		W.panel_end("wait_late", y0, c.y)
		return
	end
	local title, right, sub = heading(app, now)
	if not title then return end
	-- players (after a won match the host chooses what comes next: nobody needs to be ready)
	local decided = mclient.phase == "match_over" and mclient.result and mclient.result.winner
	local folded = M.collapsed or inv
	local key = "wait_" .. tostring(mclient.phase) .. (pclient.kind or "") .. (folded and "_f" or "")
	local x, y = W.panel_begin(gui, key, 1, x0, y0, M.W)
	local c = column(gui, x, y, M.W - 2 * W.PAD)
	c.y = title_row(c, app, title, right, folded, inv, not decided)
	if folded then
		W.panel_end(key, y0, c.y - 2)
		return
	end
	if sub then line(c, sub, W.C.dim) end
	local me = app.net.my_peer_id()
	if not decided then
		for _, peer in ipairs(app.net.roster()) do
			local ok = mclient.ready[peer]
			row(c, app.net.peer_name(peer) .. ((peer == me) and "  (you)" or ""), ok and "READY" or "not ready",
				W.C.text, ok and W.C.good or W.C.dim)
		end
	end
	-- standings after a match
	if mclient.phase == "match_over" and mclient.result and mclient.result.standings then
		rule(c, 10)
		line(c, "Standings", W.C.title)
		for i, s in ipairs(mclient.result.standings) do
			row(c, string.format("%d. %s", i, mclient.name_of(app, s.id)), string.format("%d orb(s)", s.rounds or 0))
		end
	end
	-- outside a running match: what keeps the host from starting (the host), or this game from playing (a player)
	if not mcontrol.active and (mclient.phase == "idle" or mclient.phase == "match_over") then problems_block(c, app) end
	rule(c, 30)
	-- (the open inventory folds this panel - 0.3.20; its buttons stayed off then anyway: a click meant for a spell slot
	-- must never land on them - 0.3.2, an accidental Start match replaced a wand being edited)
	points_row(c, app, inv)
	if decided then
		match_end_choice(c, app, now, inv)
	else
		local mine = mclient.ready[me] == true
		local bx = c.x
		local clicked, _, _, bw = W.button(gui, 60, bx, c.y, mine and "Ready!" or "Ready", { w = 70, disabled = inv,
			selected = mine, color = mine and W.C.good or nil,
			tooltip = { mine and "Ready" or "Not ready", mine and "Click to take it back." or "Click when you are ready to play." } })
		if clicked then mclient.set_ready(app, not mine) end
		bx = bx + bw + W.GAP
		if app.net.is_host() then
			if mcontrol.active and mcontrol.phase == "progression" then
				if W.button(gui, 62, bx, c.y, "Skip", { w = 60, disabled = inv,
					tooltip = { "Skip", "Ends the draft (everyone's remaining picks are made at random)\nor the test window, for everyone, now." } }) then
					mcontrol.skip_break(app)
				end
			elseif not mcontrol.active then
				local ok, why = mcontrol.can_start(app)
				local armed = now < M.start_armed_until
				-- two clicks: a match start replaces everyone's inventory with the starting loadout
				if W.button(gui, 64, bx, c.y, armed and "Confirm start" or "Start match", { w = 100, disabled = inv or not ok,
					selected = armed, color = armed and W.C.warn or W.C.good,
					tooltip = { "Start match", "A new game: everyone gets the starting wands; perks and upgrades reset." } }) then
					if armed then
						M.start_armed_until = 0
						mcontrol.start_match(app)
					else
						M.start_armed_until = now + M.CONFIRM_FRAMES
					end
				end
				if not ok and why then c.after = "Start match: " .. why end
				if armed then c.after = "Click again to start - everyone's wands, perks and upgrades reset." end
			end
		end
		c.y = c.y + W.BUTTON_H + 3
	end
	-- the pool editor: anyone (the picks use the host's pools) - at the right end of the Ready row, or on its own row
	-- under the Continue / New game choice
	local pools_y = c.y - W.BUTTON_H - 3
	if decided then
		pools_y = c.y
		c.y = c.y + W.BUTTON_H + 3
	end
	local guest = not app.net.is_host()
	if W.button(gui, 70, c.x + c.w - 74, pools_y, "Draft pools", { w = 74, disabled = inv,
		tooltip = { "Draft pools", guest and "See which spells, perks, items and upgrades the host's picks offer (view only -\nonly the host changes them)."
			or "Choose which spells, perks, items and upgrades the picks offer\n(and the spells' columns, and the custom perks' settings)." } }) then
		app.open_pool_editor()
	end
	if c.after then line(c, c.after, W.C.dim) end
	W.panel_end(key, y0, c.y)
end

function M.draw(gui, app, now)
	if pclient.kind and pclient.kind ~= "edit" then return end      -- the pick panel is up
	if pool_editor.open then return end
	-- in a fight (also while the orb board shows after it): the round orbs at the top are the scoreboard
	-- (ui/orb_hud.lua, drawn with the fight HUD); this panel belongs to the waiting room
	if fclient.fight then return end
	waiting_panel(gui, app, now)
end

return M
