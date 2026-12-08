# Perk catalog (generated)

Generated 2026-12-07 by `tools/data/build_catalogs.py` from `perk_list.lua` + `tools/data/perk_rules.json`.

- Perks parsed: **106**; offered: **54**; off by default: **3**; banned: **46**; excluded (not in vanilla pool): **3**.
- The host can switch any perk in or out of the draft in the pool editor (Perks tab); these are the defaults.

## Offered

| ID | Name | Stackable | Flags |
|---|---|---|---|
| `ANGRY_LEVITATION` | Rage-fueled Levitation | no | review |
| `ATTACK_FOOT` | Lukki Mutation | yes |  |
| `BLEED_GAS` | Gas Blood | no |  |
| `BLEED_OIL` | Oil Blood | no |  |
| `BLEED_SLIME` | Slime Blood | yes |  |
| `BOUNCE` | Bouncing Spells | no |  |
| `CONTACT_DAMAGE` | Contact Damage | no | review |
| `CRITICAL_HIT` | Critical Hit + | yes | review |
| `DISSOLVE_POWDERS` | Dissolve Powders | no |  |
| `DUPLICATE_PROJECTILE` | Projectile duplication | yes | review |
| `ELECTRICITY` | Electricity | no |  |
| `EXTRA_HP` | Extra Health (One-off) | yes |  |
| `EXTRA_KNOCKBACK` | Extra Knockback on Spells | yes |  |
| `EXTRA_MANA` | High Mana, Low Capacity (One-off) | yes |  |
| `EXTRA_SLOTS` | Extra Wand Capacity (One-off) | yes |  |
| `FASTER_LEVITATION` | Faster Levitation | yes | review |
| `FASTER_WANDS` | Faster Wands (One-off) | yes |  |
| `FAST_PROJECTILES` | Faster Projectiles | no |  |
| `FIRE_GAS` | Gas fire | no | review |
| `FREEZE_FIELD` | Freeze Field | no | review |
| `HOVER_BOOST` | Strong Levitation | yes | review |
| `LASER_AIM` | Pinpointer | yes | review |
| `LEVITATION_TRAIL` | Levitation Trail | yes | review |
| `LOWER_SPREAD` | Concentrated Spells | yes |  |
| `LOW_HP_DAMAGE_BOOST` | Living on the Edge | yes |  |
| `LOW_RECOIL` | Low Recoil | no |  |
| `MANA_FROM_KILLS` | Kills to mana | no | review |
| `MOVEMENT_FASTER` | Faster Movement | yes |  |
| `NO_MORE_KNOCKBACK` | No More Knockback | no |  |
| `NO_MORE_SHUFFLE` | No More Shuffle | no |  |
| `ORBIT` | Phasing | yes | review |
| `PERSONAL_LASER` | Personal Plasma Beam | yes | review |
| `PROJECTILE_EATER_SECTOR` | Projectile Eater | no | review |
| `PROJECTILE_HOMING_SHOOTER` | Boomerang Spells | no |  |
| `PROJECTILE_REPULSION` | Projectile Repulsion Field | yes | review |
| `PROJECTILE_REPULSION_SECTOR` | Projectile Repulsion Sector | yes | review |
| `PROJECTILE_SLOW_FIELD` | Projectile Slower | yes |  |
| `PROTECTION_ELECTRICITY` | Electricity Immunity | no |  |
| `PROTECTION_EXPLOSION` | Explosion Immunity | no |  |
| `PROTECTION_FIRE` | Fire Immunity | no |  |
| `PROTECTION_MELEE` | Melee Immunity | no |  |
| `PROTECTION_RADIOACTIVITY` | Toxic Immunity | no |  |
| `REPELLING_CAPE` | Repelling Cape | yes |  |
| `REVENGE_BULLET` | Revenge bullets | yes | review |
| `REVENGE_EXPLOSION` | Revenge Explosion | yes | review |
| `REVENGE_TENTACLE` | Revenge Tentacle | yes | review |
| `RISKY_CRITICAL` | Close Call | yes | review |
| `SHIELD` | Permanent Shield | yes | review |
| `STAINLESS_ARMOUR` | Stainless Armour | yes |  |
| `STRONG_KICK` | Never Skip Leg Day | yes |  |
| `TELEKINESIS` | Telekinetic Kick | no | review |
| `UNLIMITED_SPELLS` | Unlimited Spells | no | review |
| `VAMPIRISM` | Vampirism | no | review |
| `WAND_EXPERIMENTER` | Wand Experimenter | yes | review |

## Off by default (switch on in the pool editor)

