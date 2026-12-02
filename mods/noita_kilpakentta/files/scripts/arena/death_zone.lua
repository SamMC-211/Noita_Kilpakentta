-- Out-of-bounds + sudden-death zone (GAME_DESIGN.md §7.3). Backstop for anything that escapes the walls, and the
-- anti-stalling rule: after fight_time_limit the safe rectangle shrinks to the arena centre over
-- sudden_death_close_time seconds. Damage outside grows with distance (EntityInflictDamage on the LOCAL player).
-- Draw the zone edge with GUI/particles so players can see it.
-- TODO(Phase 2): implement.
local M = {}
return M
