-- Initial wand-stat cards (GAME_DESIGN.md §6.3). Pure data; applied by card_registry.apply() (Phase 8).
-- A card makes a SMALL change to EVERY wand the player carries (user 2026-12-04; was: one wand of the player's choice).
-- stat keys -> AbilityComponent fields:
--   cast_delay  = gunaction_config.fire_rate_wait (frames)   recharge  = gun_config.reload_time (frames)
--   mana_max    = mana_max                               mana_charge = mana_charge_speed
--   capacity    = gun_config.deck_capacity               spells_per_cast = gun_config.actions_per_round
--   spread      = gunaction_config.spread_degrees        speed     = gunaction_config.speed_multiplier
--   shuffle     = gun_config.shuffle_deck_when_empty
-- op: add (default) | mul | set.  min/max clamp the result. Original names/text - not copied from ROUNDS.
return {
	-- common --------------------------------------------------------------------------------------------
	{ id = "NK_QUICK_HANDS",   rarity = "common", name = "Quick Hands",   text = "Cast delay -4 frames",
	  mods = { { stat = "cast_delay", value = -4, min = -10 } } },
	{ id = "NK_SWIFT_RECHARGE",rarity = "common", name = "Swift Recharge",text = "Recharge time -6 frames",
	  mods = { { stat = "recharge", value = -6, min = 0 } } },
	{ id = "NK_DEEP_POOL",     rarity = "common", name = "Deep Pool",     text = "Max mana +60",
	  mods = { { stat = "mana_max", value = 60 } } },
	{ id = "NK_FAST_FLOW",     rarity = "common", name = "Fast Flow",     text = "Mana recharge +25",
	  mods = { { stat = "mana_charge", value = 25 } } },
	{ id = "NK_STEADY_AIM",    rarity = "common", name = "Steady Aim",    text = "Spread -4 degrees",
	  mods = { { stat = "spread", value = -4, min = -30 } } },
	{ id = "NK_VELOCITY",      rarity = "common", name = "Velocity",      text = "Projectile speed x1.15",
	  mods = { { stat = "speed", op = "mul", value = 1.15, max = 3 } } },
	-- uncommon ------------------------------------------------------------------------------------------
	{ id = "NK_EXTRA_SLOT",    rarity = "uncommon", name = "Extra Slot",  text = "Capacity +1",
	  mods = { { stat = "capacity", value = 1, max = 26 } } },
	{ id = "NK_OVERCHARGE",    rarity = "uncommon", name = "Overcharge",  text = "Max mana +150, cast delay +3 frames",
	  mods = { { stat = "mana_max", value = 150 }, { stat = "cast_delay", value = 3 } } },
	{ id = "NK_HAIR_TRIGGER",  rarity = "uncommon", name = "Hair Trigger",text = "Cast delay -8 frames, spread +5 degrees",
	  mods = { { stat = "cast_delay", value = -8, min = -10 }, { stat = "spread", value = 5 } } },
	{ id = "NK_QUICKSILVER",   rarity = "uncommon", name = "Quicksilver", text = "Recharge -12 frames, max mana -30",
	  mods = { { stat = "recharge", value = -12, min = 0 }, { stat = "mana_max", value = -30, min = 30 } } },
	{ id = "NK_LEY_LINE",      rarity = "uncommon", name = "Ley Line",    text = "Mana recharge +60, max mana -40",
	  mods = { { stat = "mana_charge", value = 60 }, { stat = "mana_max", value = -40, min = 30 } } },
	-- rare ----------------------------------------------------------------------------------------------
	{ id = "NK_TWIN_CAST",     rarity = "rare", name = "Twin Cast",       text = "Spells/cast +1, cast delay +6, recharge +10",
	  mods = { { stat = "spells_per_cast", value = 1, max = 4 }, { stat = "cast_delay", value = 6 }, { stat = "recharge", value = 10 } } },
	{ id = "NK_ORDERLY",       rarity = "rare", name = "Orderly",         text = "No shuffle, capacity +1",
	  requires = { shuffle = true },
	  mods = { { stat = "shuffle", op = "set", value = false }, { stat = "capacity", value = 1, max = 26 } } },
	{ id = "NK_GRIMOIRE",      rarity = "rare", name = "Grimoire",        text = "Capacity +3, recharge +10 frames",
	  mods = { { stat = "capacity", value = 3, max = 26 }, { stat = "recharge", value = 10 } } },
	{ id = "NK_ARCANE_CORE",   rarity = "rare", name = "Arcane Core",     text = "Max mana +200, mana recharge +80",
	  mods = { { stat = "mana_max", value = 200 }, { stat = "mana_charge", value = 80 } } },
}
