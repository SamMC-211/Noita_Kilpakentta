-- Wand-stat card registry (GAME_DESIGN.md §6.3). Loads cards/card_defs.lua; other mods may append cards later.
-- apply(card, wand_entity): edit the wand's AbilityComponent per card.mods (see card_defs.lua for stat->field
-- mapping; use ComponentObjectGetValue2/SetValue2 for gun_config / gunaction_config), then
-- ew_adapter.force_update_inventory() so other peers see the new stats.
-- Offers: rarity weights from settings.card_rarity_weights, no duplicates in a hand, respect card.requires.
-- TODO(Phase 8): implement.
local M = {}
return M
