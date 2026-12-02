# Noita gameplay systems & Lua/ECS modding APIs for a ROUNDS-style PvP arena mode

_Provenance and conventions:_
- _Function signatures and component fields come from the game's own docs in the local install: `tools_modding/lua_api_documentation.txt` ("Current modding API version: 12") and `component_documentation.txt`, both dated Oct 2025._
- _Vanilla `data/` scripts and entity files come from the GitHub mirror **oshinop/noita-data** (latest commit "ver.36894688", 2026-07-01)._
- _I spot-checked the mirror with read-only `grep` against the uncompressed local `data/data.wak`, and distinctive strings matched (e.g. the `perk_pickup(..., no_perk_entity_)` signature and `ConfigGun_Init`). The mirror's `perk_list.lua` also contains many commented-out cut perks, which the data.wak contains too._
- _PvP patterns come from two mods:_
  - _the locally installed **Entangled Worlds** (`mods/quant.ew`);_
  - _**EvaisaDev/noita-arena** (main branch, last pushed 2026-10-07). The GitHub repo description reads "Noita PvP arena mod using my Noita Online framework"._
- _HP convention: internal `1.0` = **25 displayed HP**; the player default `hp="4"` = 100 HP. Timers run at 60 frames per second._
- _Code blocks under "Inferences" are my own untested sketches built from the cited APIs._

---

## 1. Player entity: how to get it, its main components, and tunable stats

### Takeaway
The local player is the entity tagged `player_unit` (`EntityGetWithTag("player_unit")[1]`). Its stats live in ordinary components:
- **DamageModelComponent:** HP, damage multipliers, kill behaviour.
- **CharacterDataComponent:** flight energy, velocity.
- **CharacterPlatformingComponent:** run/jump/fly speeds.
- **PlatformShooterPlayerComponent:** camera and aim.
- **Also present:** ControlsComponent, Inventory2Component, WalletComponent, KickComponent and GameStatsComponent.

All of them are read and written with `ComponentGetValue2/SetValue2`; sub-objects such as `damage_multipliers`, `gun_config` and `gunaction_config` use `ComponentObjectGetValue2/SetValue2`. Two player defaults matter a lot for PvP balance: **explosion damage multiplier 0.35** and **critical_damage_resistance 1** (crits do not multiply against the player).

### Cited Findings
- **Entity lookup and component access** — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt):
  - Lookup: `EntityGetWithTag( tag:string ) -> {entity_id:int}`, `IsPlayer( entity_id:int ) -> bool`, `EntityGetFirstComponent( entity_id, component_type_name, tag="" )`, `EntityGetFirstComponentIncludingDisabled(...)`.
  - Read/write: `ComponentGetValue2( component_id, field_name ) -> multiple_types|nil`, `ComponentSetValue2( component_id, field_name, value_or_values )` ("up to 20x faster than the old ComponentSetValue functions"), `ComponentObjectGetValue2/ComponentObjectSetValue2( component_id, object_name, field_name, ... )`.
  - Creation: `EntityAddComponent2( entity_id, component_type_name, {field=value} )`, which also accepts `_tags` (comma-separated string) and `_enabled` (bool).
- **`OnPlayerSpawned( player_entity )`** "runs when player entity has been created" — [example/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/init.lua). Official mods guard one-time player edits with `if GlobalsGetValue(key) == "yes" then return end; GlobalsSetValue(key, "yes")` because the callback also runs when a save is continued — [nightmare/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/nightmare/init.lua), [daily_practice/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/daily_practice/init.lua).
- **`data/entities/player.xml`** — [mirror player.xml](https://github.com/oshinop/noita-data/blob/main/entities/player.xml):
  - Tags: `tags="mortal,human,hittable,peasant,prey,player_unit,teleportable"`.
  - Base: `<Base file="data/entities/player_base.xml" include_children="1"/>`.
  - Child entities: `inventory_quick` (holds `starting_wand_rng.xml`, `starting_bomb_wand_rng.xml`, `potion_starting.xml`) and `inventory_full`.
- **`player_base.xml` defaults** — [mirror player_base.xml](https://github.com/oshinop/noita-data/blob/main/entities/player_base.xml):
  - **DamageModelComponent:** `hp="4"`, `invincibility_frames="60"`, `falling_damages="0"`, `air_in_lungs="7"`, `air_in_lungs_max="7"`, `fire_probability_of_ignition="1"`, `critical_damage_resistance="1"`, `physics_objects_damage="0"`, `ragdoll_filenames_file="data/ragdolls/player/filenames.txt"`, `blood_spray_material="blood"`, and `<damage_multipliers explosion="0.35" holy="1.5">`. `materials_that_damage` covers acid, lava, poison, radioactive gas, cursed liquid and others.
  - **CharacterDataComponent:** `platforming_type="2"`, `fly_time_max="3.0"`, `fly_recharge_spd="0.4"`, `fly_recharge_spd_ground="6"`, `flying_needs_recharge="1"`, `flying_in_air_wait_frames="38"`, and collision AABB x −2..2, y −4.5..2.1.
  - **CharacterPlatformingComponent:**
    - Running: `run_velocity="154"`, `velocity_min_x="-57"`, `velocity_max_x="57"`, `velocity_min_y="-200"`, `velocity_max_y="350"`, `accel_x="0.15"`.
    - Jumping: `jump_velocity_y="-95"`, `jump_velocity_x="56"`.
    - Flying: `fly_velocity_x="52"`, `fly_speed_max_up="95"`, `fly_speed_max_down="85"`, `fly_speed_mult="20"`.
    - Gravity: `pixel_gravity="350"`.
  - **PlatformShooterPlayerComponent:** `center_camera_on_this_entity="1"`, `move_camera_with_aim="1"`, `camera_max_distance_from_character="50"`, `aiming_reticle_distance_from_character="60"`.
  - **Other components:**
    - ControlsComponent: `enabled="1"`.
    - Inventory2Component: `quick_inventory_slots="10"`, `full_inventory_slots_x="16"`, `full_inventory_slots_y="1"`.
    - ItemPickUpperComponent: `drop_items_on_death="0"`.
    - GameStatsComponent: `is_player="1"`.
    - GenomeDataComponent: `herd_id="player"`.
    - HitboxComponent: x −3..3, y −12..4, plus a disabled "crouched" hitbox.
    - Present with defaults: InventoryGuiComponent, WalletComponent, KickComponent, IngestionComponent, StatusEffectDataComponent, LightComponent (radius 350).
    - LuaComponents: `amulet.lua`, `player_biome_check.lua` (every 80 frames), `orb_map_init.lua`.
- **DamageModelComponent field docs** — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt):
  - HP: `hp` (double) "hit points at the moment"; `max_hp`; `max_hp_cap` "<= 0 means no limits. Used by perks such as GLASS_CANNON".
  - Damage handling: `invincibility_frames` "if positive, doesn't take damage"; `critical_damage_resistance` "0.0 = all critical damage multiplier is applied. 1.0 = no critical damage multiplier is applied"; `minimum_knockback_force`; `damage_multipliers` (ConfigDamagesByType).
  - Environment: `falling_damages`, `air_needed`, `materials_damage`, `physics_objects_damage`.
  - Death and UI: `wait_for_kill_flag_on_death`, `kill_now`, `drop_items_on_death`, `ui_report_damage`, `create_ragdoll`.
  - Internal state: `mFireFramesLeft`, `mFireProbability`, `mLastDamageFrame`, `mHpBeforeLastDamage`.
- **`damage_multipliers` keys** used by the official Nightmare mod via `ComponentObjectGetValue( dm, "damage_multipliers", "<type>" )`: melee, projectile, explosion, electricity, fire, drill, slice, ice, healing, physics_hit, radioactive, poison — [nightmare/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/nightmare/init.lua). The player base also sets `holy` — [mirror player_base.xml](https://github.com/oshinop/noita-data/blob/main/entities/player_base.xml).
- **The 25× HP scale** is visible in several places:
  - Daily Practice computes `hp = hp / 25` before setting `hp`/`max_hp` — [daily_practice/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/daily_practice/init.lua).
  - GLASS_CANNON sets `max_hp = 50 / 25` — [mirror perk_list.lua](https://github.com/oshinop/noita-data/blob/main/scripts/perks/perk_list.lua).
  - KickComponent `kick_damage` is documented as "( 1.f / 25.f )" — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt).
- **Movement and control component docs** — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt):
  - **CharacterDataComponent:** `mFlyingTimeLeft` ("This used to be a private variable. It was changed to fix the save/load infinite flying bug"), `fly_time_max` (LensValue), `mVelocity` (vec2), `is_on_ground`, `gravity`, `flying_needs_recharge`.
  - **CharacterPlatformingComponent:** LensValue fields `velocity_min_x/max_x/min_y/max_y`, `run_velocity`, `fly_velocity_x`, `fly_speed_max_up/down`, plus plain `jump_velocity_x/y`, `accel_x`, `pixel_gravity`.
  - **ControlsComponent:** `enabled`; button states `mButtonDownFire`, `mButtonDownFire2`, `mButtonDownAction`, `mButtonDownThrow`, `mButtonDownInteract`, `mButtonDownLeft/Right/Up/Down`, `mButtonDownJump`, `mButtonDownRun`, `mButtonDownFly`, `mButtonDownDig`, `mButtonDownKick`, `mButtonDownEat`, `mButtonDownInventory`, `mButtonDownLeftClick`/`mButtonDownRightClick` ("Ignores gamepad"); aim/cursor `mAimingVector`, `mAimingVectorNormalized`, `mMousePosition`, `mGamePadCursorInWorld`; and `input_latency_frames` ("Used by some game effects. Max 31.").
  - **Inventory2Component:** `mActiveItem` comes with the warning "Don't attempt to directly change the value of this field via lua code".
  - **Others:** WalletComponent `money` (int64); GameStatsComponent `extra_death_msg`, `dont_do_logplayerkill`; PlayerStatsComponent `lives`, `max_hp`, `speed`.
- **LensValue fields can be written directly** with ComponentSetValue2: `ComponentSetValue2(platforming_comp, "run_velocity", 0)` and `ComponentSetValue2(platforming_comp, "jump_velocity_y", 0)` — [quant.ew/files/core/player_fns.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/core/player_fns.lua).
- **Wallet and HP editing in an official mod:** `edit_component( player_entity, "WalletComponent", function(comp,vars) vars.money = gold end)`, plus a loop over `EntityGetComponent(player, "DamageModelComponent")` setting `hp`/`max_hp` — [daily_practice/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/daily_practice/init.lua).

### Inferences
- **Player stat helpers** (untested sketch):
```lua
local function get_player() local p = EntityGetWithTag("player_unit"); return p and p[1] end
local function set_hp(p, hp_disp, max_disp)
  local dm = EntityGetFirstComponentIncludingDisabled(p, "DamageModelComponent")
  ComponentSetValue2(dm, "max_hp", max_disp / 25); ComponentSetValue2(dm, "hp", hp_disp / 25)
end
local function pvp_normalize(p)
  local dm = EntityGetFirstComponentIncludingDisabled(p, "DamageModelComponent")
  ComponentObjectSetValue2(dm, "damage_multipliers", "explosion", 1.0) -- vanilla player: 0.35
  ComponentSetValue2(dm, "critical_damage_resistance", 0)              -- vanilla player: 1 (crits ignored)
  ComponentSetValue2(dm, "materials_damage", true)
end
local function scale_speed(p, k)
  local cp = EntityGetFirstComponentIncludingDisabled(p, "CharacterPlatformingComponent")
  ComponentSetValue2(cp, "run_velocity", 154 * k)
  ComponentSetValue2(cp, "velocity_max_x", 57 * k); ComponentSetValue2(cp, "velocity_min_x", -57 * k)
end
local function set_flight(p, seconds)
  local cd = EntityGetFirstComponentIncludingDisabled(p, "CharacterDataComponent")
  ComponentSetValue2(cd, "fly_time_max", seconds); ComponentSetValue2(cd, "mFlyingTimeLeft", seconds)
end
```
- **`invincibility_frames` is a countdown.** The player starts with 60, yet it clearly takes damage later. Writing it, as Arena does around Saving Grace/Respawn (section 2), is therefore a cheap way to grant brief invulnerability, e.g. for a block window.
- **Crit cards do nothing against vanilla players** until `critical_damage_resistance` is lowered. Explosive cards deal about one third of their damage until the `explosion` multiplier is raised.

### Gaps
- Neither the local docs nor the wiki expand ConfigDamagesByType; the key list above is assembled from mod and data usage.
- What PlayerStatsComponent `lives`/`speed` actually do at runtime was not established.

---

## 2. Death handling for PvP without the Game Over screen; resetting players at round start

### Takeaway
Both existing PvP mods set **`DamageModelComponent.wait_for_kill_flag_on_death = true`**, so the player entity is not killed at 0 HP, and then handle "death" themselves:
- **Entangled Worlds** polls `hp <= 0` every frame and restores HP.
- **Noita Arena** uses a LuaComponent (`script_damage_about_to_be_received` and `script_damage_received`): it reacts to `is_fatal`, re-implements Saving Grace/Respawn, sets a run flag, and later finishes the entity off with `kill_now` after saving player data.

Real Game Over happens when the player entity is allowed to die and/or `GameTriggerGameOver()` is called. To reset for a round:
1. Teleport with `EntityApplyTransform`.
2. Set hp to max_hp.
3. Kill timed GameEffect children.
4. Remove stain/ingestion statuses and zero the fire timers.
5. Kill `projectile`-tagged entities.
6. Grant a few seconds of `PROTECTION_ALL`.

### Cited Findings
- **Kill-flag fields:** `wait_for_kill_flag_on_death` "if 1, we wont kill the entity along with kill fx and ragdoll until 'kill' is 1"; `kill_now` "if 1, we wont kill the entity ... until 'kill_now' is 1" — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt).
- **LuaComponent damage/death callbacks** — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt):
  - `script_damage_received` → `damage_received( damage, message, entity_thats_responsible, is_fatal, projectile_thats_responsible )`.
  - `script_damage_about_to_be_received` → `damage_about_to_be_received( damage, x, y, entity_thats_responsible, critical_hit_chance ) -> new_damage, new_critical_hit_chance`.
  - `script_death` → `death( damage_type_bit_field, damage_message, entity_thats_responsible, drop_items )`.
- **Entangled Worlds' handling** — [local_health.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/local_health/local_health.lua):
  - **On local spawn:** it sets `wait_for_kill_flag_on_death=true` and adds a LuaComponent with `script_damage_received`.
  - **Every frame:** if not polymorphed and `hp_new <= 0`, it restores `final_hp = math.max(3*max_hp/20, math.min(2/5, max_hp))` and calls its own `player_died()`.
  - **To really end the run** (`do_game_over`):
    1. Set `wait_for_kill_flag_on_death=false`, `ui_report_damage=false` and `hp=2^-38`.
    2. Call `EntityInflictDamage(player, 1000000, "DAMAGE_CURSE", message, "NONE", 0, 0, GameGetWorldStateEntity())`.
    3. Call `GameTriggerGameOver()`.
- **EW's immortal script for remote player proxies:** `damage_about_to_be_received` returns `2^-38` for positive damage unless `GetDamageDetails().damage_types` is 1, 524288 or 8192 — [immortal.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/local_health/immortal.lua).
- **Arena's player base** sets `wait_for_kill_flag_on_death="1"` on its DamageModelComponent — [Arena files/entities/player_base.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/entities/player_base.xml).
- **Arena `kill_check.lua`** — [kill_check.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/misc/kill_check.lua):
  - In `damage_about_to_be_received`:
    - Team friendly-fire filter: `return 0, 0` if the attacker is on the same team.
    - Out-of-zone handling: sets `invincibility_frames` to 0.
    - Special handling for the swapper projectile.
    - A per-hit **damage cap**: `max_hp * tonumber(GlobalsGetValue("damage_cap","0.25"))` for all damage not caused by the world-state entity.
  - In `damage_received` with `is_fatal`:
    - **Saving Grace emulation:** `if math.floor(hp*25) > 1 then hp = damage + 0.04`, plus `PROTECTION_ALL` for 60 frames.
    - **Respawn emulation:** a `RESPAWN_COUNT` global, `hp = damage + 4`, `PROTECTION_ALL` for 30 frames.
    - Otherwise: `GameAddFlagRun("player_died")` and `GlobalsSetValue("killer", EntityGetName(entity_thats_responsible))`.
  - An "Immortal" run flag path refunds damage instead.
- **Arena's KillCheck flow** for a dead local player — [gameplay.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/gameplay.lua):
  1. `hp=0.04`.
  2. SavePlayerData.
  3. `hp=-5`.
  4. `kill_now=true`.
  5. `GameAddFlagRun("player_unloaded")`.
  6. Spectate with `GameSetCameraFree(true)`.
