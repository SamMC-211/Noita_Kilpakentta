-- Death interception (GAME_DESIGN.md §7.4). Never let the real player entity die (that triggers Game Over):
-- DamageModelComponent.wait_for_kill_flag_on_death = true + LuaComponent damage hooks; a fatal hit -> eliminated
-- -> spectator until the next fight. Under EW PvP mode, local_health already keeps the player alive and calls
-- pvp.move_next_hm(true), which ew_adapter.take_over_ew_pvp() redirects here.
-- TODO(Phase 1): implement (spike S5 decides which path is used).
local M = {}
return M
