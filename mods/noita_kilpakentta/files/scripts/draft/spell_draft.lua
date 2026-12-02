-- Spell draft sub-phase (GAME_DESIGN.md §6.1): per player, build an offer of draft_categories[c] spells per
-- enabled category (host-seeded, no duplicates), include the player's frozen spell (if any) and apply the freeze
-- penalty, let the player pick spell_picks (+loser bonus) and optionally freeze 1 more. Picked spells go to the
-- inventory as spell cards (CreateItemActionEntity + GamePickUpInventoryItem), then
-- ew_adapter.force_update_inventory().
-- TODO(Phase 6): implement.
local M = {}
return M
