-- The "personal" thrower spells in multiplayer (0.3.17; user 2026-12-06: "a friend had hit me with a spell that gave me
-- personal fireball thrower, in subsequent rounds this spell wasn't visible to me but on his client I was still throwing
-- fireballs and was able to set him on fire").
-- Personal Fireball Thrower / Lightning Caster / Tentacler / Gravity Field put an effect entity on whoever the shot hits:
-- a child of the target that throws fireballs (or calls lightning, tentacles, a gravity field) for 5000 frames. Entangled
-- Worlds replays every shot in every game, so the shooter's game hits ITS copy of the target and puts the effect on that
-- copy - whether or not the target was really hit in their own game. EW's effect sync carries only game effects and
-- projectiles, never these, and nothing ever cleans EW's copies: the copy kept throwing fireballs in the shooter's game
-- alone, fights later, and they burned the shooter.
-- Now each player's own game decides, as for damage: it reports which of these effects its own player has (protocol
-- "fx", when that changes and every 2 s while there are any), and every other game gives its copy of that player
-- exactly those - an effect the shooter's hit put on the copy disappears at once unless the target has it too, and one
-- the target does have runs on every copy, so everyone sees the same thrower and each game decides its own player's
-- damage from what it sees.
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")

local M = {
	sent = "",            -- the last list this game sent (sorted, comma separated)
	sent_frame = -9999,
	remote = {},          -- peer -> { files = { file -> true }, frame = when it arrived }
	stripped = 0,         -- copies' effects removed (dev panel)
	mirrored = 0,         -- effects put on copies (dev panel)
}

M.EFFECTS = {
	["data/entities/misc/fireball_ray_enemy.xml"] = "Personal Fireball Thrower",
	["data/entities/misc/lightning_ray_enemy.xml"] = "Personal Lightning Caster",
	["data/entities/misc/tentacle_ray_enemy.xml"] = "Personal Tentacler",
	["data/entities/misc/gravity_field_enemy.xml"] = "Personal Gravity Field",
}
M.KEEPALIVE = 120     -- frames between repeats of a non-empty list
M.STALE = 360         -- frames without word from a player: their copy keeps none of these

-- the tracked effect entities on `body`: file -> entity
local function effects_on(body)
	local out = {}
	for _, child in ipairs(EntityGetAllChildren(body) or {}) do
		local f = EntityGetFilename(child)
		if M.EFFECTS[f] then out[f] = child end
	end
	return out
end

local function list_string(set)
	local keys = {}
	for f in pairs(set) do keys[#keys + 1] = f end
	table.sort(keys)
	return table.concat(keys, ","), keys
end

-- this game's own player (or the creature they are polymorphed into): report what it has
local function report(app, now)
	local body = putil.get_controlled()
	local have = putil.alive(body) and effects_on(body) or {}
	local s, keys = list_string(have)
	if s ~= M.sent or (s ~= "" and now - M.sent_frame >= M.KEEPALIVE) then
		M.sent, M.sent_frame = s, now
		app.net.send(protocol.FX, { files = keys })
	end
end

-- another player's report (every game, the sender's own ignored)
function M.on_message(app, p, sender)
	if type(p) ~= "table" or sender == nil or sender == app.net.my_peer_id() then return end
	local set = {}
	for _, f in ipairs(type(p.files) == "table" and p.files or {}) do
		if M.EFFECTS[f] then set[f] = true end
	end
	M.remote[sender] = { files = set, frame = GameGetFrameNum() }
end

-- every copy of another player: exactly the effects that player's own game reported
local function mirror(app, now)
	local me = app.net.my_peer_id()
	for _, peer in ipairs(app.net.roster()) do
		if peer ~= me then
			local body = app.net.peer_entity(peer)
			if body and body ~= 0 and EntityGetIsAlive(body) then
				local r = M.remote[peer]
				local want = (r and now - r.frame <= M.STALE) and r.files or {}
				local have = effects_on(body)
				for f, e in pairs(have) do
					if not want[f] then
						EntityKill(e)
						M.stripped = M.stripped + 1
						log.debug("fx: %s on %s's copy removed (not in their own game)", M.EFFECTS[f], app.net.peer_name(peer))
					end
				end
				for f in pairs(want) do
					if not have[f] then
						local x, y = EntityGetTransform(body)
						local e = EntityLoad(f, x, y)
						if e and e ~= 0 then
							EntityAddChild(body, e)
							M.mirrored = M.mirrored + 1
							log.info("fx: %s has %s in their own game - shown here too", app.net.peer_name(peer), M.EFFECTS[f])
						end
					end
				end
			end
		end
	end
end

-- every frame, every game: a hit on a copy is undone before the effect's first throw (it acts every 10 frames)
function M.update(app, now)
	if app.mode ~= "ew" then return end
	report(app, now)
	mirror(app, now)
end

-- dev panel
function M.status_line()
	local n = 0
	for _ in pairs(M.remote) do n = n + 1 end
	return string.format("thrower effects: mine [%s]  copies: %d mirrored, %d removed  (%d players reported)",
		M.sent == "" and "none" or M.sent:gsub("data/entities/misc/", ""), M.mirrored, M.stripped, n)
end

return M
