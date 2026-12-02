-- Perk pick sub-phase (GAME_DESIGN.md §6.2): offer perk_offer perks from files/data/perk_catalog.lua (status ok,
-- vanilla stack limits respected), pick 1, grant with perk_pickup(0, player, PERK_ID, false, false, true)
-- after dofile_once("data/scripts/perks/perk.lua"). EW syncs perks every ~120 frames.
-- TODO(Phase 7): implement; check EW docs/perks_that_dont_work_properly.md first.
local M = {}
return M
