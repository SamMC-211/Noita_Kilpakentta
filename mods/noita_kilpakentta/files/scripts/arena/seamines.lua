-- Hanging sea mines (0.3.14, CR-046 Flooding Grounds; user design 2026-12-05: "the mines that hang on chains that
-- generate in the first couple of levels ... for players to hover up to and stand on to gain access to the mine
-- entrance ... and also as a hazard to blow up to kill potentially polymorphed players"). An arena lists them in
-- `seamines` (arena.lua, tools op "seamine").
--   * Entangled Worlds doesn't sync the game's hanging sea mine (it is left out of its list of synced props), so every
--     game hangs its OWN copy once the arena is ready - the turret pattern (D85). files/entities/nk_hanging_seamine.xml
--     is the game's own mine on its own chain (a sturdier chain: players stand on it). The copy carries the net
--     adapter's "keep local" tag.
--   * A blast anywhere is a blast everywhere: when a mine dies in a game (shot, burnt, blown up, fallen off its chain),
--     that game tells everyone ("seamine_blast" { n, k }) and the others set theirs off at once (EntityKill: a death,
--     so it explodes as in the game). The players' shots reach every game anyway (Entangled Worlds replays them), so
--     usually every game blows it up by itself; the message covers the rest (a fire burning in one game only, a chain
--     that broke in one game...).
--   * One use (user choice): a blown mine stays gone for the rest of the fight.
--   * The damage is the game's: a 50 px blast (~25 HP to a player in human form, more than most creatures can take)
--     that spills burning liquid. Each player's own game decides his damage (local health).
local log = dofile_once("mods/noita_kilpakentta/files/scripts/core/log.lua")
local protocol = dofile_once("mods/noita_kilpakentta/files/scripts/net/protocol.lua")
local putil = dofile_once("mods/noita_kilpakentta/files/scripts/player/player_util.lua")

local M = {
	list = {},            -- { k, file, x, y, id, state = "pending" | "hanging" | "blown" }
	fight = nil,          -- fight number they belong to
	local_tag = nil,      -- net adapter's tag for entities that must stay in this game (nil standalone)
	blasts = 0,           -- mines gone off in this game this fight (dev panel / log)
}
M.TAG = "nk_seamine"
M.CHAIN_UP = 210              -- px above the mine the world must exist (the game's chain looks up to 200 px)

-- every game, when a fight starts: arena = registry entry, ox/oy = the stamped area's world position, n = fight
-- number, local_tag = the net adapter's "keep local" tag. The mines are hung by update().
function M.prepare(arena, ox, oy, n, local_tag)
	M.kill_all()
	M.fight, M.local_tag, M.blasts = n, local_tag, 0
	for k, q in ipairs(arena.seamines or {}) do
		table.insert(M.list, { k = k, file = q.file, x = ox + q.x, y = oy + q.y, state = "pending" })
	end
	if #M.list > 0 then log.info("seamines: %d in fight %s", #M.list, tostring(n)) end
end

-- the fight is over / the session stops: away with them, without a bang
function M.kill_all()
	for _, m in ipairs(M.list) do
		if m.id and EntityGetIsAlive(m.id) then putil.kill_quietly(m.id) end
	end
	-- strays (a game quit mid-fight saves them)
	for _, e in ipairs(EntityGetWithTag(M.TAG) or {}) do putil.kill_quietly(e) end
	M.list, M.fight = {}, nil
end

-- the mine's spot and the chain's whole way up exist: the game's chain script fastens the chain when the mine is
-- created - if the world isn't there yet, the mine would fall first
local function spot_ready(m)
	return DoesWorldExistAt(m.x - 12, m.y - M.CHAIN_UP, m.x + 12, m.y + 12)
end

local function hang(m)
	local e = EntityLoad(m.file, m.x, m.y)
	if not e or e == 0 then return end
	-- tags first, in the same frame: Entangled Worlds looks at new entities after this script has run
	EntityAddTag(e, M.TAG)
	if M.local_tag then EntityAddTag(e, M.local_tag) end
	m.id, m.state = e, "hanging"
	log.info("seamines: #%d hung at %d,%d", m.k, m.x, m.y)
end

-- every game, every frame of a fight. may_place = the clean-up stamps are done and the arena is ready (a stamp over a
-- physics body damages it - explosive props went off that way in 0.3.11)
function M.update(app, now, may_place)
	for _, m in ipairs(M.list) do
		if m.state == "pending" then
			if may_place and spot_ready(m) then hang(m) end
		elseif m.state == "hanging" and not EntityGetIsAlive(m.id) then
			m.state, m.id = "blown", nil
			M.blasts = M.blasts + 1
			log.info("seamines: #%d went off here - telling the others", m.k)
			app.net.send(protocol.SEAMINE_BLAST, { n = M.fight, k = m.k })
		end
	end
end

-- "seamine_blast" { n, k } - in every game (the sender's own is already gone: nothing happens there)
function M.on_blast(p)
	if type(p) ~= "table" or M.fight == nil or p.n ~= M.fight then return end
	for _, m in ipairs(M.list) do
		if m.k == p.k then
			if m.state == "hanging" and m.id and EntityGetIsAlive(m.id) then
				m.state = "blown"
				M.blasts = M.blasts + 1
				EntityKill(m.id)                  -- a death: it explodes, as in the game
				m.id = nil
				log.info("seamines: #%d set off by another game's blast", m.k)
			elseif m.state == "pending" then
				m.state = "blown"                 -- never hung here: gone for this fight
			end
		end
	end
end

-- for the dev panel
function M.status()
	if #M.list == 0 then return nil end
	local hanging, pending = 0, 0
	for _, m in ipairs(M.list) do
		if m.state == "hanging" then hanging = hanging + 1 elseif m.state == "pending" then pending = pending + 1 end
	end
	return string.format("sea mines: %d hanging, %d waiting for the arena, %d gone off", hanging, pending, M.blasts)
end

return M