- **Arena's client-proxy script** returns `0, 0` from `damage_about_to_be_received` unless `GetDamageDetails().description` is `"damage_fake"` or `"kill_client"` — [immortal_client.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/misc/immortal_client.lua).
- **`GetDamageDetails()` is undocumented.** It appears neither in the local API doc nor on the wiki Lua API page — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt), [wiki Modding: Lua API](https://noita.wiki.gg/wiki/Modding:_Lua_API). Inside damage callbacks it returns a table with at least `description`, `damage_types` (bitflag), `ragdoll_fx`, `knockback_force`, `blood_multiplier`, `impulse{1,2}`, `world_pos{1,2}` and `projectile_thats_responsible` — [kill_check.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/misc/kill_check.lua).
- **Relevant API calls and hooks:**
  - `GameTriggerGameOver()` and `EntityInflictDamage( entity, amount, damage_type, description, ragdoll_fx, impulse_x, impulse_y, entity_who_is_responsible=0, world_pos_x, world_pos_y, knockback_force=0 )` — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt).
  - EW defines `function OnPlayerDied(player_entity)` in init.lua — [quant.ew/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua).
  - The wiki documents both the `OnPlayerSpawned` and `OnPlayerDied` hooks — [wiki Modding: Lua API](https://noita.wiki.gg/wiki/Modding:_Lua_API).
- **Teleport functions:** `EntitySetTransform( entity_id, x, y=0, rotation=0, scale_x=1, scale_y=1 )` and `EntityApplyTransform(...)`, which "Sets the transform and tries to immediately refresh components that calculate values based on an entity's transform" — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt).
  - Arena's `player_helper.Move` uses `EntityApplyTransform(player, x, y)` — [Arena helpers/player.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/helpers/player.lua).
  - EW's `tp()` — [pvp.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua):
    1. Sets `PlatformShooterPlayerComponent.mDesiredCameraPos`.
    2. Calls `EntitySetTransform`.
    3. Four frames later, sets the transform again and `CharacterDataComponent.mVelocity = (0, -40)`.
- **EW's protection after teleports** — [pvp.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua), [safe_effect.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/safe_effect.xml), [tp.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/tp.xml):
  - `LoadGameEffectEntityTo(player, ".../safe_effect.xml")`, which is `<GameEffectComponent effect="PROTECTION_ALL" frames="300" disable_movement="0">` under an `InheritTransformComponent`.
  - Anti-stuck steps: a `UNSTABLE_TELEPORTATION` effect (frames 30, probability 1, radius 1..256) and `LoadPixelScene("mods/quant.ew/files/system/pvp/tp.png", "", x-6, y-6, "", true, true)` to carve space around the player.
- **EW's status cleanup (`remove_stuff`)** — [local_health.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/local_health/local_health.lua):
  - **Kills** child entities, except those tagged `perk_entity`, whose GameEffectComponent `frames ~= -1` and `< 60*60*60`, whose LifetimeComponent lifetime is `< 60*60*60`, or that are tagged `projectile`.
  - **Clears statuses:** for every `status_effects` entry (from `data/scripts/status_effects/status_list.lua`) it calls `EntityRemoveStainStatusEffect(ent, id)` and `EntityRemoveIngestionStatusEffect(ent, id)`.
  - **Resets fire and air:** `mFireProbability=0`, `mFireFramesLeft=0`, `air_in_lungs=air_in_lungs_max`.
  - **Disables homing** near a reviving player via `EntityGetInRadiusWithTag(x, y, 512, "player_projectile")`.
- **More cleanup APIs:** `EntityRemoveIngestionStatusEffect( entity, status_type_id )`, `EntityRemoveStainStatusEffect( entity, status_type_id, status_cooldown=0 )`, `RemoveMaterialInventoryMaterial( entity_id, material_name="" )`, `GameDestroyInventoryItems( entity_id )`, `LoadRagdoll( filename, pos_x, pos_y, material="meat", scale_x=1, impulse_x=0, impulse_y=0 )` — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt). Arena's reset helper calls `GameDestroyInventoryItems(player)` and then clears game effects — [Arena helpers/player.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/helpers/player.lua).

### Inferences
- **`damage_received` probably runs before HP is subtracted.** Both mods write `hp = damage + 0.04` inside it on a fatal hit, which only leaves 1 displayed HP if the subtraction comes afterwards. Verify in-game before relying on it.
- **Never let the real player entity die in a ROUNDS mode.** Keep `wait_for_kill_flag_on_death=true`, treat `is_fatal` or `hp<=0` as "eliminated this round", and turn the player into a spectator: disable controls, hide or move it, make it invulnerable. Then revive at round start. EW's explicit Game Over sequence shows that letting the entity die is what leads into the vanilla Game Over flow.
- **Death/reset handling** (untested sketch):
```lua
-- init.lua: OnPlayerSpawned
local dm = EntityGetFirstComponentIncludingDisabled(p, "DamageModelComponent")
ComponentSetValue2(dm, "wait_for_kill_flag_on_death", true)
EntityAddComponent2(p, "LuaComponent", { _tags="rounds",
  script_damage_about_to_be_received="mods/rounds/files/dmg.lua",
  script_damage_received="mods/rounds/files/dmg.lua", execute_every_n_frame=-1 })

-- mods/rounds/files/dmg.lua
function damage_about_to_be_received(dmg, x, y, who, crit)
  if GameHasFlagRun("rounds_block_active") or not GameHasFlagRun("rounds_live") then return 0, 0 end
  return dmg, crit
end
function damage_received(dmg, msg, who, is_fatal, proj)
  if is_fatal then GameAddFlagRun("rounds_local_dead"); GlobalsSetValue("rounds_killer", tostring(who or 0)) end
end

-- round reset
local function reset_player(p, x, y)
  EntityApplyTransform(p, x, y)
  local dm = EntityGetFirstComponentIncludingDisabled(p, "DamageModelComponent")
  ComponentSetValue2(dm, "hp", ComponentGetValue2(dm, "max_hp"))
  ComponentSetValue2(dm, "mFireFramesLeft", 0); ComponentSetValue2(dm, "mFireProbability", 0)
  for _, c in ipairs(EntityGetAllChildren(p) or {}) do
    local ge = EntityGetFirstComponentIncludingDisabled(c, "GameEffectComponent")
    if ge and ComponentGetValue2(ge, "frames") ~= -1 and not EntityHasTag(c, "perk_entity") then EntityKill(c) end
  end
  dofile_once("data/scripts/status_effects/status_list.lua")
  for _, e in ipairs(status_effects) do EntityRemoveStainStatusEffect(p, e.id); EntityRemoveIngestionStatusEffect(p, e.id) end
  for _, e in ipairs(EntityGetWithTag("projectile") or {}) do EntityKill(e) end
  local cd = EntityGetFirstComponentIncludingDisabled(p, "CharacterDataComponent")
  ComponentSetValue2(cd, "mVelocity", 0, 0)
  local eff = GetGameEffectLoadTo(p, "PROTECTION_ALL", true); ComponentSetValue2(eff, "frames", 120)
end
```
- **Death visuals:** `LoadRagdoll` can show a fake ragdoll while the real entity stays alive (EW does this for peers).

### Gaps
- It is not verified whether setting `kill_now` on the player triggers the vanilla Game Over screen in a plain (non-Noita-Online) mod. Arena does this inside its own networking framework.
- The names of the damage-type bit values (1, 8192, 524288) were not found in any source.

---

## 3. Perk system internals: perk_list, perk.lua helpers, appending perks, granting perks without a pickup

### Takeaway
`perk_list` is a global array in `data/scripts/perks/perk_list.lua`. The current data has **106 active entries**; many cut perks such as BERSERK, MULTIPLY_HP and CRITS_2X_DAMAGE sit inside `--[[ ]]--` blocks and are inactive.

`perk.lua` defines `perk_pickup(entity_item, entity_who_picked, item_name, do_cosmetic_fx, kill_other_perks, no_perk_entity_)`. Calling it with `no_perk_entity_=true` and `item_name=<PERK_ID>` grants a perk without a pickup entity.

Perk state is **global per game** (run flags `PERK_PICKED_<ID>` and Globals `<flag>_PICKUP_COUNT`). Mods add, remove or rewrite perks by appending a Lua file to perk_list.lua with `ModLuaFileAppend`.

