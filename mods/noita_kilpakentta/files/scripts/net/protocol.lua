-- Network protocol catalog (documentation + message-kind constants).
--
-- Transport (defined in ew_adapter.bind, in this exact order - EW RPC ids are POSITIONAL):
--   1. hello(version, protocol)          reliable, everywhere   - version handshake after spawn
--   2. msg(kind, target, payload)        reliable, everywhere   - all game messages
--   3. msg_fast(kind, target, payload)   unreliable, everywhere - timer ticks / cosmetic updates
-- target = false for broadcast, or a peer id (EW Lua cannot unicast: everyone receives, others ignore it).
-- payload = a plain table/value (EW serialises with bitser). No functions, no entity ids that differ per client.
-- Messages are DROPPED until the local player has spawned (EW ctx.ready) - nothing can be sent before that.
-- Standalone mode uses net_local.lua with the same send/on API (loopback, this client is host).
--
-- Message kinds (host->all unless noted). [x] = implemented.
--   lobby_settings   { settings }                         final lobby settings at match start (Phase 10)
--   ready            { ready = bool }            any->all  ready-up / finished early (Phase 5/10)
--   match_start      { seed, roster = {peer,...} }        (Phase 3)
--   phase            { kind, phase_no, round_no, deadline_frame, losers = {peer,...} }   (Phase 5)
--   picked           { kind, ids = {...}, frozen = id|nil, wand = 1|2 }   any->all  choices, shown to everyone
--   fight_start      { fight_no, arena_id, origin = {x,y}, slots = {peer -> spawn_index} }   (Phase 2/3)
--   died             { fight_no, killer = peer|false }    any->all  elimination (Phase 1)
--   fight_end        { fight_no, winner = peer|false, scores }      (Phase 3)
--   round_end        { round_no, winner = peer, losers = {...} }    (Phase 3)
--   match_end        { winner = peer, scores }                      (Phase 3)
--   timer (fast)     { deadline_frame }                             periodic resync of the visible timer
local M = {}

M.LOBBY_SETTINGS = "lobby_settings"
M.READY = "ready"
M.MATCH_START = "match_start"
M.PHASE = "phase"
M.PICKED = "picked"
M.FIGHT_START = "fight_start"
M.DIED = "died"
M.FIGHT_END = "fight_end"
M.ROUND_END = "round_end"
M.MATCH_END = "match_end"
M.TIMER = "timer"

-- progression sub-phase kinds
M.KIND_SPELLS = "spells"
M.KIND_PERK = "perk"
M.KIND_CARD = "card"
M.KIND_EDIT = "edit"

return M
