-- Biome script of the empty arena world (nk_void): nothing ever spawns here.
-- The engine calls these by name for spawn markers in terrain and pixel scenes. Our arenas carry no markers; the
-- vanilla Holy Mountain pieces we load in the lobby do (shop, perks, heart, lamps...), but their colours are only
-- registered by the temple's own biome script - here they do nothing, which is exactly what the lobby wants.

function init(x, y, w, h) end
function spawn_small_enemies(x, y) end
function spawn_big_enemies(x, y) end
function spawn_items(x, y) end
function spawn_unique_enemy(x, y) end
function spawn_unique_enemy2(x, y) end
function spawn_unique_enemy3(x, y) end
function spawn_lamp(x, y) end
function spawn_lamp2(x, y) end
function spawn_lamp_long(x, y) end
function spawn_props(x, y) end
function spawn_props2(x, y) end
function spawn_props3(x, y) end
function spawn_potions(x, y) end
function spawn_wands(x, y) end
function spawn_candles(x, y) end
function spawn_ghostlamp(x, y) end
function spawn_vines(x, y) end
function spawn_shopitem(x, y) end
function spawn_specialshop(x, y) end
function spawn_treasure(x, y) end
function spawn_heart(x, y) end
function spawn_chest(x, y) end
function spawn_music_machine(x, y) end
function spawn_persistent_teleport(x, y) end
function spawn_apparition(x, y) end
function load_pixel_scene(x, y) end
function load_pixel_scene2(x, y) end
function load_pixel_scene3(x, y) end
function load_pixel_scene4(x, y) end
function load_structures(x, y) end
function load_large_structures(x, y) end

-- Markers inside the vanilla Holy Mountain pieces the lobby loads (perk altar, shop, heart, workshop...). The engine
-- calls some of them by name in whatever biome the piece lands in (logger.txt: "Couldn't find function:
-- spawn_all_perks"); in the waiting room they must do nothing.
function spawn_all_perks(x, y) end
function spawn_all_shopitems(x, y) end
function spawn_cheap_shopitem(x, y) end
function spawn_hp(x, y) end
function spawn_perk_reroll(x, y) end
function spawn_workshop(x, y) end
function spawn_workshop_extra(x, y) end
function spawn_motordoor(x, y) end
function spawn_pressureplate(x, y) end
function spawn_areachecks(x, y) end
function spawn_fish(x, y) end
function spawn_worm_deflector(x, y) end
function spawn_trigger_check_stats(x, y) end
function spawn_trigger_check_stats_reference(x, y) end
function spawn_rubble(x, y) end
function spawn_spell_visualizer(x, y) end
function spawn_altar_torch(x, y) end
function spawn_statue(x, y) end
function spawn_statues(x, y) end
-- 0.3.4: the rest of the temple pieces' markers (logger.txt: "Couldn't find function: spawn_portal" - the portal marker
-- in altar_top.png) plus every other name in the engine's own data/scripts/wang_scripts.csv, so no marker colour can
-- ever reach this biome unanswered.
function spawn_portal(x, y) end
function spawn_aabb(x, y) end
function spawn_areachecks_left(x, y) end
function spawn_control_workshop(x, y) end
function spawn_f_trigger(x, y) end
function spawn_music_trigger(x, y) end
function spawn_vines_b(x, y) end
function spawn_collapse(x, y) end
function spawn_end_portal(x, y) end
function spawn_moon(x, y) end
function spawn_orb(x, y) end
function spawn_perk(x, y) end
function spawn_potion_altar(x, y) end
function spawn_wand_trap(x, y) end
function spawn_wand_trap_electricity(x, y) end
function spawn_wand_trap_electricity_source(x, y) end
function spawn_wand_trap_ignite(x, y) end
