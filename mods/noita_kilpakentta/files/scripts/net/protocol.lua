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
--   [x] match_start  { seed, solo, t = frozen tuning, snapshot }      (Phase 3)
--   [x] match_state  { participants, points, rounds, round_no, fight_no, points_to_win, rounds_to_win, over, winner }
--   phase            { kind, phase_no, round_no, deadline_frame, host_frame, seed, losers, ... }   (Phase 5-6)
--                    0.3.21: kind "draft" { steps, timers, pools = { spells, perk, card, items }, items } - every player
--                    runs the picks in sequence on their own; kind "edit" - the shared test window's countdown;
--                    kind "done". (Before 0.3.21 one message per pick, each with its own pool.)
--   picked           { kind, ids = {...}, names, frozen = id|nil, phase_no }   any->all  choices, shown to everyone;
--                    0.3.21: kind "done" = all of the sender's picks are made (the host's draft stage waits for these)
--   [x] fight_start  { n, arena, ox, oy, slots = {peer -> spawn_index}, t = host tuning, solo }  (Phase 1-2)
--   [x] died         { n, killer = peer|false, desc }    any->all  elimination (Phase 1)
--   [x] fight_end    { n, winner = peer|false, desc, scores }       (Phase 1-2; Phase 3 adds rounds)
--   [x] fights_stopped { n }                             host->all  test-fight session ended
--   [x] peer_info    { version, protocol, world }       any->all  after spawn and when someone joins (Phase 2b.5):
--                                                                  the host refuses fights if worlds differ
--   [x] round_end    { round_no, winner, losers = {...}, deadline_frame, snapshot }   (Phase 3)
--   [x] match_end    { winner|false, standings, snapshot, reason? }                   (Phase 3)
--   [x] ready        { ready = bool }                     any->all  waiting-room ready flags (Phase 3)
--   timer (fast)     { deadline_frame }                             periodic resync of the visible timer
--   [x] shield       { n = fight, dur = frames }          any->all  a player raised their shield (every client raises it
--                                                                  on its copy of that player and reflects locally)
--   [x] state        { where = "free"|"lobby"|"fight", fight = <the fight_start payload>|false, fight_phase,
--                      match = { seed, snapshot, participants }|false }   host->all, every 2 s (0.3.9): the truth.
--                    A client that is not where the host says (missed a message, joined late, restarted) is brought
--                    there: into the running fight (as a spectator if it has no spawn or the fight is already live),
--                    or back into the waiting room.
--   [x] status       { world, where, fight, version, takeover, ghost }   any->all, every 2 s (0.3.9): what each game
--                    reports about itself - the host's setup checklist (who can't play and why) reads it
--   [x] loadout      { seed, t }                          host->one (target) (0.3.9): a player joining a running match
--                    (late, or after a restart) gets the starting loadout when they join at the next round
--   [x] turret_fire  { n = fight, i = turret index, tx, ty }   host->all (0.3.12): an arena turret fires at (tx, ty) -
--                    every game launches the rocket from its own copy of the turret (match/turrets.lua)
--   [x] saw_spawn    { n = fight, k = disc, x, y, vx, vy, speed }   host->all (0.3.13): a saw spawner launches a Giga
--                    disc - every game creates its own (arena/saws.lua)
--   saw_state (fast) { n = fight, d = { {k, x, y, vx, vy, speed}, ... } }   host->all every 10 frames (0.3.13): where the
--                    host's discs are; the others put drifted discs back on track and create missed ones
--   [x] seamine_blast { n = fight, k = mine }           any->all (0.3.14): an arena's hanging sea mine went off in the
--                    sender's game - every game sets off its own copy (arena/seamines.lua)
--   [x] match_extend { snapshot, rounds_to_win, losers, winner }  host->all (0.3.17): the finished match goes on to more orbs
--                    (the host's Continue at the match end); everyone keeps everything, the draft follows
--   [x] player_reset { n }                               any->all (0.3.17): the sender's player was reset for a new game
--                    (player/reset.lua) - every other game rebuilds its EW copy of him a moment later
--   [x] fx           { files = { entity file, ... } }    any->all (0.3.17): the "personal" thrower effects the sender's
--                    own game has on his player (player/effect_mirror.lua) - the others mirror exactly these
--   [x] hit (fast)   { d = displayed damage }            victim->shooter (target) (0.3.17): a hit that really counted in
--                    the victim's game - the shooter's game shows a hit marker (ui/hit_markers.lua)
--   [x] pools        { spells, perks, upgrades, items, creatures }   host->all (0.3.20): the host's draft pool strings,
--                    every 10 s and after an edit - a guest's pool editor shows them read-only (progression/host_pools)
--   [x] perk_fx      { k = "sigil"|"water", on = bool, n = fight }   any->all (0.3.20): the sender's custom perk state that
--                    the others must see or feel - the Mending Sigil being drawn (every game draws it on its copy of
--                    the sender), Child of the Deep in water (every game's copy of the sender lashes out at the local
--                    player with tentacles). perks/custom_perks.lua
--                    0.3.31: k = "monster" { n, left = frames, id | kill = true | out = true } - the sender's Monstrous
--                    Return creature and its clock (started, more time for a kill, ran out): the others' kill feed
--   [x] grace        { on, d = frames left }             any->all (0.3.23): the sender's grace bubble (player/grace.lua)
--   [x] divine       { k = "bomb"|"result"|"revive", n, ... }   (0.3.24): Divine Intervention's holy bomb - see M.DIVINE
--   [x] ducks        { n, t, x, y, tx, ty, m }                 any->all (0.3.25): "Duck you!" - see M.DUCKS
--   [x] reflux       { n, on, d, r }                           any->all (0.3.29): "Acid Reflux" - see M.REFLUX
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
M.FIGHTS_STOPPED = "fights_stopped"   -- host->all: test-fight session ended, restore players (Phase 1-2 dev flow)
M.PEER_INFO = "peer_info"             -- any->all: { version, protocol, world } (Phase 2b.5)
M.MATCH_STATE = "match_state"         -- host->all: scoring snapshot after every fight (Phase 3)
M.SHIELD = "shield"                   -- any->all: { n, dur } a player raised their shield (block / parry)
M.STATE = "state"                     -- host->all every 2 s: where everyone must be (0.3.9)
M.STATUS = "status"                   -- any->all every 2 s: what a game reports about itself (0.3.9)
M.LOADOUT = "loadout"                 -- host->one: the starting loadout for a player joining mid-match (0.3.9)
M.TURRET_FIRE = "turret_fire"         -- host->all: an arena turret fires; every game replays the shot (0.3.12)
M.SAW_SPAWN = "saw_spawn"             -- host->all: a Giga disc is launched; every game creates its own (0.3.13)
M.SAW_STATE = "saw_state"             -- host->all (fast): where the host's discs are; others follow (0.3.13)
M.SEAMINE_BLAST = "seamine_blast"     -- any->all: a hanging sea mine went off; every game sets its copy off (0.3.14)
M.MATCH_EXTEND = "match_extend"       -- host->all: the finished match goes on to more orbs (0.3.17)
M.PLAYER_RESET = "player_reset"       -- any->all: the sender's player was reset for a new game (0.3.17)
M.FX = "fx"                           -- any->all: the thrower effects on the sender's own player (0.3.17)
M.HIT = "hit"                         -- victim->shooter (fast): a hit that counted, for the hit marker (0.3.17)
M.POOLS = "pools"                     -- host->all: the host's draft pool strings, for the guests' editors (0.3.20)
M.PERK_FX = "perk_fx"                 -- any->all: a custom perk's state the others must see / feel (0.3.20)
M.GRACE = "grace"                     -- any->all: { on, d = frames left } the sender's grace bubble (0.3.23, player/grace.lua)
M.DIVINE = "divine"                   -- Divine Intervention's holy bomb (0.3.24, perks/divine.lua), by k:
                                      --   "bomb"   owner->all { n, x, y, d, r }: every game sets off its own copy there
                                      --   "result" any->all   { n, owner, hit, who }: what it did in the sender's game
                                      --            (the host acts on it: the victim's game decides the hit)
                                      --   "revive" host->all  { n, peer, x, y, hp }: the owner is back in the fight
M.REFLUX = "reflux"                   -- any->all: { n, on, d = frames, r = drops a frame } "Acid Reflux" - the sender
                                      -- throws up acid (on) / stops early (not on); every game pours its own (0.3.29,
                                      -- perks/reflux.lua)
M.DUCKS = "ducks"                     -- any->all: { n, t = target peer|false, x, y, tx, ty, m } "Duck you!" - every game
                                      -- casts its own Flock of Ducks from the sender at its view of the target (0.3.25,
                                      -- perks/ducks.lua)

-- progression sub-phase kinds
M.KIND_SPELLS = "spells"
M.KIND_PERK = "perk"
M.KIND_CARD = "card"
M.KIND_EDIT = "edit"

return M
