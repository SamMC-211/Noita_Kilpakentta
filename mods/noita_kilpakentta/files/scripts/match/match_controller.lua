-- HOST-authoritative match flow (GAME_DESIGN.md §4). States:
--   lobby -> (match_start) -> progression* -> countdown -> fight -> fight_over -> [round_over -> progression]
--   -> ... -> match_over
-- * Fight ends when <= 1 player (or team) is alive, or by sudden death. Draw = no point, fight is replayed.
-- * Round = first to points_to_win_round fight wins. Match = first to rounds_to_win_match_{duel,ffa}.
-- * After every round (and once at match start if start_with_progression) everyone enters the progression phase;
--   round losers get the loser bonus.
-- Uses core/state_machine.lua; broadcasts via ew_adapter RPCs (protocol.lua); clients apply results locally.
-- TODO(Phase 3): implement. Poll adapter.players() each frame: EW has no "player left" hook.
local M = {}
return M
