-- Progression phase orchestration (GAME_DESIGN.md §6), run for EVERY player simultaneously after each round:
--   1. spell draft (pick spell_picks [+loser bonus], optionally freeze one)  -> draft/spell_draft.lua
--   2. perk pick (1 of perk_offer Holy Mountain perks)                       -> perks/perk_draft.lua
--   3. card pick (1 of card_offer wand-stat cards, on every wand you carry)  -> cards/card_registry.lua
--   4. edit + test window (edit_window seconds, private room, training dummy) -> phases/edit_window.lua
-- Each sub-phase has a timer; on timeout a random choice is made for the player. Players can finish early
-- (phase_done RPC); the host advances when everyone is done or the deadline passes.
-- TODO(Phase 5): implement.
local M = {}
return M