### Cited Findings
- **Fields used by perk entries:**
  - Display: `id`, `ui_name`, `ui_description`, `ui_icon`, `perk_icon`.
  - Stacking and pool: `stackable` (STACKABLE_YES/STACKABLE_NO), `stackable_is_rare`, `stackable_maximum`, `stackable_how_often_reappears`, `max_in_perk_pool`, `usable_by_enemies`, `not_in_default_perk_pool`.
  - Behaviour flags: `one_off_effect`, `do_not_remove`.
  - Effects: `game_effect`, `game_effect2`, `particle_effect`, `remove_other_perks`.
  - Callbacks: `func(entity_perk_item, entity_who_picked, item_name, pickup_count)`, `func_remove(entity_who_picked)`, `func_enemy(entity_perk_item, entity_who_picked)`.
  - Helpers defined after the table: `get_perk_with_id( perk_list, perk_id )` and `get_perk_picked_flag_name( perk_id )`, which returns `"PERK_PICKED_" .. perk_id`.
  — [mirror perk_list.lua](https://github.com/oshinop/noita-data/blob/main/scripts/perks/perk_list.lua)
- **The 106 active perk IDs** (after stripping block comments):
  - **Economy and movement:** CRITICAL_HIT, BREATH_UNDERWATER, EXTRA_MONEY, EXTRA_MONEY_TRICK_KILL, GOLD_IS_FOREVER, TRICK_BLOOD_MONEY, EXPLODING_GOLD, HOVER_BOOST, FASTER_LEVITATION, MOVEMENT_FASTER, STRONG_KICK, TELEKINESIS, REPELLING_CAPE, EXPLODING_CORPSES.
  - **Survival and visibility:** SAVING_GRACE, INVISIBILITY, GLOBAL_GORE, REMOVE_FOG_OF_WAR, LEVITATION_TRAIL, VAMPIRISM, EXTRA_HP, HEARTS_MORE_EXTRA_HP, GLASS_CANNON, LOW_HP_DAMAGE_BOOST, RESPAWN, WORM_ATTRACTOR.
  - **Radars and food:** RADAR_ENEMY, FOOD_CLOCK, IRON_STOMACH, WAND_RADAR, ITEM_RADAR, MOON_RADAR, MAP.
  - **Protections and teleport:** PROTECTION_FIRE, PROTECTION_RADIOACTIVITY, PROTECTION_EXPLOSION, PROTECTION_MELEE, PROTECTION_ELECTRICITY, TELEPORTITIS, TELEPORTITIS_DODGE, STAINLESS_ARMOUR.
  - **Wand editing and projectiles:** EDIT_WANDS_EVERYWHERE, NO_WAND_EDITING, WAND_EXPERIMENTER, ADVENTURER, ABILITY_ACTIONS_MATERIALIZED, PROJECTILE_HOMING, PROJECTILE_HOMING_SHOOTER, UNLIMITED_SPELLS.
  - **Fields, bleeds and shields:** FREEZE_FIELD, FIRE_GAS, DISSOLVE_POWDERS, BLEED_SLIME, BLEED_OIL, BLEED_GAS, SHIELD.
  - **Revenge and body:** REVENGE_EXPLOSION, REVENGE_TENTACLE, REVENGE_RATS, REVENGE_BULLET, ATTACK_FOOT, LEGGY_FEET.
  - **Rats, fungi and worms:** PLAGUE_RATS, VOMIT_RATS, CORDYCEPS, MOLD, WORM_SMALLER_HOLES.
  - **Projectile defence and criticals:** PROJECTILE_REPULSION, RISKY_CRITICAL, FUNGAL_DISEASE, PROJECTILE_SLOW_FIELD, PROJECTILE_REPULSION_SECTOR, PROJECTILE_EATER_SECTOR.
  - **Companions:** ORBIT, ANGRY_GHOST, HUNGRY_GHOST, DEATH_GHOST, HOMUNCULUS, LUKKI_MINION.
  - **Shooting modifiers:** ELECTRICITY, ATTRACT_ITEMS, EXTRA_KNOCKBACK, LOWER_SPREAD, LOW_RECOIL, BOUNCE, FAST_PROJECTILES, ALWAYS_CAST, EXTRA_MANA, NO_MORE_SHUFFLE, NO_MORE_KNOCKBACK, DUPLICATE_PROJECTILE, FASTER_WANDS, EXTRA_SLOTS, CONTACT_DAMAGE.
  - **Perk and shop meta:** EXTRA_PERK, PERKS_LOTTERY, GAMBLE, EXTRA_SHOP_ITEM.
  - **Genome and gods:** GENOME_MORE_HATRED, GENOME_MORE_LOVE, PEACE_WITH_GODS.
  - **Mana and lasers:** MANA_FROM_KILLS, ANGRY_LEVITATION, LASER_AIM, PERSONAL_LASER, MEGA_BEAM_STONE.

  Commented-out (inactive) entries include BERSERK, MULTIPLY_HP, CRITS_2X_DAMAGE, DOUBLE_CAST, PERMANENT_FLYING, JUGGERNAUT, HEAVY_AMMO, POISON_BURN, LOW_GRAVITY, HIGH_GRAVITY, SPEED_DIVER and THUNDER_KICK — [mirror perk_list.lua](https://github.com/oshinop/noita-data/blob/main/scripts/perks/perk_list.lua).
- **Functions in `perk.lua`:**
  - `perk_is_stackable(perk_data)`, `perk_get_spawn_order(ignore_these_)`, `perk_pickup(...)`.
  - `perk_spawn( x, y, perk_id, dont_remove_other_perks_ )`, which does `EntityLoad("data/entities/items/pickup/perk.xml", x, y)`.
  - `perk_spawn_random( x, y, dont_remove_others_ )`, `perk_spawn_with_name( x, y, id, dont_remove_others_ )`, `perk_spawn_many( x, y, dont_remove_others_, ignore_these_ )`.
  - `perk_reroll_perks( entity_item )`, `get_perk_stackable_status( perk_id )`.
  - `IMPL_remove_all_perks( player_id )`, `remove_all_perks()`, `create_all_player_perks( x, y )`.
  — [mirror perk.lua](https://github.com/oshinop/noita-data/blob/main/scripts/perks/perk.lua)
- **What `perk_pickup` does**, in order:
  1. Bumps `GlobalsSetValue(flag_name.."_PICKUP_COUNT")`.
  2. Adds persistent progress flags unless `GameHasFlagRun("no_progress_flags_perk")`.
  3. Calls `GameAddFlagRun(flag_name)`.
  4. Applies `game_effect`/`game_effect2` via `GetGameEffectLoadTo(entity_who_picked, effect, true)` with `frames="-1"` and tags `perk_component`/`perk_entity`.
  5. Spawns `particle_effect` and handles `remove_other_perks`.
  6. Calls `perk_data.func( entity_item, entity_who_picked, item_name, pickup_count )`.
  7. Adds a child entity with a `UIIconComponent` (name, description, icon_sprite_file) for the HUD icon.
  8. Optionally shows FX and `GamePrintImportant`.
  9. With `kill_other_perks`, kills the other `perk`-tagged entities (subject to `TEMPLE_PERK_DESTROY_CHANCE`).
  10. Kills `entity_item` unless `no_perk_entity`; in no-entity mode it reads the perk id from `item_name`.
  — [mirror perk.lua](https://github.com/oshinop/noita-data/blob/main/scripts/perks/perk.lua). The same signature string exists in the local data.wak — [data.wak (read-only grep)](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak).
- **What `IMPL_remove_all_perks(player_id)` does** for each picked perk that is not `do_not_remove`:
  - Clears the flag and the count, and sets the game_effect `frames` to 1.
  - Calls `func_remove`.
  - Kills children tagged `perk_entity` and removes components tagged `perk_component`.
  - Resets the halo, rattiness, fungal, ghostness and lukkiness globals.
  — [mirror perk.lua](https://github.com/oshinop/noita-data/blob/main/scripts/perks/perk.lua)
- **Daily Practice's pre-2024 approach** (`give_perk_to_player`) re-implements the grant by hand: `GetGameEffectLoadTo(..., true)` with frames `-1`, then `perk_data.func(0, entity_who_picked, item_name)`, then a UIIconComponent child — [daily_practice/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/daily_practice/init.lua).
- **Nightmare modifies the list** with `ModLuaFileAppend("data/scripts/perks/perk_list.lua", "mods/nightmare/files/perk_list_appends.lua")`; the appended file removes INVISIBILITY via `table.remove(perk_list, key)` — [nightmare/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/nightmare/init.lua), [perk_list_appends.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/nightmare/files/perk_list_appends.lua). `ModLuaFileAppend` "Basically calls dofile(from_filename) at the end of 'to_filename'. Available only in init.lua" — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt).
- **Vanilla definitions relevant to PvP cards** — [mirror perk_list.lua](https://github.com/oshinop/noita-data/blob/main/scripts/perks/perk_list.lua):
  - **GLASS_CANNON:** `game_effect="DAMAGE_MULTIPLIER"`. `func` sets `max_hp = 50/25` (= 50 HP), sets `max_hp_cap` to the same value and fills hp. Stackable to 2.
  - **EXTRA_HP:** `one_off_effect`. Multiplies `max_hp` by 1.5 (respecting `max_hp_cap`) and heals by the difference. `max_in_perk_pool = 3`.
  - **VAMPIRISM:** `HEALING_BLOOD` plus `PROTECTION_FOOD_POISONING`; multiplies `max_hp` by 0.75.
  - **SAVING_GRACE:** `game_effect="SAVING_GRACE"`. RESPAWN: `game_effect="RESPAWN"`, `one_off_effect`, `do_not_remove`.
  - **Single-effect perks:** PROJECTILE_HOMING → `game_effect="PROJECTILE_HOMING"`; CRITICAL_HIT → `CRITICAL_HIT_BOOST`; MOVEMENT_FASTER → `MOVEMENT_FASTER` (max 2 in pool); PROTECTION_EXPLOSION → `PROTECTION_EXPLOSION`; LOW_HP_DAMAGE_BOOST → `LOW_HP_DAMAGE_BOOST`.
  - **SHIELD:** loads `data/entities/misc/perks/shield.xml` as a child with an EnergyShieldComponent of `radius = 10 + n*2.5` and `recharge_speed = max(0.22 - n*0.05, 0.02)`, where `n = GlobalsGetValue("PERK_SHIELD_COUNT")`. Stackable to 5.
  - **PROJECTILE_REPULSION:** loads `projectile_repulsion_field.xml` and multiplies `damage_multipliers.projectile` by 1.26, so the player takes more projectile damage.
  - **PROJECTILE_EATER_SECTOR:** loads `projectile_eater_sector.xml`.
  - **ELECTRICITY:** `PROTECTION_ELECTRICITY` plus an `electricity.xml` child.
  - **BOUNCE, LOWER_SPREAD, EXTRA_KNOCKBACK, FAST_PROJECTILES, DUPLICATE_PROJECTILE:** each adds `ShotEffectComponent{_tags="perk_component", extra_modifier="<name>"}`. DUPLICATE_PROJECTILE also multiplies the projectile damage multiplier by 1.25.
  - **FASTER_WANDS:** a one-off change to held wands: `reload_time*0.8-5` and `fire_rate_wait*0.8-5` via `ComponentObjectSetValue(model, "gun_config"/"gunaction_config", ...)`, plus `mana_charge_speed += 30`.
- **Arena perk patches** — [Arena append/perk.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/append/perk.lua):
  - Wraps `perk_get_spawn_order` to skip perks with run flag `perk_blacklist_<ID>`.
  - Wraps `perk_pickup` (same 6-parameter signature) to reseed `SetRandomSeed` for multiplayer sync.
  - Arena's own grant helper creates a fake perk entity and re-applies effects with care for `one_off_effect` and `do_not_reapply` — [Arena helpers/player.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/helpers/player.lua).

### Inferences
- **Grant a perk directly:** `dofile_once("data/scripts/perks/perk.lua"); perk_pickup(0, player, "PROJECTILE_HOMING", false, false, true)`.
- **Strip all perks between matches:** `IMPL_remove_all_perks(player)`.
- **Add a custom perk or card:** append a file containing `table.insert(perk_list, { id="ROUNDS_TANK", ui_name="...", ui_description="...", ui_icon="mods/rounds/files/ui/tank.png", perk_icon="mods/rounds/files/items/tank.png", stackable=STACKABLE_YES, func=function(item, who, name, count) ... end, func_remove=function(who) ... end })`. This follows the same pattern as the example mod's spell append (section 4).
- **Perk state is shared per Noita instance.** It lives in run flags and globals such as `PERK_SHIELD_COUNT`, so the system assumes one player per game. That is fine for networked PvP, where each client runs its own world, but it breaks for "hot-seat" PvP with two player entities in one world.
- **A practical card system** keeps its own card table (as Arena's `upgrades` does, section 7). Perk-backed cards call `perk_pickup(..., true)`; everything else edits components directly.

### Gaps
- The engine-level behaviour of the `SAVING_GRACE` and `RESPAWN` game effects (exact trigger conditions, respawn location) is not described in any fetched source. Arena's re-implementation is the only explicit description.

---

## 4. Wands & spells: AbilityComponent, creating and giving wands, the spell table, custom spells

### Takeaway
A wand is an item entity with an **AbilityComponent** (`use_gun_script=1`). Its configuration is split across two sub-objects edited with `ComponentObjectSetValue2`:
- **`gun_config` (ConfigGun):** actions_per_round, shuffle_deck_when_empty, reload_time, deck_capacity.
- **`gunaction_config` (ConfigGunActionInfo):** fire_rate_wait (cast delay in frames), spread_degrees, speed_multiplier and the other `c.*` fields.

Spells are child "card" entities made by `CreateItemActionEntity`. The helpers `AddGunAction` and `AddGunActionPermanent` (always-cast) live in `data/scripts/gun/procedural/gun_action_utils.lua`. Spell definitions are the global `actions` table in `data/scripts/gun/gun_actions.lua` (**422 active spells**), and mods add spells with `ModLuaFileAppend` plus `table.insert(actions, {...})`.

### Cited Findings
- **AbilityComponent fields** — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt):
  - Mana: `mana`, `mana_max` (default 100), `mana_charge_speed` (default 10).
  - Reload: `never_reload`, `reload_time_frames`.
  - Gun script: `use_gun_script` ("If 1, the default ability behaviour is replaced with one that uses the lua gun system"), `gun_level`, `add_these_child_actions`, `gun_config` (ConfigGun), `gunaction_config` (ConfigGunActionInfo).
  - Item: `ui_name`, `drop_as_item_on_death`.
  - Internal timers: `mNextFrameUsable`, `mReloadFramesLeft`, `mReloadNextFrameUsable` ("hax, don't touch!").
- **ConfigGun defaults:** `actions_per_round = 1`, `shuffle_deck_when_empty = false`, `reload_time = 40`, `deck_capacity = 2` — [mirror gun_generated.lua](https://github.com/oshinop/noita-data/blob/main/scripts/gun/gun_generated.lua).
- **ConfigGunActionInfo defaults** (the `c.*` fields inside spell actions) — [mirror gunaction_generated.lua](https://github.com/oshinop/noita-data/blob/main/scripts/gun/gunaction_generated.lua):
  - **Timing and motion:** `fire_rate_wait=0`, `speed_multiplier=1.0`, `child_speed_multiplier=1.0`, `dampening=1`.
  - **Spread and pattern:** `spread_degrees=0`, `pattern_degrees=0`.
  - **Feel:** `screenshake=0`, `recoil=0`.
  - **Damage adds:** `damage_melee_add`, `damage_projectile_add`, `damage_electricity_add`, `damage_fire_add`, `damage_explosion_add`, `damage_ice_add`, `damage_slice_add`, `damage_healing_add`, `damage_curse_add`, `damage_drill_add` (all 0), plus `damage_null_all=0`.
  - **Crits:** `damage_critical_chance=0`, `damage_critical_multiplier=0`.
  - **Explosion and knockback:** `explosion_radius=0`, `explosion_damage_to_materials=0`, `knockback_force=0`.
  - **Reload and lightning:** `reload_time=0`, `lightning_count=0`.
  - **Materials and trails:** `material`, `material_amount`, `trail_material`, `trail_material_amount`.
  - **Projectile behaviour:** `bounces=0`, `gravity=0`, `light=0`, `lifetime_add=0`.
  - **Gore and physics:** `blood_count_multiplier=1.0`, `gore_particles=0`, `ragdoll_fx=0`, `friendly_fire=false`, `physics_impulse_coeff=0`.
  - **Attached entities:** `sprite`, `extra_entities=""`, `game_effect_entities=""`, `sound_loop_tag`, `projectile_file`.
  - **Metadata:** the `action_*` group, e.g. `action_mana_drain=10` and `action_max_uses=-1`.
- **Other gun constants:** shot effects have `recoil_knockback` (the `shot_effects.recoil_knockback` seen in actions) — [mirror gunshoteffects_generated.lua](https://github.com/oshinop/noita-data/blob/main/scripts/gun/gunshoteffects_generated.lua). The spell-type enum is `ACTION_TYPE_PROJECTILE=0`, `STATIC_PROJECTILE=1`, `MODIFIER=2`, `DRAW_MANY=3`, `MATERIAL=4`, `OTHER=5`, `UTILITY=6`, `PASSIVE=7` — [mirror gun_enums.lua](https://github.com/oshinop/noita-data/blob/main/scripts/gun/gun_enums.lua).
- **Spell entry fields:** `id`, `name`, `description`, `sprite`, `sprite_unidentified`, `related_projectiles`, `related_extra_entities`, `type`, `spawn_level`, `spawn_probability`, `spawn_requires_flag`, `price`, `mana`, `max_uses`, `never_unlimited`, `custom_xml_file`, `action` (function), `recursive`, `ai_never_uses`, `is_dangerous_blast`, `sound_loop_tag` — [mirror gun_actions.lua](https://github.com/oshinop/noita-data/blob/main/scripts/gun/gun_actions.lua).
- **gun.lua helpers:** `add_projectile(entity_filename)`, `add_projectile_trigger_timer(file, delay_frames, draw_count)`, `add_projectile_trigger_hit_world(...)`, `add_projectile_trigger_death(...)`, `draw_actions(n, true)`, the global `current_reload_time`, and `_add_extra_modifier_to_shot(name)`. `draw_shot()` calls `SetRandomSeed( GameGetFrameNum(), GameGetFrameNum() )` — [mirror gun.lua](https://github.com/oshinop/noita-data/blob/main/scripts/gun/gun.lua).
- **Official custom-spell example** — [example/files/actions.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/files/actions.lua), [example/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/init.lua):
  - The appended file does `table.insert( actions, { id = "SEA_OF_SWAMP", name = "Sea of swamp", description = "How useful", sprite = "mods/example/files/actions/sea_swamp.png", type = ACTION_TYPE_MATERIAL, spawn_level = "0,4,5,6", spawn_probability = "1,1,1,1", price = 350, mana = 140, max_uses = 3, action = function() add_projectile("mods/example/files/actions/sea_swamp.xml"); c.fire_rate_wait = c.fire_rate_wait + 15 end } )`.
  - It is registered with `ModLuaFileAppend( "data/scripts/gun/gun_actions.lua", "mods/example/files/actions.lua" )`.
- **`gun_action_utils.lua` helpers** — [mirror gun_action_utils.lua](https://github.com/oshinop/noita-data/blob/main/scripts/gun/procedural/gun_action_utils.lua):
  - `AddGunActionPermanent( entity_id, action_id )`:
    1. Calls `CreateItemActionEntity(action_id)` and `EntityAddChild(wand, action)`.
    2. Raises `gun_config.deck_capacity` by 1.
    3. Sets `ItemComponent.permanently_attached = "1"`.
    4. Disables the action's `enabled_in_world` components.
  - Also: `AddGunAction( entity_id, action_id )`, `find_the_wand_held( entity_id )`, `find_all_wands_held( entity_id )`.
- **Wand-related API:** `CreateItemActionEntity( action_id, x=0, y=0 ) -> entity_id`, `EntityGetWandCapacity( entity )`, `GamePickUpInventoryItem( who_picks_up_entity_id, item_entity_id, do_pick_up_effects=true )`, `GameKillInventoryItem( inventory_owner_entity_id, item_entity_id )`, `GameGetAllInventoryItems( entity_id )`, `GameRegenItemActionsInPlayer( entity_id )` — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt).
- **Wand item files that exist:** `data/entities/items/wand_level_01.xml`, `wand_unshuffle_01.xml`, `starting_wand_rng.xml` — [data.wak (read-only grep)](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak).
- **How Daily Practice gives wands:**
  1. Kill the existing `inventory_quick` children with `GameKillInventoryItem`.
  2. `EntityLoad("data/entities/items/wand_daily_0N.xml", ...)`.
  3. `GamePickUpInventoryItem(player_entity, item_entity, false)`.
  — [daily_practice/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/daily_practice/init.lua)
- **Arena's wand upgrades:** a wand is an inventory item whose AbilityComponent has `use_gun_script == true`. Upgrades such as `MAX_MANA_ALL` edit `mana_max` with `ComponentSetValue2` — [upgrades.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/misc/upgrades.lua). Arena also ships the third-party `EZWand.lua` wand helper library — [noita-arena repo](https://github.com/EvaisaDev/noita-arena).
- **The spark bolt as a damage reference:** `LIGHT_BULLET` does `add_projectile("data/entities/projectiles/deck/light_bullet.xml")` with fire_rate_wait +3, spread −1, crit +5 and mana 5. Its projectile has `damage="0.12"` (= 3 HP), speed 750–850, lifetime 40 and **no HitboxComponent** — [mirror gun_actions.lua](https://github.com/oshinop/noita-data/blob/main/scripts/gun/gun_actions.lua), [mirror light_bullet.xml](https://github.com/oshinop/noita-data/blob/main/entities/projectiles/deck/light_bullet.xml).

### Inferences
- **Deterministic "ROUNDS gun"** (untested sketch):
```lua
dofile_once("data/scripts/gun/procedural/gun_action_utils.lua")
local function make_rounds_gun(player, x, y)
  local wand = EntityLoad("data/entities/items/wand_level_01.xml", x, y)
  for _, c in ipairs(EntityGetAllChildren(wand) or {}) do EntityKill(c) end   -- drop procedural spells
  local ab = EntityGetFirstComponentIncludingDisabled(wand, "AbilityComponent")
  ComponentObjectSetValue2(ab, "gun_config", "actions_per_round", 1)
  ComponentObjectSetValue2(ab, "gun_config", "deck_capacity", 1)
  ComponentObjectSetValue2(ab, "gun_config", "reload_time", 30)          -- frames
  ComponentObjectSetValue2(ab, "gun_config", "shuffle_deck_when_empty", false)
  ComponentObjectSetValue2(ab, "gunaction_config", "fire_rate_wait", 12) -- cast delay, frames
  ComponentObjectSetValue2(ab, "gunaction_config", "spread_degrees", 2)
  ComponentSetValue2(ab, "mana_max", 1000); ComponentSetValue2(ab, "mana", 1000); ComponentSetValue2(ab, "mana_charge_speed", 500)
  AddGunAction(wand, "LIGHT_BULLET")
  GamePickUpInventoryItem(player, wand, false)
  return wand
end
-- card "Bouncy": AddGunActionPermanent(wand, "BOUNCE")  (always-cast; raises deck_capacity by itself)
```
- **Cast delay and recharge are separate.** A "fire rate" card should edit `gunaction_config.fire_rate_wait`; a "reload" card should edit `gun_config.reload_time`. Both are in frames, 60 per second.
- **Always-cast modifiers are a clean way to express card stacking:** each card adds one permanent modifier, e.g. DAMAGE (+0.4 = +10 dmg, +5 frames) or BOUNCE. Alternatively, add ShotEffectComponents (section 5), which leave the deck untouched.
- **Shot randomness is seeded from the frame number.** `draw_shot()` uses `GameGetFrameNum()` as its seed, so spread and shuffle results differ per client in networked play (section 9).

### Gaps
- Whether editing the deck of a wand already in the inventory needs an explicit refresh (`GameRegenItemActionsInPlayer`?) is not documented; test it.
- The full set of keys inside `gun_config` (beyond the four ConfigGun fields) is not documented.

---

## 5. Modifying projectiles ("bullet behaviour") for upgrade cards

### Takeaway
There are four layers, cleanest first:
1. **Wand-level `c.*` changes** made by spells or always-casts.
2. **`ShotEffectComponent{extra_modifier="name"}` on the player.** It runs a named function from `data/scripts/gun/gun_extra_modifiers.lua` on every wand shot; perks BOUNCE, LOWER_SPREAD and FAST_PROJECTILES use it, and it stacks by adding more components. Mods can add new named functions by appending to that file.
3. **Projectile add-ons through `c.extra_entities` / `c.game_effect_entities`:** XMLs such as `homing.xml`, `piercing_shot.xml`, `arc_electric.xml` and `effect_apply_poison.xml` attached to each projectile.
4. **A LuaComponent with `script_shot` on the shooter** that edits every spawned projectile's ProjectileComponent, HomingComponent or SpriteComponent directly. The vanilla `*_enemy.lua` perk scripts work this way.

### Cited Findings
- **ShotEffectComponent fields:** `extra_modifier` "name of modifier function executed per projectile from 'gun_extra_modifiers.lua'", plus `condition_effect` / `condition_status`, which require the shooter to have a given game effect or status — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt).
- **How gun.lua applies them:** it keeps `active_extra_modifiers`. `_add_extra_modifier_to_shot(name)` prints an error if `extra_modifiers[name] == nil`. During a shot each entry runs as `extra_modifiers[modifier]()`, and `gun_extra_modifiers.lua` is loaded at the end of gun.lua — [mirror gun.lua](https://github.com/oshinop/noita-data/blob/main/scripts/gun/gun.lua).
- **All vanilla extra modifiers and their bodies** — [mirror gun_extra_modifiers.lua](https://github.com/oshinop/noita-data/blob/main/scripts/gun/gun_extra_modifiers.lua):
  - **Damage and crits:**
    - `critical_hit_boost`: crit +5.
    - `critical_plus_small`: crit +40.
    - `powerful_shot`: explosion +0.1, projectile +0.6, speed ×2.5, lifetime +20.
    - `damage_plus_small`: projectile +0.3, then ×1.25 (healing ×1.25).
    - `damage_projectile_boost`: `c.damage_projectile_mul + 0.5`.
  - **Freeze and knockback:**
    - `game_effect_freeze`: adds `effect_frozen.xml`.
    - `extra_knockback`: knockback +6.
  - **Accuracy and recoil:**
    - `lower_spread`: spread −25, explosion +0.2, projectile +0.5, fire_rate_wait +2.
    - `laser_aim`: spread −20, speed ×1.4.
    - `low_recoil`: speed ×0.8 and reduced recoil.
  - **Projectile behaviour:**
    - `bounce`: bounces +3, lifetime +60.
    - `projectile_homing_shooter` / `projectile_homing_shooter_wizard`: add `perks/projectile_homing_shooter.xml`.
    - `fizzle`.
    - `explosive_projectile`: radius +15, explosion +0.4, projectile +0.2, fire_rate_wait +40, speed ×0.75.
  - **Trails:** `projectile_alcohol_trail`, `projectile_fire_trail`, `projectile_acid_trail`, `projectile_oil_trail`, `projectile_water_trail`, `projectile_gunpowder_trail`, `projectile_poison_trail`, `projectile_lava_trail` (each +5 trail material).
  - **Speed and spread:**
    - `gravity` / `antigravity`: ±600.
    - `duplicate_projectile`: 50% chance to re-run the last action, using frame-seeded RNG.
    - `high_spread`: +30.
    - `extreme_spread`: +80.
    - `fast_projectiles`: speed ×1.75.
    - `slow_firing`: cast delay and reload +5.
  - **Other:** `food_clock`.
- **How perks attach modifiers:** `EntityAddComponent( entity_who_picked, "ShotEffectComponent", { _tags = "perk_component", extra_modifier = "bounce" } )` for BOUNCE, with `lower_spread` and `extra_knockback` (both stackable perks), `fast_projectiles` and `duplicate_projectile` added the same way. For enemies the same perks add a LuaComponent with `script_shot="data/scripts/perks/<x>_enemy.lua"` and `execute_every_n_frame="-1"` — [mirror perk_list.lua](https://github.com/oshinop/noita-data/blob/main/scripts/perks/perk_list.lua).
- **LuaComponent shot hook:** `script_shot` calls `shot( projectile_entity_id )` on Message_Shot. Rate limits `limit_how_many_times_per_frame` and `limit_to_every_n_frame` apply to `script_shot` by default, or to all callbacks if `limit_all_callbacks` is set — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt).
- **Vanilla shot scripts:**
  - `projectile_homing_enemy.lua`: `function shot( entity_id ) ... EntityAddComponent( entity_id, "HomingComponent", { homing_targeting_coeff = "130.0", homing_velocity_multiplier = "0.86" } ) end` — [mirror projectile_homing_enemy.lua](https://github.com/oshinop/noita-data/blob/main/scripts/perks/projectile_homing_enemy.lua).
  - `bounce_enemy.lua` sets ProjectileComponent `bounce_always=true`, `bounce_at_any_angle=true`, `bounce_energy=0.9`, `bounces_left += 10` and lifetime +60 — [mirror bounce_enemy.lua](https://github.com/oshinop/noita-data/blob/main/scripts/perks/bounce_enemy.lua).
- **`data/entities/misc/homing.xml`** is just `<Entity><HomingComponent homing_targeting_coeff="130.0" homing_velocity_multiplier="0.86"/></Entity>` — [mirror homing.xml](https://github.com/oshinop/noita-data/blob/main/entities/misc/homing.xml). **HomingComponent fields:** `target_tag` (default `homing_target`), `target_who_shot`, `detect_distance` 150, `homing_velocity_multiplier` 0.9, `homing_targeting_coeff` 160, `just_rotate_towards_target`, `max_turn_rate` 0.05, `predefined_target`, `look_for_root_entities_only` — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt).
- **ProjectileComponent fields** — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt):
  - **Lifetime and motion:** `lifetime`, `speed_min`/`speed_max`, `friction`, `direction_random_rad`.
  - **Bouncing:** `bounces_left`, `bounce_energy` (0.5), `bounce_always`, `bounce_at_any_angle`.
  - **Penetration and collision:** `penetrate_world`, `penetrate_entities` ("damages each entity only once"), `on_collision_die`, `collide_with_tag` (`hittable`), `dont_collide_with_tag`, `collide_with_shooter_frames` ("-1 won't collide with shooter at all").
  - **Explosions:** `on_death_explode`, `explosion_dont_damage_shooter`, `config_explosion` (ConfigExplosion).
  - **Damage:** `damage`, `damage_by_type` (ConfigDamagesByType), `damage_critical` (ConfigDamageCritical), `damage_game_effect_entities`.
  - **Knockback:** `knockback_force` ("final_knockback = knockback_force * VelocityComponent.mVelocity * VelocityComponent.mass / who_we_hit.mass").
  - **Allegiance:** `friendly_fire` ("if true, will damage same herd id"), `never_hit_player`.
  - **Terrain and splitting:** `ground_penetration_coeff`, `ground_penetration_max_durability_to_destroy`, `on_death_duplicate_remaining`.
  - **Gun config and shooter:** `config` (ConfigGunActionInfo), `mWhoShot`, `mShooterHerdId`.
- **Size-related components:**
  - SpriteComponent has `has_special_scale`, `special_scale_x`, `special_scale_y` ("this overrides the scale of the entity, if has_special_scale").
  - AreaDamageComponent has `circle_radius`, `damage_per_frame`, `update_every_n_frame`, `entity_responsible`, `entities_with_tag` (`mortal`), `aabb_min/max` and `damage_type`.
  — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt)
- **Card-relevant spell definitions** — [mirror gun_actions.lua](https://github.com/oshinop/noita-data/blob/main/scripts/gun/gun_actions.lua):
  - **Damage:**
    - `DAMAGE`: +0.4 dmg, +5 cast delay, recoil +10, mana 5.
    - `HEAVY_SHOT`: +1.75 dmg, speed ×0.3, +10 frames, mana 7.
    - `LIGHT_SHOT`: −1.0 dmg, speed ×7.5, −3 frames.
    - `BLOODLUST`: +1.3 dmg, friendly_fire, +6 spread, +8 frames.
    - `CRITICAL_HIT`: crit +15.
  - **Homing and piercing:**
    - `HOMING`: extra entity `data/entities/misc/homing.xml`, mana 70.
    - `HOMING_SHORT`: `homing_short.xml`, mana 40.
    - `PIERCING_SHOT`: `piercing_shot.xml`, −0.6 dmg, `c.friendly_fire = true`, mana 140.
  - **Bounce and explosions:**
    - `BOUNCE`: +10 bounces, mana 0.
    - `EXPLOSIVE_PROJECTILE`: radius +15, explosion +0.2, +40 frames, speed ×0.75, mana 30.
    - `CLUSTERMOD`: adds `clusterbomb.xml`.
  - **Elemental and status:**
    - `ELECTRIC_CHARGE`: `lightning_count` +1, electricity +0.1.
    - `ARC_ELECTRIC`: adds `arc_electric.xml`.
    - `POISON_TRAIL`: `game_effect_entities` gains `data/entities/misc/effect_apply_poison.xml`, `trail_material` gains `poison` (+9).
    - `FREEZE`: ice +0.2 and `effect_frozen.xml`.
    - `HITFX_TOXIC_CHARM`.
    - `AREA_DAMAGE`: adds `area_damage.xml`.
  - **Speed, knockback, accuracy:**
    - `KNOCKBACK`: knockback +5.
    - `SPEED`: speed ×2.5, capped at 20.
    - `SPREAD_REDUCE`: −60.
    - `HEAVY_SPREAD`: +720 spread, −7 frames, −15 reload.
  - **Timing and mana:**
    - `RECHARGE`: −10 cast delay, −20 reload.
    - `LIFETIME`: +75.
    - `MANA_REDUCE`: mana −30, +10 frames.
  - **Multicast:**
    - `BURST_2`: draws 2.
    - `SCATTER_3`: draws 3, +20 spread.
  - **Projectiles:** `BUCKSHOT` fires 3× `buckshot_player.xml`, +14 spread, +8 frames.
  - **Shields:** `ENERGY_SHIELD_SHOT` (modifier), `ENERGY_SHIELD_SECTOR` (passive).
- **Spawning projectiles from Lua:** `GameShootProjectile( shooter_entity, x, y, target_x, target_y, projectile_entity, send_message=true, verlet_parent_entity=0 )` — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt).
- **EW retargets homing for PvP.** It disables any homing whose `target_tag ~= "ew_peer"` near a reviving player, which implies PvP homing in EW targets an `ew_peer` tag — [local_health.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/local_health/local_health.lua). **Vanilla player tags** are `mortal,human,hittable,peasant,prey,player_unit,teleportable`, with no `homing_target` — [mirror player.xml](https://github.com/oshinop/noita-data/blob/main/entities/player.xml).
- **Herds:** all players use GenomeDataComponent `herd_id="player"` — [mirror player_base.xml](https://github.com/oshinop/noita-data/blob/main/entities/player_base.xml). Arena registers extra herds with `genomes:add("pvp", 0, 0, 0, {})`, `"pvp_client"` and `"dummy"` in init.lua — [Arena init.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/init.lua).

### Inferences
- **Custom stat modifiers for cards** (untested sketch):
```lua
-- init.lua
ModLuaFileAppend("data/scripts/gun/gun_extra_modifiers.lua", "mods/rounds/files/extra_modifiers.lua")
-- mods/rounds/files/extra_modifiers.lua
extra_modifiers.rounds_big_dmg = function()
  c.damage_projectile_add = c.damage_projectile_add + 0.4   -- +10 displayed
  c.fire_rate_wait        = c.fire_rate_wait + 8
end
extra_modifiers.rounds_bouncy = function() c.bounces = c.bounces + 3; c.lifetime_add = c.lifetime_add + 30 end
-- granting a card (stacking = add another component)
EntityAddComponent2(player, "ShotEffectComponent", { extra_modifier = "rounds_big_dmg", _tags = "rounds_card" })
-- per-projectile tweaks (homing toward opponents, size)
EntityAddComponent2(player, "LuaComponent", { script_shot = "mods/rounds/files/shot.lua", execute_every_n_frame = -1, _tags = "rounds_card" })
-- shot.lua
function shot(proj)
  if GameHasFlagRun("rounds_card_homing") then
    EntityAddComponent2(proj, "HomingComponent", { target_tag = "rounds_opponent", homing_targeting_coeff = 130, homing_velocity_multiplier = 0.86 })
  end
  local spr = EntityGetFirstComponent(proj, "SpriteComponent")
  if spr and GameHasFlagRun("rounds_card_big") then
    ComponentSetValue2(spr, "has_special_scale", true); ComponentSetValue2(spr, "special_scale_x", 2); ComponentSetValue2(spr, "special_scale_y", 2)
  end
end
```
- **Homing needs a targetable tag in PvP.** Vanilla homing (`homing.xml`, target tag `homing_target`) will probably not lock onto players, because players lack that tag. Either set `target_tag` on the projectile's HomingComponent in `script_shot` or tag opponents. EW's `ew_peer` target tag supports this reading.
- **Herds decide whether players can hurt each other.** All players share `herd_id="player"` and ProjectileComponent `friendly_fire` defaults to false, so cross-player damage depends on giving opponents a different herd, as Arena does with its `pvp` herds.
- **Avoid `damage_projectile_boost`.** It references `c.damage_projectile_mul`, which `ConfigGunActionInfo_Init` does not define, so it looks unused or broken.
- **Scaling a sprite does not make a bullet hit bigger.** The spark bolt projectile has no HitboxComponent. A functional "bigger bullets" card needs an AreaDamageComponent extra entity (like AREA_DAMAGE), an explosion radius, or both alongside the sprite scale.
- **Extra modifiers only affect wand shots.** They run inside the gun-script context, so they do not affect kicks or non-wand damage.

### Gaps
- Not verified whether `GetUpdatedEntityID()` inside an extra_modifier function returns the shooter.
- The exact projectile-vs-entity hit test (point-in-AABB along the path vs radius) is not documented.

---

## 6. Status / game effects

### Takeaway
Timed or permanent effects are child entities carrying a `GameEffectComponent`, usually with an `InheritTransformComponent`. There are two ways to create one:
- **By name:** `GetGameEffectLoadTo(entity, "EFFECT", always_load_new)` returns the component and the entity; set `frames` (`-1` means forever).
- **From XML:** `LoadGameEffectEntityTo(entity, "file.xml")` for custom setups.

PvP-useful effects include PROTECTION_ALL, PROTECTION_POLYMORPH, PROTECTION_PROJECTILE/EXPLOSION/FIRE/ELECTRICITY/MELEE/FREEZE, MOVEMENT_FASTER(_2X)/SLOWER(_2X), DAMAGE_MULTIPLIER, NO_HEAL, BERSERK, KNOCKBACK_IMMUNITY, REMOVE_FOG_OF_WAR and REGENERATION.

### Cited Findings
- **API:** `GameGetGameEffect( entity_id, game_effect_name ) -> component_id`, `GameGetGameEffectCount( entity_id, game_effect_name ) -> int`, `LoadGameEffectEntityTo( entity_id, game_effect_entity_file ) -> effect_entity_id`, `GetGameEffectLoadTo( entity_id, game_effect_name, always_load_new ) -> effect_component_id, effect_entity_id` — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt).
- **GameEffectComponent fields** — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt):
  - **Core:** `effect` (GAME_EFFECT enum), `custom_effect_id` (when effect is `CUSTOM`), `frames` ("-1 = forever").
  - **Stacking and messaging:** `exclusivity_group` ("previous game effects with the same exclusivity group as new one will be removed when calling LoadGameEffectEntityTo"), `report_block_msg`, `disable_movement`.
  - **Polymorph:** `polymorph_target`, `mSerializedData` ("polymorph stores the serialized entity here").
  - **Teleportation:** `teleportation_probability`, `teleportation_delay_min_frames`, `teleportation_radius_min/max`.
  - **Healing cap and causes:** `no_heal_max_hp_cap`, `caused_by_ingestion_status_effect`, `caused_by_stains`.
  - **Internal flags:** `mCharmEnabledTeleporting` ("When charmed, will try to enable teleporting (tag:teleportable_NOT)"), `mIsSpent` ("29.4.2024 - this is used internally to make RESPAWN perk disabled in the UI").
- **Every `effect="..."` value found in vanilla data files** — [data.wak (read-only grep)](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak):
  - **Protections:** PROTECTION_ALL, PROTECTION_DURING_TELEPORT, PROTECTION_ELECTRICITY, PROTECTION_EXPLOSION, PROTECTION_FIRE, PROTECTION_FOOD_POISONING, PROTECTION_FREEZE, PROTECTION_MELEE, PROTECTION_POLYMORPH, PROTECTION_PROJECTILE, PROTECTION_RADIOACTIVITY, STUN_PROTECTION_ELECTRICITY, STUN_PROTECTION_FREEZE, KNOCKBACK_IMMUNITY, STAINLESS_ARMOUR.
  - **Movement:** MOVEMENT_FASTER, MOVEMENT_FASTER_2X, MOVEMENT_SLOWER, MOVEMENT_SLOWER_2X, LEVITATION, FASTER_LEVITATION, HOVER_BOOST.
  - **Damage and healing:** DAMAGE_MULTIPLIER, CRITICAL_HIT_BOOST, LOW_HP_DAMAGE_BOOST, BERSERK, WEAKNESS, REGENERATION, HEALING_BLOOD, NO_HEAL, MANA_REGENERATION.
  - **Survival:** SAVING_GRACE, RESPAWN.
  - **Elemental and debuffs:** ON_FIRE, FROZEN, FROZEN_SPEED_UP, ELECTROCUTION, POISON, RADIOACTIVE, INTERNAL_FIRE, INTERNAL_ICE, OILED, WET, SLIMY, BLOODY, JARATE, DRUNK, CONFUSION, BLINDNESS, FOOD_POISONING, ALLERGY_RADIOACTIVE.
  - **Polymorph and teleport:** POLYMORPH, POLYMORPH_RANDOM, POLYMORPH_UNSTABLE, POLYMORPH_CESSATION, TELEPORTATION, UNSTABLE_TELEPORTATION, TELEPORTITIS.
  - **Projectile and corpse:** PROJECTILE_HOMING, EXPLODING_CORPSE, EXPLODING_CORPSE_SHOTS, KNOCKBACK.
  - **Wand and inventory:** ABILITY_ACTIONS_MATERIALIZED, EDIT_WANDS_EVERYWHERE, NO_WAND_EDITING.
  - **Misc:** CHARM, INVISIBILITY, REMOVE_FOG_OF_WAR, TELEPATHY, WORM_ATTRACTOR, WORM_DETRACTOR, BREATH_UNDERWATER, IRON_STOMACH, NO_DAMAGE_FLASH, NO_SLIME_SLOWDOWN, STAINS_DROP_FASTER, MELEE_COUNTER, GLOBAL_GORE, EXTRA_MONEY, EXTRA_MONEY_TRICK_KILL, FRIEND_FIREMAGE, FRIEND_THUNDERMAGE, FARTS, RAINBOW_FARTS, DISINTEGRATED, CUSTOM, CUSTOM_RAGDOLL_ENTITY, NONE.
- **Example XMLs from EW:**
  - `<Entity><InheritTransformComponent/><GameEffectComponent effect="PROTECTION_ALL" frames="300" disable_movement="0"/></Entity>` — [safe_effect.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/safe_effect.xml).
  - `effect="REMOVE_FOG_OF_WAR" frames="-1"` — [ase.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/ase.xml).
- **Example code from Arena:** `local effect = GetGameEffectLoadTo( entity_id, "PROTECTION_ALL", true); ComponentSetValue2( effect, "frames", 60 )` — [kill_check.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/misc/kill_check.lua).
- **Removing an effect:** `IMPL_remove_all_perks` expires a perk's effect by setting its `frames` to 1 — [mirror perk.lua](https://github.com/oshinop/noita-data/blob/main/scripts/perks/perk.lua).
- **Effect-tuning magic numbers:** `GAMEEFFECT_CRITICAL_HIT_BOOST_CRIT_EXTRA_CHANCE="10"`, `GAMEEFFECT_MOVEMENT_FASTER_SPEED_MULTIPLIER="1.5"`, `GAMEEFFECT_FIRE_MOVEMENT_SPEED_MULTIPLIER="1.15"`, `GAMEEFFECT_MANA_REGENERATION_SPEED_MULTIPLIER="3"`, `GAMEEFFECT_GLOBAL_GORE_GORE_MULTIPLIER="5"`, `GAMEEFFECT_EXTRA_MONEY_TRICK_KILL_MULTIPLIER="2"` — [mirror magic_numbers.xml](https://github.com/oshinop/noita-data/blob/main/magic_numbers.xml).
- **Stains and ingestion are a separate system:** `StatusEffectDataComponent` holds `stain_effects` and `ingestion_effects`; the status list lives in `data/scripts/status_effects/status_list.lua`, which EW loads with `dofile_once` — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt), [local_health.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/local_health/local_health.lua).

### Inferences
- **Block window:** `GetGameEffectLoadTo(p, "PROTECTION_ALL", true)` with `frames=20` is the simplest "block" invulnerability.
- **Anti-polymorph:** give every player a permanent `PROTECTION_POLYMORPH`.
- **No healing mid-round:** `NO_HEAL` blocks healing during a round (its `no_heal_max_hp_cap` field suggests it caps HP at the current value).
- **Debuff cards** can attach effect XMLs to projectiles via `c.game_effect_entities` or ProjectileComponent `damage_game_effect_entities`; FREEZE and POISON_TRAIL already show the pattern.
- **Use `exclusivity_group`** so that re-applying a speed buff replaces it instead of stacking.

### Gaps
- The local docs have no per-effect description table for the GAME_EFFECT enum; the exact numeric behaviour of most effects must be tested.

---

## 7. GUI API for a card-pick screen; freezing players while a menu is open

### Takeaway
Noita's GUI is immediate-mode:
- **Lifecycle:** `GuiCreate()` once, then `GuiStartFrame(gui)` every frame (e.g. in `OnWorldPostUpdate`).
- **Ids and layering:** every widget needs a stable numeric id (use `GuiIdPush`/`GuiIdPushString` to namespace them), and `GuiZSet` controls layering.
- **Card widgets:** draw cards with `GuiImage`/`GuiImageNinePiece`/`GuiImageButton` and read hover and click state with `GuiGetPreviousWidgetInfo`.
- **Text and tooltips:** `GuiText` and `GuiTooltip`.
- **Placement:** `GuiGetScreenDimensions`.

There is no Lua call that pauses the simulation. Arena freezes a player by disabling ControlsComponent (`enabled=false`), CharacterDataComponent and PlatformShooterPlayerComponent, and does card picking in a safe lobby between rounds.

### Cited Findings
- **GUI signatures** — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt):
  - **Lifecycle:** `GuiCreate() -> gui`, `GuiDestroy(gui)`, `GuiStartFrame(gui)`.
  - **Options and colour:**
    - `GuiOptionsAdd(gui, option)`, `GuiOptionsAddForNextWidget(gui, option)`, `GuiOptionsRemove`, `GuiOptionsClear`.
    - `GuiColorSetForNextWidget(gui, r, g, b, a)`.
  - **Depth and ids:**
    - `GuiZSet(gui, z)` ("Larger z = deeper", reset on GuiStartFrame), `GuiZSetForNextWidget`.
    - `GuiIdPush(gui, id)`, `GuiIdPushString(gui, str)`, `GuiIdPop(gui)`.
  - **Animation:** `GuiAnimateBegin/End`, `GuiAnimateAlphaFadeIn(gui, id, speed, step, reset)`, `GuiAnimateScaleIn(gui, id, acceleration, reset)`.
  - **Text and images:**
    - `GuiText(gui, x, y, text, scale=1, font="", font_is_pixel_font=true)`.
    - `GuiImage(gui, id, x, y, sprite_filename, alpha=1, scale=1, scale_y=0, rotation=0, rect_animation_playback_type, rect_animation_name)`.
    - `GuiImageNinePiece(gui, id, x, y, width, height, alpha=1, sprite_filename="data/ui_gfx/decorations/9piece0_gray.png", sprite_highlight_filename=...)`.
  - **Buttons:**
    - `GuiButton(gui, id, x, y, text, scale=1, font="", font_is_pixel_font=true) -> clicked, right_clicked`.
    - `GuiImageButton(gui, id, x, y, text, sprite_filename) -> clicked, right_clicked`.
  - **Boxes and tooltips:**
    - `GuiBeginAutoBox(gui)` / `GuiEndAutoBoxNinePiece(gui, margin=5, size_min_x=0, size_min_y=0, ...)`.
    - `GuiTooltip(gui, text, description)`.
  - **Scroll containers:** `GuiBeginScrollContainer(gui, id, x, y, width, height, scrollbar_gamepad_focusable=true, margin_x=2, margin_y=2)` / `GuiEndScrollContainer`.
  - **Layouts:**
    - `GuiLayoutBeginHorizontal(gui, x, y, position_in_ui_scale=false, margin_x=2, margin_y=2)` ("otherwise x and y are given as a percentage (0-100) of the gui screen size").
    - `GuiLayoutBeginVertical(...)`, `GuiLayoutAddHorizontalSpacing`, `GuiLayoutAddVerticalSpacing`, `GuiLayoutEnd`, `GuiLayoutBeginLayer/EndLayer`.
  - **Measurement:**
    - `GuiGetScreenDimensions(gui) -> width, height` ("may change depending on the game resolution because the UI is scaled for pixel-perfect text rendering").
    - `GuiGetTextDimensions(gui, text, scale=1, line_spacing=2, font="", font_is_pixel_font=true)`.
    - `GuiGetImageDimensions(gui, image_filename, scale=1)`.
    - `GuiGetPreviousWidgetInfo(gui) -> clicked, right_clicked, hovered, x, y, width, height, draw_x, draw_y, draw_width, draw_height`.
  - **Restricted widgets:** `GuiSlider` and `GuiTextInput` are "not intended to be outside mod settings menu, and might bug elsewhere".
- **`GUI_OPTION` values** in `data/scripts/lib/utilities.lua` — [mirror utilities.lua](https://github.com/oshinop/noita-data/blob/main/scripts/lib/utilities.lua):
  - **Interaction:** `None=0`, `IsDraggable=1`, `NonInteractive=2`, `AlwaysClickable=3`, `ClickCancelsDoubleClick=4`, `IgnoreContainer=5`, `NoPositionTween=6`, `ForceFocusable=7`, `HandleDoubleClickAsClick=8`.
  - **Layout:** `Layout_InsertOutsideLeft=10`, `Layout_InsertOutsideRight=11`, `Layout_InsertOutsideAbove=12`, `Layout_ForceCalculate=13`, `Layout_NextSameLine=14`, `Layout_NoLayouting=15`.
  - **Alignment and snapping:** `Align_HorizontalCenter=16`, `Align_Left=17`, `FocusSnapToRightEdge=18`, `NoPixelSnapY=19`.
  - **Drawing:** `DrawAlwaysVisible=20`, `DrawNoHoverAnimation=21`, `DrawWobble=22`, `DrawFadeIn=23`, `DrawScaleIn=24`, `DrawWaveAnimateOpacity=25`, `DrawSemiTransparent=26`, `DrawActiveWidgetCursorOnBothSides=27`, `DrawActiveWidgetCursorOff=28`, `TextRichRendering=29`.
  - **Misc and hacks:** `NoSound=47`, `Hack_ForceClick=48`, `Hack_AllowDuplicateIds=49`, `ScrollContainer_Smooth=50`, `IsExtraDraggable=51`, `_SnapToCenter=62`, `Disabled=63`.
  - **Rect-animation playback:** `PlayToEndAndHide=0`, `PlayToEndAndPause=1`, `Loop=2`.
- **Arena's card-pick GUI** (`upgrade_system.lua`) — [upgrade_system.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/misc/upgrade_system.lua):
  - It is built from GuiCreate, GuiStartFrame, GuiImage (×5), GuiText, GuiZSetForNextWidget, GuiGetPreviousWidgetInfo, GuiGetTextDimensions, GuiGetImageDimensions, `GuiOptionsAddForNextWidget(..., GUI_OPTION.NonInteractive)`, GuiColorSetForNextWidget, GuiGetScreenDimensions and GuiDestroy.
  - Card selection is read through Noita Online's binding object (`bindings:IsJustDown("arena_cards_select_card1")`) and a gamepad binding (`arena_cards_select_card_joy`).
- **Arena's card definitions** use `id`, `ui_name`, `ui_description`, `card_symbol`, `card_background`, `card_border`, `card_border_tint` ({r,g,b}), `card_symbol_tint` and `func(entity_who_picked)` — [upgrades.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/misc/upgrades.lua). The upgrade IDs are:
  - **All wands:** MAX_MANA_ALL, MANA_RECHARGE_ALL, CAST_DELAY_ALL, RELOAD_TIME_ALL, INCREASE_SPREAD_ALL, REDUCE_SPREAD_ALL, INCREASE_MULTICAST_ALL, REDUCE_MULTICAST_ALL, SLOTS_ALL, ADD_ALWAYS_CAST_ALL, UNSHUFFLE_ALL.
  - **Single wand:** MAX_MANA, MANA_RECHARGE, CAST_DELAY, RELOAD_TIME, INCREASE_SPREAD, REDUCE_SPREAD, INCREASE_MULTICAST, REDUCE_MULTICAST, SLOTS, ADD_ALWAYS_CAST, UNSHUFFLE.
  - **Other:** GOLD, RANDOM_PERK, HEALTH, COPY_WAND, DISCOUNT_SHOP, REROLL_SHOP, FUNGAL_SHIFT, FLASKS.
- **Arena's card-pick interactable:**
  - It toggles the run flags `card_menu_open`, `update_card_menu_state` and `chat_bind_disabled` inside `interacting(entity_who_interacted, entity_interacted, interactable_name)`.
  - It closes the menu when the player is more than 30 px away.
  - Its prompt text is set through `InteractableComponent.ui_text`.
  — [card_pick.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/misc/card_pick.lua)
- **Arena `Lock()`/`Unlock()`** — [Arena helpers/player.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/helpers/player.lua):
  - Lock: `ComponentSetValue2(controls, "enabled", false)`, then `EntitySetComponentIsEnabled(player, CharacterDataComponent, false)` and the same for `PlatformShooterPlayerComponent`, then sets the run flag `player_locked`.
  - Unlock: reverses those, re-enables `InventoryGuiComponent` and calls `GameSetCameraFree(false)`.
- **Other freeze tools:**
  - EW disables `InventoryGuiComponent` around teleports and re-enables it a frame later — [pvp.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua).
  - GameEffectComponent has `disable_movement` ("if set, will disable movement") — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt).
  - `GameIsInventoryOpen() -> bool` — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt).
- **EW's minimal HUD timer:** `GuiStartFrame(gui)` then `GuiText(gui, 128, 0, math.ceil(time / 60))` — [pvp.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua).

### Inferences
- **Card-pick screen** (untested sketch, called from `OnWorldPostUpdate`):
```lua
local gui = gui or GuiCreate()
function draw_card_pick(cards, on_pick)
  GuiStartFrame(gui)
  local sw, sh = GuiGetScreenDimensions(gui)
  local cw, ch, gap = 80, 110, 12
  local x0 = (sw - (#cards * cw + (#cards - 1) * gap)) / 2
  GuiIdPushString(gui, "rounds_cards")
  for i, card in ipairs(cards) do
    local x, y = x0 + (i - 1) * (cw + gap), sh * 0.25
    GuiZSetForNextWidget(gui, 10)
    GuiImageNinePiece(gui, i, x, y, cw, ch, 1, "mods/rounds/files/ui/card_9piece.png")
    local _, _, hovered = GuiGetPreviousWidgetInfo(gui)
    if hovered then GuiTooltip(gui, card.name, card.desc) end
    GuiZSetForNextWidget(gui, 5); GuiImage(gui, 100 + i, x + cw/2 - 16, y + 10, card.icon, 1, 2)
    GuiOptionsAddForNextWidget(gui, GUI_OPTION.Align_HorizontalCenter)
    GuiZSetForNextWidget(gui, 5); GuiText(gui, x + cw/2, y + ch - 30, card.name)
    if hovered and (InputIsMouseButtonJustDown(1) or InputIsKeyJustDown(Key_1 + i - 1)) then on_pick(card) end
  end
  GuiIdPop(gui)
end
```
  `Key_1 + i - 1` works because the key codes are consecutive (Key_1=30 … Key_9=38).
- **Treat the pick phase as a game state rather than a pause:**
  1. Lock controls as Arena does.
  2. Grant `PROTECTION_ALL` and kill all projectiles.
  3. Optionally teleport players into a "pick room" or keep them in place.
  4. Show the GUI until everyone has picked.
- **Disable the inventory GUI while the menu is open.** `InventoryGuiComponent` intercepts clicks, so turning it off avoids click-through into the wand inventory.

### Gaps
- What the `text` parameter of `GuiImageButton` does is unclear (it may label the button); test it.
- Whether GUI widgets stay clickable while ControlsComponent is disabled is untested; Arena reads its own key bindings instead.

---

## 8. Input: key/mouse/joystick polling, ControlsComponent, rebindable keybinds (for a "block" ability)

### Takeaway
The `Input*` functions are "debugish": they report raw key, mouse and joystick state regardless of menus or text entry, using SDL-style scancodes from `data/scripts/debug/keycodes.lua` (Key_a=4 … Key_LSHIFT=225, Mouse_left=1). The game's own action state, which follows the user's control settings and gamepad, is visible in `ControlsComponent.mButtonDown*`.

Rebindable mod keys are done in `settings.lua` with a custom `ui_fn` that waits for the next `InputIsKeyJustDown` and stores the code in a mod setting. EW took this pattern from the "Noita Fair Mod".

### Cited Findings
- **Polling functions** — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt):
  - **Keyboard and mouse:** `InputIsKeyDown(key_code) -> bool`, `InputIsKeyJustDown(key_code)`, `InputIsKeyJustUp(key_code)`, `InputGetMousePosOnScreen() -> x, y`, `InputIsMouseButtonDown(mouse_button)`, `InputIsMouseButtonJustDown`, `InputIsMouseButtonJustUp`.
  - **Joystick:** `InputIsJoystickButtonDown(joystick_index, joystick_button)`, `InputIsJoystickButtonJustDown(...)`, `InputGetJoystickAnalogButton(joystick_index, analog_button_index)` (0 = LT, 1 = RT), `InputIsJoystickConnected(joystick_index)`, `InputGetJoystickAnalogStick(joystick_index, stick_id=0) -> x, y`, `GameGetIsGamepadConnected()`.
  - **Caveat in the docs:** "Debugish function - returns if a key is down, does not depend on state. E.g. player could be in menus or inputting text. See data/scripts/debug/keycodes.lua for the constants."
- **Key-code constants** — [mirror keycodes.lua](https://github.com/oshinop/noita-data/blob/main/scripts/debug/keycodes.lua):
  - **Mouse:** `Mouse_left=1`, `Mouse_right=2`, `Mouse_middle=3`, `Mouse_wheel_up=4`, `Mouse_wheel_down=5`, `Mouse_x1=6`, `Mouse_x2=7`.
  - **Letters and digits:** `Key_a=4` … `Key_z=29` (e.g. `Key_e=8`, `Key_f=9`, `Key_q=20`, `Key_r=21`), `Key_1=30` … `Key_9=38`, `Key_0=39`.
  - **Special keys:** `Key_RETURN=40`, `Key_ESCAPE=41`, `Key_TAB=43`, `Key_SPACE=44`, `Key_F1=58`, `Key_LCTRL=224`, `Key_LSHIFT=225`, `Key_LALT=226`.
  - **Gamepad buttons:** `JOY_BUTTON_DPAD_UP=11`, `JOY_BUTTON_START=15`, `JOY_BUTTON_LEFT_SHOULDER=19`, `JOY_BUTTON_RIGHT_SHOULDER=20`, `JOY_BUTTON_A=23`, `JOY_BUTTON_B=24`, `JOY_BUTTON_X=25`, `JOY_BUTTON_Y=26`, plus `JOY_BUTTON_ANALOG_xx_*` values.
- **ControlsComponent button fields** are listed in section 1, including `mButtonDownKick`, `mButtonDownThrow`, `mButtonDownRightClick` and `mButtonDownInteract` — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt).
- **EW's rebind code** (comment: "KEY SWITCHER IS FROM NOITA FAIR MOD <3 thx") — [quant.ew/settings.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/settings.lua):
  - **`gather_key_codes()`** parses the key table out of the game file: `ModTextFileGetContent("data/scripts/debug/keycodes.lua")` with `line:match("(Key_)(.+) = (%d+)")`.
  - **`pending_input()`** loops over all codes and returns the first one for which `InputIsKeyJustDown(code)` is true.
  - **`ui_get_input(...)`** is a settings widget built from GuiText, GuiImageNinePiece, GuiGetPreviousWidgetInfo, GuiTooltip and GuiColorSetForNextWidget. Clicking it starts listening; right or middle click resets the key. A new key is saved with `ModSettingSetNextValue(setting_id, new_key, false)`.
  - **Setting definition:** `{ id = "rebind_ping", ui_name = "Ping button", value_default = "42", ui_fn = ui_get_input, is_waiting_for_input = false, scope = MOD_SETTING_SCOPE_RUNTIME }`.
- **Mod settings API** — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt), [example/settings.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/settings.lua):
  - **Functions:** `ModSettingGet(id)` ("'id' should normally be in the format 'mod_name.setting_id'. Cache the returned value in your lua context if possible"), `ModSettingSet(id, value)`, `ModSettingGetNextValue(id)`, `ModSettingSetNextValue(id, value, is_default)`.
  - **`settings.lua` structure:** it includes `dofile("data/scripts/lib/mod_settings.lua")` and defines `ModSettingsUpdate(init_scope)`, `ModSettingsGuiCount()` and `ModSettingsGui(gui, in_main_menu)`.
  - **Scopes:** `MOD_SETTING_SCOPE_NEW_GAME`, `MOD_SETTING_SCOPE_RUNTIME`, `MOD_SETTING_SCOPE_RUNTIME_RESTART`.
  - **Custom widgets:** `ui_fn` with the signature `(mod_id, gui, in_main_menu, im_id, setting)`.
- **Scripted control is possible:** EW's AI-controlled player copy ("notplayer") drives a player-like entity by writing `ControlsComponent` fields: `mAimingVector`, `mAimingVectorNormalized`, `mMousePosition`, `mButtonDownFire`, `mButtonDownFire2` and `mButtonDownRightClick` — [notplayer_ai.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/notplayer_ai/notplayer_ai.lua).

### Inferences
- **Block-key handler** (untested sketch, runs in `OnWorldPreUpdate`):
```lua
local block_key = tonumber(ModSettingGet("rounds.block_key") or "225") -- default Left Shift
local block_pad = 20 -- JOY_BUTTON_RIGHT_SHOULDER
if not GameIsInventoryOpen() and (InputIsKeyJustDown(block_key) or InputIsJoystickButtonJustDown(0, block_pad)) then
  try_block(player) -- checks cooldown (GameGetFrameNum), applies PROTECTION_ALL for N frames, deflects projectiles
end
```
- **Alternative: hook the kick.** `KickComponent.kick_entities` is "comma separated list of entities that are loaded when player kicks", so a block entity spawned on kick inherits the user's existing kick binding and gamepad support. A cheaper variant polls `ControlsComponent.mButtonDownKick`.
- **Guard against stray input.** The `Input*` functions ignore pause menus and text entry, so check `GameIsInventoryOpen()` and your own menu-open flags before acting.

### Gaps
- It is not documented whether `mButtonDown*` strictly reflects user rebinding; this is likely, since the engine fills it from its input mapping.
- No local source confirms the "mnee" community keybind library; it was not researched.

---

## 9. Round state, timers, persistence, randomness and determinism

### Takeaway
Round state is best kept in:
- **Lua variables** in the `init.lua` context, ticked from `OnWorldPreUpdate`/`OnWorldPostUpdate` (60 per second).
- **Globals:** `GlobalsSetValue`/`GlobalsGetValue` strings, stored in `WorldStateComponent.lua_globals`.
- **Run flags:** `GameAddFlagRun`.
- **Per-entity data:** `VariableStorageComponent`.

Time is measured with `GameGetFrameNum()`, `LuaComponent.execute_every_n_frame` and `SetTimeOut`. Randomness comes from `SetRandomSeed(x,y)` followed by `Random`/`Randomf`, or from the position-hashed `ProceduralRandom*`. The wand code reseeds from the frame number, so for multiplayer each client must derive the same seeds explicitly (Arena wraps `SetRandomSeed` for this).

### Cited Findings
- **State and timing API** — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt):
  - **Clock:** `GameGetFrameNum() -> int`, `GameGetRealWorldTimeSinceStarted() -> number`.
  - **Globals:** `GlobalsSetValue(key, value:string)`, `GlobalsGetValue(key, default_value="")`.
  - **Run flags:** `GameAddFlagRun(flag)`, `GameRemoveFlagRun(flag)`, `GameHasFlagRun(flag) -> bool`.
  - **Persistent flags:** `AddFlagPersistent(key) -> bool_is_new`, `RemoveFlagPersistent(key)`, `HasFlagPersistent(key) -> bool`.
  - **Deferred calls and callback context:** `SetTimeOut( time_to_execute:number, file_to_execute:string, function_to_call:string = nil )`, `GetUpdatedEntityID()`, `GetUpdatedComponentID()`.
  - **Randomness:**
    - `SetRandomSeed(x, y)`.
    - `Random(a, b)` ("If given 0 arguments, returns number between 0.0 and 1.0. If given 1 arguments, returns int between 0 and 'a'. If given 2 arguments returns int between 'a' and 'b'").
    - `Randomf(min, max)`, `RandomDistribution(min, max, mean, sharpness=1, baseline=0.005)`.
    - `ProceduralRandom(x, y, a, b)`, `ProceduralRandomf`, `ProceduralRandomi`.
    - `SetWorldSeed(new_seed)`, `GameIsModeFullyDeterministic() -> bool`.
- **Component storage** — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt):
  - **WorldStateComponent:** `lua_globals` (MAP_STRING_STRING), `flags` (VECTOR_STRING), `player_spawn_location`.
  - **VariableStorageComponent:** `name`, `value_string`, `value_int`, `value_bool`, `value_float`.
  - **LuaComponent:** `script_source_file`, `execute_on_added`, `execute_every_n_frame` ("1 = execute every frame ... -1 = execute only on add/remove/event"), `execute_times`, `remove_after_executed`, `enable_coroutines`, `call_init_function`, `vm_type` (SHARED_BY_MANY_COMPONENTS / ONE_PER_COMPONENT_INSTANCE / CREATE_NEW_EVERY_EXECUTION), `mPersistentValues`.
- **`init.lua` callbacks:**
  - The example mod documents `OnModPreInit`, `OnModInit`, `OnModPostInit`, `OnPlayerSpawned(player_entity)`, `OnWorldInitialized`, `OnWorldPreUpdate`, `OnWorldPostUpdate` and `OnMagicNumbersAndWorldSeedInitialized` ("this is the last point where the Mod* API is available. after this materials.xml will be loaded") — [example/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/init.lua).
  - EW also defines `OnPausedChanged(paused, is_wand_pickup)` and `OnPlayerDied(player_entity)` — [quant.ew/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/init.lua).
- **EW's host-driven PvP timer** — [pvp.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua):
  - The timer is initialised as `tmr = 60 * ctx.proxy_opt.time_in` frames, decremented once per frame, and broadcast to clients every 20 frames (`GameGetFrameNum() % 20 == 14`).
  - When it ends, clients receive `rpc.timer_ended`.
  - Progress is persisted with `GlobalsSetValue("ew_floor", tostring(pvp.floor))` and `GlobalsSetValue("ew_wins", ...)`.
  - Win checks run once a second (`GameGetFrameNum() % 60 == 32`).
- **EW spawn RNG:** each player gets a deterministic spawn chunk via `SetRandomSeed(tonumber(string.sub(ctx.my_id, 8, 12), 16), tonumber(string.sub(ctx.my_id, 12), 16))` — [pvp.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua).
- **Arena RNG sync and persistence:**
  - Inside `perk_get_spawn_order` and `perk_pickup`, Arena replaces `SetRandomSeed` with a wrapper calling `get_new_seed(x, y, GameHasFlagRun("perk_sync"))` to synchronise perk RNG — [Arena append/perk.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/append/perk.lua).
  - Its upgrade functions seed with `SetRandomSeed( entity_who_picked + x + GameGetFrameNum(), wand + y + GameGetFrameNum() )` — [upgrades.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/misc/upgrades.lua).
  - Its magic numbers set `WORLD_SEED="1"` — [Arena files/magic.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/magic.xml).
  - It adds `GameAddFlagRun("no_progress_flags_perk")`, `"no_progress_flags_action"` and `"no_progress_flags_animal"` in `OnMagicNumbersAndWorldSeedInitialized`, so it does not pollute the player's persistent progress — [Arena init.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/init.lua).
- **Vanilla shot RNG:** `draw_shot()` calls `SetRandomSeed( GameGetFrameNum(), GameGetFrameNum() )` — [mirror gun.lua](https://github.com/oshinop/noita-data/blob/main/scripts/gun/gun.lua).

### Inferences
- **Round flow as a frame-ticked state machine** (untested sketch, in init.lua):
```lua
local S = { phase = "warmup", t = 0, round = 0 }
function OnWorldPostUpdate()
  S.t = S.t + 1
  if S.phase == "countdown" and S.t >= 180 then S.phase = "live"; S.t = 0; GameAddFlagRun("rounds_live")
  elseif S.phase == "live" and alive_count() <= 1 then S.phase = "round_over"; S.t = 0; GameRemoveFlagRun("rounds_live")
  elseif S.phase == "round_over" and S.t >= 120 then S.phase = "pick"; S.t = 0; open_card_pick(S.round)
  elseif S.phase == "pick" and all_picked() then S.round = S.round + 1; reset_all(); S.phase = "countdown"; S.t = 0 end
  GlobalsSetValue("rounds_state", S.phase .. "|" .. S.round)   -- survives save/continue (lua_globals)
end
```
- **Seed card offers deterministically.** For example, `SetRandomSeed(match_seed + round * 7919, player_index * 104729)` before drawing offers; offers and results should ideally be decided by a host and broadcast.
- **Keep the RNG of player-visible spells out of the sync path.** Avoid letting random spells (RANDOM_SPELL, DRAW_RANDOM*) drive synchronised outcomes, and do not trust spread to be identical across clients.

### Gaps
- Whether `GlobalsSetValue` data survives "Save & Quit / Continue" is inferred from `WorldStateComponent.lua_globals`, not explicitly documented.
- The networking layers themselves (Steam lobbies in Noita Online, the EW proxy) are out of scope here.

---

## 10. Camera control and zoom

### Takeaway
The camera follows the player through `PlatformShooterPlayerComponent` (`center_camera_on_this_entity`, `move_camera_with_aim`). `GameSetCameraFree(true)` plus per-frame `GameSetCameraPos(x, y)` gives a scripted camera (spectating, fixed arena view).

Zoom is only possible through the init-time magic numbers `VIRTUAL_RESOLUTION_X/Y` (default 427×242), and changing them breaks shaders and fog of war unless the shaders are patched too. Noita Arena deliberately pins the defaults.

### Cited Findings
- **Camera API:** `GameGetCameraPos() -> x, y`, `GameSetCameraPos(x, y)`, `GameSetCameraFree(is_free:bool)`, `GameGetCameraBounds() -> x, y, w, h` ("may not be 100% pixel perfect"), `EntityLoadCameraBound(filename, x, y)` — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt).
- **PlatformShooterPlayerComponent camera fields:** `center_camera_on_this_entity`, `move_camera_with_aim`, `camera_max_distance_from_character`, `aiming_reticle_distance_from_character`, `mDesiredCameraPos`, `mSmoothedCameraPosition`, `mCameraRecoil` — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt).
- **EW camera handling** — [local_health.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/local_health/local_health.lua), [pvp.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua):
  - `set_camera_free(enable, entity)` sets `center_camera_on_this_entity = not enable` and `move_camera_with_aim = not enable` on the player's PlatformShooterPlayerComponent, otherwise falling back to `GameSetCameraFree(true)`.
  - Teleports set `mDesiredCameraPos` so the camera snaps instead of panning.
- **Arena camera handling:** spectating uses `GameSetCameraFree(true)` and `Unlock()` calls `GameSetCameraFree(false)` — [gameplay.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/gameplay.lua), [Arena helpers/player.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/helpers/player.lua).
- **Camera magic numbers (wiki):** `CAMERA_IS_FREE` (bool, 0), `CAMERA_POSITION_INTERPOLATION_SPEED` 3.52, `CAMERA_MOUSE_INTERPOLATION_SPEED` 0.25, `CAMERA_DISTANCE_INTERPOLATION_SPEED` 1.16, `CAMERA_NO_MOVE_BUFFER_NEAR_VIEWPORT_EDGE` 0.3, `CAMERA_RECOIL_AMOUNT` 1, `CAMERA_IS_UI_OPEN` (bool, 0), `MULTIPLAYER_CAMERA_SMOOTHING` 0.25, `MULTIPLAYER_CAMERA_MAX_SMOOTH_DISTANCE` 512 — [wiki Modding: Magic Numbers](https://noita.wiki.gg/wiki/Modding:_Magic_Numbers).
- **Resolution defaults:** `VIRTUAL_RESOLUTION_X="427"`, `VIRTUAL_RESOLUTION_Y="242"`, `VIRTUAL_RESOLUTION_OFFSET_X/Y="-1"`, `STREAMING_CHUNK_TARGET="12"` — [mirror magic_numbers.xml](https://github.com/oshinop/noita-data/blob/main/magic_numbers.xml). The official example mod demonstrates overriding them with `ModMagicNumbersFileAdd` and a `magic_numbers.xml` containing `VIRTUAL_RESOLUTION_X="427" VIRTUAL_RESOLUTION_Y="242"` — [example/files/magic_numbers.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/files/magic_numbers.xml).
- **Zoom mods:** "Camera Zoom" raises the virtual resolution by 20% and also edits the `post_final` and `post_glow` shaders. A similar mod, "ZOOM", changes only the resolution and "leads to issues with the fog of war" — [SMods catalogue (mirror of a Workshop page)](https://catalogue.smods.ru/archives/357982) (secondary source, seen via a search snippet).
- **Arena pins the resolution:** its magic numbers set `VIRTUAL_RESOLUTION_X="427" VIRTUAL_RESOLUTION_Y="242" VIRTUAL_RESOLUTION_OFFSET_X="-1" VIRTUAL_RESOLUTION_OFFSET_Y="-1"` with the comment "Overwriting virtual resolution as changes to this can break stuff." — [Arena files/magic.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/magic.xml).
- **CameraBoundComponent despawns distant entities:** "If enabled, kills this component if it's outside the camera distance", with `distance` 250, `max_count` 10 and `freeze_on_distance_kill` — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt).

### Inferences
- **Size arenas to the screen.** With a fixed 427×242 px view, arenas should fit roughly 400×230 world px if both players must always be on screen. Otherwise keep each client's camera on its own player, which is the natural choice for networked PvP.
- **Spectator camera:** `GameSetCameraFree(true)`, then each frame `GameSetCameraPos(target_x, target_y)`.
- **Treat a zoom-out as a high-risk optional feature.** It requires matching shader patches (`ModTextFileSetContent("data/shaders/post_final.frag", ...)`, a technique Arena also uses for its own shader tweaks) and may hit fog-of-war and streaming limits.

### Gaps
- There is no official zoom API and no documented maximum "safe" virtual resolution. The wiki's Magic Numbers page gives defaults only, with no caveats.

---

## 11. Suppressing normal progression; important magic numbers; game-mode mod setup

### Takeaway
Ship the mode as a **game-mode mod** (`mod.xml is_game_mode="1"` plus `ui_newgame_*` fields) with its own magic numbers file. Point `BIOME_MAP` at your own Lua map that fills the world with one empty biome, set `DESIGN_PLAYER_START_POS_X/Y`, turn autosave off and disable apparitions. Load arena geometry with `LoadPixelScene` or a biome `lua_script`, build walls from a custom ultra-durable material, and set `no_progress_flags_*`. Holy Mountains, Steve, Sampo/Kolmi, enemies and loot never generate. This is exactly how Noita Arena does it.

### Cited Findings
- **mod.xml game-mode fields** — [daily_practice/mod.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/daily_practice/mod.xml), [example/mod.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/example/mod.xml):
  - The fields are `is_game_mode="1"`, `ui_newgame_name`, `ui_newgame_description`, `ui_newgame_gfx_banner_bg`, `ui_newgame_gfx_banner_fg`.
  - The bundled docs say: "if 'is_game_mode="1"', the mod will be display in the new game menu as a game mode and activates when playing that game mode".
  - A 2021 note adds that game modes can set `game_mode_supports_save_slots="1"`.
  - `request_no_api_restrictions="1"` mods "don't work through Steam Workshop" — [READ_ME_FIRST.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/READ_ME_FIRST.txt).
  - Arena's mod.xml uses `is_game_mode="1"` with "Murder your friends in style." — [Arena mod.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/mod.xml).
- **Arena's magic numbers** (`files/magic.xml`):
  - `_DEBUG_DONT_SAVE_MAGIC_NUMBERS="1"`, `DESIGN_PLAYER_START_POS_X="0"`, `DESIGN_PLAYER_START_POS_Y="0"`, `BIOME_MAP="mods/evaisa.arena/files/scripts/world/map_arena.lua"`.
  - `DEBUG_FREE_CAMERA_SPEED="0"`, `STREAMING_AUTOSAVE_PERIOD_SECONDS="268435456"`, `DEBUG_ENABLE_AUTOSAVE="0"`, `APPARITION_MIN_BONES_REQUIRED="2000000000"`.
  - The VIRTUAL_RESOLUTION defaults (section 10) and `WORLD_SEED="1"`.
  — [Arena files/magic.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/magic.xml)
- **Arena's world definition:**
  - Its `BIOME_MAP` script is just `BiomeMapSetSize(100, 100)` followed by `BiomeMapSetPixel(x, y, 0xffebaaaa)` for every cell — [map_arena.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/world/map_arena.lua).
  - Each arena biome uses `<Topology name="_EMPTY_" lua_script="mods/evaisa.arena/content/arenas/original/arena.lua" has_rain="0" limit_background_image="1" ...>` — [arena biome.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/content/arenas/original/biome.xml).
  - In `OnMagicNumbersAndWorldSeedInitialized` it adds custom biomes to `data/biome/_biomes_all.xml` via `ModTextFileSetContent`, sets the `no_progress_flags_*` run flags and registers vegetation.
  - `OnPlayerSpawned(player)` immediately calls `EntityKill(player)`; the framework spawns its own player.
  — [Arena init.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/init.lua)
- **Arena's wall materials:** custom materials `rock_static_arena`, `rock_static_mountain` and `rock_static_mountain_drain` with `durability="120000"` and tags `[static],[alchemy],[solid],[earth]` — [Arena files/materials.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/materials.xml). The most durable vanilla statics only reach `durability="14"`: `templebrick_thick_static`, `templebrick_noedge_static`, `templebrick_diamond_static`, `templerock_static`, `rock_static_cursed` — [mirror materials.xml](https://github.com/oshinop/noita-data/blob/main/materials.xml). Custom materials are registered with `ModMaterialsFileAdd(filename)` — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt).
- **Official game-mode examples:**
  - Daily Practice's magic numbers set only `BIOME_MAP="mods/daily_practice/files/magic_numbers/biome_map_01.lua"` and `DESIGN_PLAYER_START_POS_X="160"` / `DESIGN_PLAYER_START_POS_Y="1324"`. Its biome-map Lua uses `BiomeMapSetSize`, `BiomeMapLoadImage` and `BiomeMapConvertPixelFromUintToInt` to rewrite Holy-Mountain pixels — [daily_practice magic_numbers_01.xml](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/daily_practice/files/magic_numbers/magic_numbers_01.xml), [daily_practice/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/daily_practice/init.lua).
  - Nightmare calls `BiomeSetValue( "data/biome/<name>.xml", "game_enemy_hp_scale", hp )` and `"game_enemy_attack_speed"` in `OnWorldInitialized` ("biome data is not saved, so we do these every time"), and loads `clean_entrance.png` pixel scenes once — [nightmare/init.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/nightmare/init.lua).
- **World-setup API** — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt):
  - `ModMagicNumbersFileAdd(filename)` ("Available only during mod initialization in init.lua").
  - The `BiomeMapSetSize`/`SetPixel`/`GetPixel`/`LoadImage` family ("available if BIOME_MAP in magic_numbers.xml points to a lua file, in the context of that file").
  - `BiomeMapLoad_KeepPlayer(filename, pixel_scenes="data/biome/_pixel_scenes.xml")`.
  - `LoadPixelScene( materials_filename, colors_filename, x, y, background_file, skip_biome_checks=false, skip_edge_textures=false, color_to_material_table={}, background_z_index=50, load_even_if_duplicate=false )`.
  - `SetPlayerSpawnLocation(x, y)`.
  - `GameSetFogOfWar(x, y, value)` and `GameGetFogOfWar`.
- **Vanilla magic-number defaults worth knowing** (from data `magic_numbers.xml`):
  - **World:** `BIOME_MAP="data/scripts/biome_map.lua"`, `DESIGN_PLAYER_START_POS_X="227"`, `DESIGN_PLAYER_START_POS_Y="-85"`, `NUM_ORBS_TOTAL="12"`.
  - **Gameplay:** `GAMEPLAY_LIVES_ENABLED="1"`, `BIOME_APPARITION_CHANCE="30"`, `APPARITION_MIN_BONES_REQUIRED="35"`, `DESIGN_DAY_CYCLE_SPEED="0.0015"`, `DESIGN_SPELL_VISUALIZER="1"`, `DESIGN_RANDOMIZE_TEMPLE_CONTENTS="0"`, `DESIGN_ENEMY_HEALTH_DROPS="0"`, `DESIGN_ITEMCHEST_DROPS_ACTIONS="0"`, `PLAYER_KICK_FORCE="50"`.
  - **Rendering and streaming:** `STREAMING_CHUNK_TARGET="12"`, the VIRTUAL_RESOLUTION values (section 10), `INTRO_WEATHER_FOG/RAIN="0.0"`.
  - **Damage feedback:** `DAMAGE_BLOOD_AMOUNT_MIN/MAX="20"/"40"`, `RAGDOLL_BLOOD_MULTIPLIER="2"`, `REPORT_DAMAGE_FONT/SCALE/TYPE`, `UI_LOW_HP_THRESHOLD="1.3333"`.
  — [mirror magic_numbers.xml](https://github.com/oshinop/noita-data/blob/main/magic_numbers.xml)
- **Engine-only magic numbers** listed on the wiki (about 404 keys) but absent from the data file:
  - **World:** `WORLD_SEED` (0).
  - **Streaming and saving:** `STREAMING_ENABLED` (1), `STREAMING_PERSISTENT_WORLD` (1), `STREAMING_AUTOSAVE_PERIOD_SECONDS` (180), `DEBUG_ENABLE_AUTOSAVE` (1), `_DEBUG_DONT_SAVE_MAGIC_NUMBERS` (0), `_DEBUG_DONT_LOAD_OTHER_MAGIC_NUMBERS` (0).
  - **Player start:** `DESIGN_PLAYER_START_TELEPORT_TO_GROUND` (1), `DESIGN_PLAYER_ALWAYS_TELEPORT_TO_GROUND` (0).
  - **Polymorph:** `DESIGN_POLYMORPH_PLAYER_POLYMORPH_ENABLED` (1), `DESIGN_POLYMORPH_CONTROLS_ENABLED` (1).
  - **Temples:** `DESIGN_TEMPLE_CHECK_FOR_LEAKS` (1).
  - **Wands:** `DESIGN_RELOAD_ALL_THE_TIME` (1).
  - **Debug:** `DEBUG_PLAYER_NEVER_DIES` (0), `DEBUG_F12_OPEN_FOG_OF_WAR` (1).
  - **Simulation:** `GRID_MAX_UPDATES_PER_FRAME` (128).
  — [wiki Modding: Magic Numbers](https://noita.wiki.gg/wiki/Modding:_Magic_Numbers)
- **Fog-of-war controls:**
  - WorldStateComponent has `open_fog_of_war_everywhere` (LensValue<bool>, "same as the trailer mode, open fog of war everywhere"); `FogOfWarRemoverComponent.radius` defaults to 140; `FogOfWarRadiusComponent.radius` defaults to 256 ("256 is the default player has") — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt).
  - EW instead loads a `REMOVE_FOG_OF_WAR` GameEffect (frames -1) for dark biomes — [pvp.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua).
- **Cleanup in EW's vanilla-world PvP:** `pvp.on_new_entity` kills any new entity with a `TeleportComponent` loaded from `data/entities/buildings/` (portals). Every 121 frames it kills perks, priced wands and spells, and `workshop` entities in Holy-Mountain chunks — [pvp.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua).

### Inferences
- **Minimal game-mode skeleton** (untested sketch):
```xml
<!-- mods/rounds/mod.xml -->
<Mod name="Noita Rounds" description="Round-based PvP" is_game_mode="1"
     ui_newgame_name="Noita Rounds" ui_newgame_description="Pick cards, win rounds"
     ui_newgame_gfx_banner_bg="mods/rounds/files/ui/banner_bg.png" ui_newgame_gfx_banner_fg="mods/rounds/files/ui/banner_fg.png"
     request_no_api_restrictions="0"/>
<!-- mods/rounds/files/magic_numbers.xml -->
<MagicNumbers BIOME_MAP="mods/rounds/files/biome_map.lua" DESIGN_PLAYER_START_POS_X="0" DESIGN_PLAYER_START_POS_Y="0"
  DEBUG_ENABLE_AUTOSAVE="0" STREAMING_AUTOSAVE_PERIOD_SECONDS="268435456" APPARITION_MIN_BONES_REQUIRED="2000000000"
  DESIGN_POLYMORPH_PLAYER_POLYMORPH_ENABLED="0" WORLD_SEED="1"/>
```
```lua
-- init.lua (file scope = mod init)
ModMagicNumbersFileAdd("mods/rounds/files/magic_numbers.xml")
ModMaterialsFileAdd("mods/rounds/files/materials.xml")   -- e.g. rounds_wall with very high durability
function OnMagicNumbersAndWorldSeedInitialized()
  GameAddFlagRun("no_progress_flags_perk"); GameAddFlagRun("no_progress_flags_action"); GameAddFlagRun("no_progress_flags_animal")
end
function OnWorldInitialized()
  if GlobalsGetValue("rounds_arena_loaded", "0") == "1" then return end
  GlobalsSetValue("rounds_arena_loaded", "1")
  LoadPixelScene("mods/rounds/files/arenas/a1_mat.png", "mods/rounds/files/arenas/a1_col.png", -200, -120, "", true, true)
end
```
- **Inactive magic numbers.** `DESIGN_POLYMORPH_PLAYER_POLYMORPH_ENABLED="0"` should stop player polymorphing (the wiki lists the key but not its behaviour). Debug keys such as `DEBUG_PLAYER_NEVER_DIES` may only work in dev builds.
- **Safety net:** even with an empty world, periodically kill stray creatures (e.g. entities with an AnimalAIComponent) and portals created by spells or perks.

### Gaps
- The biome-XML attributes that control enemy and item spawning were not researched; the `_EMPTY_` topology plus a custom BIOME_MAP sidesteps them.
- The exact effect of `GAMEPLAY_LIVES_ENABLED` is undocumented.

---

## 12. PvP edge cases and how existing PvP mods handle them

### Takeaway
**Noita Arena**, a dedicated arena PvP mode on Evaisa's "Noita Online" Steam-lobby framework, handles balance with these measures:
- **Spell removals:** deletes SUMMON_EGG, DESTRUCTION and CESSATION by default.
- **Spell rewrite:** makes BLOOD_MAGIC non-lethal.
- **Swapper:** special-cases the swapper projectile.
- **Damage cap:** limits each hit to 25% of max HP (configurable).
- **Perk removals:** strips 28 PvE or broken perks.
- **Perk rewrites:** rewrites SAVING_GRACE, RESPAWN, GLASS_CANNON, VAMPIRISM, UNLIMITED_SPELLS, SHIELD, ALWAYS_CAST and others.
- **Blacklists:** exposes lobby blacklists as run flags `perk_blacklist_<ID>` / `spell_blacklist_<ID>`.
- **Walls:** builds them from a 120000-durability material.
- **Herds:** puts players in custom hostile herds.

**Entangled Worlds' PvP** is a different shape: a Holy-Mountain race across vanilla biomes. Its techniques for polymorph, homing, invulnerability after teleports and unsticking are still reusable.

### Cited Findings
- **Arena spell patch** — [action_fix.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/append/action_fix.lua):
  - `remove_list = { SUMMON_EGG, DESTRUCTION, CESSATION }`; POLYMORPH_FIELD, CHAOS_POLYMORPH_FIELD and MASS_POLYMORPH are commented out, so they stay enabled.
  - `replace_list.BLOOD_MAGIC` reimplements the spell so HP never drops below 0.04 and costs nothing when the "Immortal" flag is set.
  - The patch iterates `actions` backwards with `table.remove`.
- **Arena perk patch** — [perk_fix.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/append/perk_fix.lua):
  - **Removed perks (28):** PEACE_WITH_GODS, ATTRACT_ITEMS, NO_WAND_EDITING, GOLD_IS_FOREVER, EXPLODING_GOLD, EXTRA_MONEY_TRICK_KILL, TRICK_BLOOD_MONEY, EXPLODING_CORPSES, INVISIBILITY, GLOBAL_GORE, REMOVE_FOG_OF_WAR, WORM_ATTRACTOR, RADAR_ENEMY, FOOD_CLOCK, IRON_STOMACH, WAND_RADAR, ITEM_RADAR, MOON_RADAR, MAP, REVENGE_RATS, PLAGUE_RATS, VOMIT_RATS, MOLD, WORM_SMALLER_HOLES, HOMUNCULUS, GENOME_MORE_HATRED, GENOME_MORE_LOVE, DEATH_GHOST.
  - **Rewritten perks:** ADVENTURER, GLASS_CANNON, VAMPIRISM, UNLIMITED_SPELLS (now a run flag `arena_unlimited_spells`), LUKKI_MINION, MEGA_BEAM_STONE, SHIELD, LEGGY_FEET, EXTRA_MONEY, SAVING_GRACE (now just `GameAddFlagRun("saving_grace")`), LEVITATION_TRAIL, RESPAWN (increments the `RESPAWN_COUNT` global), CONTACT_DAMAGE, ALWAYS_CAST.
  - **Re-application fix:** a `reapply_fix_list` covers EXTRA_PERK, PERKS_LOTTERY, EXTRA_SHOP_ITEM and HEARTS_MORE_EXTRA_HP.
  - **Lobby blacklist:** uses the flag pattern `spell_blacklist_<ID>`.
- **Arena damage rules** — [kill_check.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/misc/kill_check.lua):
  - Swapper (`data/entities/projectiles/deck/swapper.xml`, matched through the projectile's VariableStorageComponent `projectile_file`) gets `damage = 0` plus a networked swap.
  - Per-hit damage cap with default `damage_cap` 0.25.
  - Team friendly-fire filter.
  - Out-of-zone and damage-floor flags zero out i-frames.
  - A "smash mode" with growing knockback.
- **Arena herds:** `genomes:add("pvp", 0, 0, 0, {})`, `genomes:add("pvp_client", ...)` and `genomes:add("dummy", ...)` — [Arena init.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/init.lua). Vanilla players all share `herd_id="player"` — [mirror player_base.xml](https://github.com/oshinop/noita-data/blob/main/entities/player_base.xml).
- **Arena walls** use a durability of 120000 versus the vanilla maximum of 14 (section 11) — [Arena files/materials.xml](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/materials.xml), [mirror materials.xml](https://github.com/oshinop/noita-data/blob/main/materials.xml).
- **Terrain-destruction controls:** ProjectileComponent `ground_penetration_max_durability_to_destroy` ("if 0, will not penetrate into materials with durability greater than this") and explosions configured through `config_explosion` (ConfigExplosion) decide what a projectile can destroy — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt).
- **Polymorph:**
  - API: `PolymorphTableAddEntity`, `PolymorphTableRemoveEntity`, `PolymorphTableGet(rare)`, `PolymorphTableSet({xml}, rare)` — [lua_api_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/lua_api_documentation.txt).
  - The `PROTECTION_POLYMORPH` effect exists in vanilla data — [data.wak (read-only grep)](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/data/data.wak).
  - The magic number `DESIGN_POLYMORPH_PLAYER_POLYMORPH_ENABLED` (bool, 1) — [wiki Modding: Magic Numbers](https://noita.wiki.gg/wiki/Modding:_Magic_Numbers).
  - EW restores a polymorphed player from `GameEffectComponent.mSerializedData` of the POLYMORPH / POLYMORPH_RANDOM / POLYMORPH_UNSTABLE / POLYMORPH_CESSATION effects — [local_health.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/local_health/local_health.lua).
- **Teleportation:** the player carries the tag `teleportable` — [mirror player.xml](https://github.com/oshinop/noita-data/blob/main/entities/player.xml). GameEffectComponent docs mention the tag `teleportable_NOT` ("When charmed, will try to enable teleporting (tag:teleportable_NOT)") — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt).
- **Flight:** the player has `fly_time_max="3.0"`, recharging at 0.4 in the air and 6 on the ground — [mirror player_base.xml](https://github.com/oshinop/noita-data/blob/main/entities/player_base.xml). The PERMANENT_FLYING perk is commented out in current data — [mirror perk_list.lua](https://github.com/oshinop/noita-data/blob/main/scripts/perks/perk_list.lua).
- **EW's homing and safety handling:** it disables non-`ew_peer` homing near a reviving player, gives 300 frames of `PROTECTION_ALL` after a biome teleport, and carves a pixel scene to unstick players — [local_health.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/local_health/local_health.lua), [pvp.lua](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/mods/quant.ew/files/system/pvp/pvp.lua).
- **Active spell IDs that matter for a blacklist** (all present in current data) — [mirror gun_actions.lua](https://github.com/oshinop/noita-data/blob/main/scripts/gun/gun_actions.lua):
  - **Seas and clouds:** SEA_LAVA, SEA_ALCOHOL, SEA_OIL, SEA_WATER, SEA_SWAMP, SEA_ACID, SEA_ACID_GAS, SEA_MIMIC; CLOUD_WATER, CLOUD_OIL, CLOUD_BLOOD, CLOUD_ACID, CLOUD_THUNDER.
  - **Material circles:** CIRCLE_FIRE, CIRCLE_ACID, CIRCLE_OIL, CIRCLE_WATER.
  - **Holes:** BLACK_HOLE, BLACK_HOLE_DEATH_TRIGGER, BLACK_HOLE_BIG, BLACK_HOLE_GIGA, WHITE_HOLE, WHITE_HOLE_BIG, WHITE_HOLE_GIGA.
  - **Giant explosives:** NUKE, NUKE_GIGA, BOMB_HOLY, BOMB_HOLY_GIGA.
  - **All-of-type spells:** ALL_NUKES, ALL_DISCS, ALL_ROCKETS, ALL_DEATHCROSSES, ALL_BLACKHOLES, ALL_ACID, ALL_SPELLS.
  - **Rains and world-wide spells:** METEOR_RAIN, WORM_RAIN, DESTRUCTION, MASS_POLYMORPH, CESSATION.
  - **Polymorph and other fields:** POLYMORPH_FIELD, CHAOS_POLYMORPH_FIELD, TELEPORTATION_FIELD, BERSERK_FIELD.
  - **Teleport projectiles and casts:** TELEPORT_PROJECTILE, TELEPORT_PROJECTILE_SHORT, TELEPORT_PROJECTILE_STATIC, TELEPORT_PROJECTILE_CLOSER, SWAPPER_PROJECTILE, TELEPORT_CAST, SUPER_TELEPORT_CAST, LONG_DISTANCE_CAST.
  - **Summons and portals:** SUMMON_EGG, SUMMON_HOLLOW_EGG, SUMMON_WANDGHOST, SUMMON_PORTAL, TENTACLE_PORTAL, SWARM_FLY, SWARM_FIREBUG, SWARM_WASP, FRIEND_FLY.
  - **Healing:** HEAL_BULLET, REGENERATION_FIELD.
  - **Copy, scaling and random:** DIVIDE_2/3/4/10, DUPLICATE, ALPHA, GAMMA, TAU, OMEGA, MU, PHI, SIGMA, ZETA, RANDOM_SPELL, RANDOM_PROJECTILE, RANDOM_MODIFIER, RANDOM_STATIC_PROJECTILE, DRAW_RANDOM, DRAW_RANDOM_X3, DRAW_3_RANDOM, RESET.
  - **Diggers:** DIGGER, POWERDIGGER, LUMINOUS_DRILL, LASER_LUMINOUS_DRILL, CHAINSAW.
  - **Cost and power conversion:** MONEY_MAGIC, BLOOD_MAGIC, BLOOD_TO_POWER, SPELLS_TO_POWER, ESSENCE_TO_POWER, DAMAGE_FOREVER.

### Inferences
- **Proposed blacklist tiers.** This is my own proposal; the categories are standard Noita PvP pain points.
  - **Hard-ban (lag, arena destruction or instant wins):** SEA_*, CLOUD_*, CIRCLE_*, BLACK_HOLE_BIG/GIGA, WHITE_HOLE_BIG/GIGA, NUKE_GIGA, BOMB_HOLY_GIGA, ALL_*, METEOR_RAIN, WORM_RAIN, DESTRUCTION, MASS_POLYMORPH, CESSATION, SUMMON_EGG/HOLLOW_EGG, SUMMON_WANDGHOST, SUMMON_PORTAL, TENTACLE_PORTAL, DIVIDE_10, OMEGA.
  - **Ban for fairness (escape, healing or reset):** TELEPORT_*, SWAPPER_PROJECTILE, TELEPORT_CAST, SUPER_TELEPORT_CAST, HEAL_BULLET, REGENERATION_FIELD, POLYMORPH_FIELD, CHAOS_POLYMORPH_FIELD.
  - **Ban for determinism:** RANDOM_*, DRAW_RANDOM*.
  - **Ban for scaling exploits:** the remaining Greek-letter spells, plus DAMAGE_FOREVER and SPELLS_TO_POWER.
- **Arena walls:** a custom very-high-durability static material makes digging spells irrelevant; vanilla durability-14 temple bricks are not enough by that standard.
- **Best for a ROUNDS clone: don't give players free spell access at all.** The fixed gun plus card-granted modifiers makes most blacklisting unnecessary. Still remove dangerous entries from `actions` (as Arena does) in case perks such as ALWAYS_CAST or Arena-style "random perk" cards pull random spells.
- **Perks to avoid as cards** (engine-level or PvE-oriented): vanilla SAVING_GRACE/RESPAWN (reimplement them like Arena), TELEPORTITIS, TELEPORTITIS_DODGE, GENOME_*, the rat, worm, radar and gold perks, PEACE_WITH_GODS, INVISIBILITY (opponent visibility), REMOVE_FOG_OF_WAR, ANGRY_GHOST/HUNGRY_GHOST/DEATH_GHOST, HOMUNCULUS, LUKKI_MINION, CORDYCEPS/FUNGAL_DISEASE, and the projectile-deflection perks unless they are deliberately balanced as "block upgrades".
- **Infinite flight:** cap `fly_time_max` in cards and avoid perks or effects like LEVITATION, ANGRY_LEVITATION and HOVER_BOOST, or add an arena ceiling of indestructible material.
- **Teleport immunity:** removing the `teleportable` tag or adding `teleportable_NOT` likely blocks teleport effects on players. This is unverified.

### Gaps
- No spell or perk blacklist was found in EW's `pvp.lua`. EW's PvP is a biome race, not an arena, so its PvP balance lists (if any) live elsewhere or do not exist.
- The Arena lobby UI that sets `spell_blacklist_*` and `perk_blacklist_*` was not read, so its default lists beyond the code above are unknown.

---

## 13. Proposed mapping of ~22 ROUNDS-like upgrade cards onto concrete Noita mechanisms

### Takeaway
Most ROUNDS-style cards map onto four Noita hooks:
- **Projectile cards:** `ShotEffectComponent` extra modifiers (stackable, no wand slots used) or always-cast spells through `AddGunActionPermanent`.
- **Gun and character stats:** direct component edits (`gun_config`/`gunaction_config`, DamageModelComponent, CharacterPlatformingComponent).
- **Defensive and status cards:** GameEffects.
- **Lifesteal, block and similar:** custom Lua in `damage_received` / `damage_about_to_be_received` / `script_shot`.

All numbers below are internal units (×25 for displayed HP; frames at 60 per second). The mapping is a design proposal (inference) built on the cited mechanisms from sections 1–8.

### Cited Findings
- **Source mechanisms and their numbers** are cited in sections 4–6: the spell `c.*` deltas (DAMAGE +0.4, HEAVY_SHOT +1.75, BOUNCE +10, EXPLOSIVE_PROJECTILE +15 radius, SCATTER_3, BUCKSHOT, HOMING, PIERCING_SHOT, ELECTRIC_CHARGE, ARC_ELECTRIC, POISON_TRAIL, FREEZE, SPEED, KNOCKBACK, RECHARGE, SPREAD_REDUCE, AREA_DAMAGE) — [mirror gun_actions.lua](https://github.com/oshinop/noita-data/blob/main/scripts/gun/gun_actions.lua).
- **Extra modifiers** (bounce, explosive_projectile, lower_spread, fast_projectiles, extra_knockback, game_effect_freeze, projectile_poison_trail, critical_plus_small, powerful_shot) — [mirror gun_extra_modifiers.lua](https://github.com/oshinop/noita-data/blob/main/scripts/gun/gun_extra_modifiers.lua).
- **Perks:** GLASS_CANNON, EXTRA_HP, SHIELD, PROJECTILE_REPULSION, PROJECTILE_EATER_SECTOR, ELECTRICITY, MOVEMENT_FASTER, PROTECTION_EXPLOSION, FASTER_WANDS, VAMPIRISM — [mirror perk_list.lua](https://github.com/oshinop/noita-data/blob/main/scripts/perks/perk_list.lua).
- **EnergyShieldComponent fields** `radius` (16), `damage_multiplier` (1.5), `max_energy`, `energy_required_to_shield`, `recharge_speed`, `sector_degrees` ("if less than 180 we only provide partial cover to the current direction of the entity") and `energy` — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt). The vanilla `shield.xml` is `<Entity tags="energy_shield">` with `InheritTransformComponent use_root_parent="1"` and `EnergyShieldComponent recharge_speed="0.22" radius="10.0"` (tagged `enabled_in_hand`) — [mirror shield.xml](https://github.com/oshinop/noita-data/blob/main/entities/misc/perks/shield.xml).
- **KickComponent** has `kick_entities` ("comma separated list of entities that are loaded when player kicks"), `kick_radius`, `kick_damage`, `kick_knockback` and `can_kick` — [component_documentation.txt](file:///C:/Program%20Files%20%28x86%29/Steam/steamapps/common/Noita/tools_modding/component_documentation.txt).
- **Arena's equivalent "upgrade cards"** cover cast delay, reload time, spread, multicast, slots, always-cast, unshuffle, mana, health and random perk — [upgrades.lua](https://github.com/EvaisaDev/noita-arena/blob/main/evaisa.arena/files/scripts/gamemode/misc/upgrades.lua).

### Inferences
**Card table (proposal):**

| # | Card (ROUNDS-like) | Effect | Noita mechanism |
|---|---|---|---|
| 1 | Big Damage | +dmg, slower fire | Custom extra_modifier `{c.damage_projectile_add += 0.4 (= +10); c.fire_rate_wait += 8}` via ShotEffectComponent, or `AddGunActionPermanent(wand,"DAMAGE")` (+0.4, +5 frames) |
| 2 | Heavy Rounds | big dmg, slow bullets | Always-cast `HEAVY_SHOT` (+1.75 = +43.75 dmg, speed ×0.3, +10 frames) |
| 3 | Quick Reload | faster reload | `gun_config.reload_time *= 0.7` (`ComponentObjectSetValue2`), or always-cast `RECHARGE` (−10 cast delay, −20 reload) |
| 4 | Rapid Fire | +fire rate, −dmg | `gunaction_config.fire_rate_wait -= 4` plus a modifier with `c.damage_projectile_add -= 0.08` |
| 5 | Bouncy | ricochets | Vanilla perk `BOUNCE` (extra_modifier `bounce`: +3 bounces, +60 lifetime); stacks via more ShotEffectComponents; or `script_shot` setting `bounce_always`/`bounce_at_any_angle`/`bounce_energy=0.9` (bounce_enemy.lua pattern) |
| 6 | Homing | seeking bullets | `script_shot` adding a `HomingComponent{target_tag=<opponent tag>, homing_targeting_coeff=130, homing_velocity_multiplier=0.86}` (homing.xml values); vanilla HOMING spell or perk targets `homing_target`, so retarget it for players |
| 7 | Explosive | AoE on hit | extra_modifier `explosive_projectile` (+15 radius, +0.4 expl, +0.2 proj, +40 frames, ×0.75 speed); raise players' explosion multiplier from 0.35 to 1.0, or the card is weak; ProjectileComponent `explosion_dont_damage_shooter` |
| 8 | Buckshot | multi-pellet spread | Always-cast `SCATTER_3` (draws 3, +20 spread) or replace the base spell with `BUCKSHOT` (3 pellets, +14 spread, +8 frames); a +spread penalty via extra_modifier `high_spread` |
| 9 | Precision | −spread, +dmg | Vanilla perk `LOWER_SPREAD` (modifier `lower_spread`: −25 spread, +0.5 proj dmg, +2 frames) or `SPREAD_REDUCE` (−60) |
| 10 | Lifesteal | heal on hit | Custom: the victim's `damage_received(dmg, msg, who, ...)` heals `who` by 0.3×dmg via its DamageModelComponent (local) or a network message. Vanilla VAMPIRISM is blood-drinking healing (`HEALING_BLOOD`), not lifesteal |
| 11 | Tank | +HP, slower | `max_hp += 1.0` (+25 HP) and heal; `run_velocity`/`velocity_max_x` ×0.9 (CharacterPlatformingComponent) |
| 12 | Extra HP | ×1.5 max HP | `perk_pickup(0, p, "EXTRA_HP", false, false, true)` (`max_hp` ×1.5, respects `max_hp_cap`) |
| 13 | Glass Cannon | ×dmg, 50 HP cap | Vanilla `GLASS_CANNON` (game_effect `DAMAGE_MULTIPLIER`; `max_hp = max_hp_cap = 2.0`) |
| 14 | Speedy | +move speed | `GetGameEffectLoadTo(p,"MOVEMENT_FASTER",true)` with frames −1 (×1.5 via magic number), or scale `run_velocity`/`velocity_max_x` directly |
| 15 | Big Bullets | larger hit area | `script_shot`: SpriteComponent `has_special_scale` + `special_scale_x/y = 2`; add AreaDamageComponent (AREA_DAMAGE's `area_damage.xml`) for real reach (projectiles have no hitbox) |
| 16 | Poison | DoT on hit | Always-cast `POISON_TRAIL` (`effect_apply_poison.xml` + poison trail) or a modifier appending `data/entities/misc/effect_apply_poison.xml` to `c.game_effect_entities` |
| 17 | Chain Lightning | arcs to targets | Always-cast `ELECTRIC_CHARGE` (`lightning_count` +1, +0.1 elec) or `ARC_ELECTRIC` (`arc_electric.xml`); counter-card `PROTECTION_ELECTRICITY` |
| 18 | Cold Bullets | slow or freeze | extra_modifier `game_effect_freeze` (`effect_frozen.xml`) or always-cast `FREEZE` (+0.2 ice); weaker variant: a custom effect XML with `MOVEMENT_SLOWER` in `c.game_effect_entities` |
| 19 | Fast Bullets | +velocity | Vanilla perk `FAST_PROJECTILES` (×1.75) or `SPEED` (×2.5, capped at 20) |
| 20 | Piercing | goes through players | `script_shot` setting ProjectileComponent `penetrate_entities=true` ("damages each entity only once"); vanilla `PIERCING_SHOT` also sets friendly_fire=true |
| 21 | Knockback | shove | Vanilla perk `EXTRA_KNOCKBACK` (+6, stackable) or `KNOCKBACK` (+5); the `knockback_force` formula uses projectile velocity and mass |
| 22 | Crit | chance for ×dmg | extra_modifier `critical_plus_small` (+40) or `CRITICAL_HIT` (+15); requires the opponents' `critical_damage_resistance=0` (vanilla player = 1) |
| 23 | Block (base ability) | short invulnerability + projectile clear on key | Key press (section 8) → `PROTECTION_ALL` for ~15 frames (or `damage_about_to_be_received` returning 0 while a flag is set) + `EntityGetInRadiusWithTag(x,y,24,"projectile")` → kill or reverse `VelocityComponent.mVelocity`; cooldown via `GameGetFrameNum()` |
| 24 | Block: Bubble | passive shield | Child entity like vanilla SHIELD (`EnergyShieldComponent radius 10+`, `recharge_speed`) or a directional one via `sector_degrees < 180` |
| 25 | Block: Repel / Eat | deflect or absorb bullets around you | Vanilla perks `PROJECTILE_REPULSION` (note: ×1.26 projectile damage taken) or `PROJECTILE_EATER_SECTOR`, scoped to the block window by enabling/disabling the child entity |
| 26 | Phoenix / Second Life | survive one lethal hit per round | Arena-style: on `is_fatal` in `damage_received` and a remaining charge, set `hp = damage + 0.04` and add `PROTECTION_ALL` for 60 frames |
| 27 | Barrage | +multicast | `gun_config.actions_per_round += 1` plus always-cast `BURST_2` |

**Implementation notes:**
- **Track owned cards** on the player in a VariableStorageComponent (e.g. `name="rounds_cards"`, `value_string="DAMAGE,BOUNCE,..."`), so the full loadout can be rebuilt deterministically after a respawn or reload.
- **Tag every card-granted component** (`_tags="rounds_card"`) so cards can be removed or re-applied cleanly between matches.
- **Balance against vanilla player defaults:** explosion multiplier 0.35, critical resistance 1, 100 HP, 3.0 s of flight.

### Gaps
- None of the card numbers have been playtested; values are starting points derived from vanilla spell deltas.
- ROUNDS card semantics themselves were not researched here (outside this scope); the names above are generic "ROUNDS-like" labels.