| ID | Name | Reason |
|---|---|---|
| `BREATH_UNDERWATER` | Breathless | out of the default draft pool (user 2026-12-07): the mod's own water perk (Child of the Deep) replaces it - switch it on in the pool editor |
| `GLASS_CANNON` | Glass Cannon | out of the default draft pool (user 2026-12-06) - switch it on in the pool editor |
| `PROJECTILE_HOMING` | Homing Shots | out of the default draft pool (user 2026-12-06: every cast homing) - switch it on in the pool editor |

## Banned

| ID | Name | Reason |
|---|---|---|
| `ABILITY_ACTIONS_MATERIALIZED` | Bombs Materialized | odd interaction with spell handling (verify first) |
| `ADVENTURER` | Healthy Exploration | PvE exploration perk |
| `ALWAYS_CAST` | Always Cast (One-off) | can roll banned spells (patch to use the draft pool first) |
| `ANGRY_GHOST` | Angry ghost | companion (entity sync risk) |
| `ATTRACT_ITEMS` | Attract Gold | PvE/economy |
| `CORDYCEPS` | Cordyceps | fungal spread |
| `DEATH_GHOST` | Mournful Spirit | companion (entity sync risk) |
| `EDIT_WANDS_EVERYWHERE` | Tinker With Wands Everywhere | every player can edit wands anywhere already (0.3.19, Mod Settings > Match & fights > Wand editing) |
| `EXPLODING_CORPSES` | Exploding Corpses | PvE only |
| `EXPLODING_GOLD` | Exploding Gold | no economy |
| `EXTRA_MONEY` | Greed | no economy |
| `EXTRA_MONEY_TRICK_KILL` | Trick Greed | no economy |
| `EXTRA_PERK` | Extra Perk | breaks fixed pick counts |
| `EXTRA_SHOP_ITEM` | Extra Item In Holy Mountain | no shop |
| `FOOD_CLOCK` | Eat Your Vegetables | PvE only |
| `FUNGAL_DISEASE` | Fungal Disease | fungal spread |
| `GAMBLE` | Gamble (One-off) | can roll banned perks (patch first) |
| `GENOME_MORE_HATRED` | More Hatred | PvE only |
| `GENOME_MORE_LOVE` | More Love | PvE only |
| `GLOBAL_GORE` | More Blood | cosmetic |
| `GOLD_IS_FOREVER` | Gold Is Forever | no economy |
| `HEARTS_MORE_EXTRA_HP` | Stronger Hearts | no heart pickups |
| `HOMUNCULUS` | Homunculus | companion (entity sync risk) |
| `HUNGRY_GHOST` | Hungry Ghost | companion (entity sync risk) |
| `INVISIBILITY` | Invisibility | unfair in PvP |
| `IRON_STOMACH` | Iron Stomach | PvE only |
| `ITEM_RADAR` | Item Radar | PvE only |
| `LUKKI_MINION` | Lukki Minion | companion (entity sync risk) |
| `MEGA_BEAM_STONE` | Summon Sädekivi (One-off) | spawns an item |
| `MOLD` | Fungal Colony | PvE only |
| `NO_WAND_EDITING` | No Wand Tinkering | takes away wand editing, which every player has at all times (0.3.19) |
| `PEACE_WITH_GODS` | Peace with Gods | PvE only |
| `PERKS_LOTTERY` | Perk Lottery | breaks fixed pick counts |
| `PLAGUE_RATS` | Plague Rats | creature summons (entity sync risk) |
| `RADAR_ENEMY` | Enemy Radar | PvE only |
| `REMOVE_FOG_OF_WAR` | All-Seeing Eye | visibility is handled by the mode |
| `RESPAWN` | Extra Life (One-off) | conflicts with the mode's death handling (re-implement first) |
| `REVENGE_RATS` | Revenge Rats | creature summons (entity sync risk) |
| `SAVING_GRACE` | Saving Grace | conflicts with the mode's death handling (re-implement first) |
| `TELEPORTITIS` | Teleportitis | random teleports |
| `TELEPORTITIS_DODGE` | Teleportitis Dodge | random teleports |
| `TRICK_BLOOD_MONEY` | Trick Blood Money | no economy |
| `VOMIT_RATS` | Spontaneous Generation | creature summons (entity sync risk) |
| `WAND_RADAR` | Wand Radar | PvE only |
| `WORM_ATTRACTOR` | Worm Attractor | PvE only |
| `WORM_SMALLER_HOLES` | Feared by Worms | PvE only |

## Excluded

| ID | Name | Reason |
|---|---|---|
| `LEGGY_FEET` | Leggy Mutation | not in vanilla default perk pool |
| `MAP` | Spatial Awareness | not in vanilla default perk pool |
| `MOON_RADAR` | Moon Radar | not in vanilla default perk pool |
