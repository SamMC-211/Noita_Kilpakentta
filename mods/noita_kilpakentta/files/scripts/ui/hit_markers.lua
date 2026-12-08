-- Hit markers (0.3.17; user 2026-12-06: "a friend sees their spell hitting/damaging me but I don't actually take any
-- damage", answer: "Hit markers").
-- That desync is how Entangled Worlds works: each player's own game decides whether he was hit - every shot is replayed
-- there from where the shooter appears in it, about one ping late - and EW makes the other players' bodies in your game
-- immortal (system/local_health: a hit on them does next to nothing). A shot can hit on the shooter's screen and miss
-- in the victim's game, and the other way round.
-- The victim's game now tells the shooter about every hit that really counted (protocol "hit", sent to him only); the
-- shooter's game shows the damage as a number rising over the victim. A hit you see without a number didn't count.
--   victim:  player/damage_hook.lua queues "<entity responsible>:<damage>;" in Globals nk_hitq; collect() maps the
--            entity to its player (EW's copy of him) and sends the sum every SEND_EVERY frames
--   shooter: on_message() adds a marker; draw() shows it over EW's copy of the victim
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local gui_util = dofile_once("mods/noita_kilpakentta/files/scripts/ui/gui.lua")

local M = {
	pending = {},         -- victim side: shooter peer -> displayed damage not sent yet
	last_send = 0,
	markers = {},         -- shooter side: { peer, d, f, dx, x, y }
	sent = 0, shown = 0,  -- dev panel
}
M.QUEUE = "nk_hitq"
M.SEND_EVERY = 6          -- frames: hits from one shooter within this are summed into one marker
M.LIFE = 70               -- frames a marker shows
M.MAX = 14

-- victim side, every frame (EW mode)
function M.collect(app, now)
	local q = GlobalsGetValue(M.QUEUE, "")
	if q ~= "" then
		GlobalsSetValue(M.QUEUE, "")
		local me = app.net.my_peer_id()
		for ent, dmg in string.gmatch(q, "(%d+):([%deE%.%-%+]+);") do
			local peer = app.net.peer_of_entity(tonumber(ent))
			if peer and peer ~= me then
				M.pending[peer] = (M.pending[peer] or 0) + (tonumber(dmg) or 0) * 25
			end
		end
	end
	if next(M.pending) and now - M.last_send >= M.SEND_EVERY then
		M.last_send = now
		for peer, d in pairs(M.pending) do
			if d >= 0.5 then
				app.net.send_fast(protocol.HIT, { d = math.floor(d + 0.5) }, peer)
				M.sent = M.sent + 1
			end
		end
		M.pending = {}
	end
end

-- shooter side: the victim's game says a hit of ours counted (targeted at us; the sender is the victim)
function M.on_message(app, p, sender)
	if type(p) ~= "table" or not sender or sender == app.net.my_peer_id() then return end
	local d = tonumber(p.d) or 0
	if d <= 0 then return end
	M.shown = M.shown + 1
	table.insert(M.markers, { peer = sender, d = d, f = GameGetFrameNum(), dx = ((M.shown % 5) - 2) * 5 })
	if #M.markers > M.MAX then table.remove(M.markers, 1) end
end

-- every frame (drawn non-interactive by app.lua)
function M.draw(gui, app, now)
	for i = #M.markers, 1, -1 do
		local m = M.markers[i]
		local age = now - m.f
		if age > M.LIFE then
			table.remove(M.markers, i)
		else
			local e = app.net.peer_entity(m.peer)
			if e and e ~= 0 and EntityGetIsAlive(e) then m.x, m.y = EntityGetTransform(e) end
			if m.x then
				local gx, gy = gui_util.world_to_gui(gui, m.x + m.dx, m.y - 20 - age * 0.3)
				local s = tostring(m.d)
				local tw = GuiGetTextDimensions(gui, s)
				GuiColorSetForNextWidget(gui, 1, 0.85, 0.3, math.max(0, 1 - age / M.LIFE))
				GuiText(gui, gx - tw / 2, gy, s)
			end
		end
	end
end

function M.status_line()
	return string.format("hit markers: %d hits reported to shooters, %d shown here", M.sent, M.shown)
end

return M
