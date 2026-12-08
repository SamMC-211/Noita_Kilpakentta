# Spell catalog (generated)

Generated 2026-12-07 by `tools/data/build_catalogs.py` from the installed game's `gun_actions.lua` and the rules in `tools/data/spell_rules.json`. Edit the rules, not this file.

- Spells parsed: **422**; offered in drafts: **330**; banned: **64**; excluded (useless here): **28**.
- *Tiers* are vanilla spawn levels (0 = earliest, 6 = deepest; 10 = special). *Uses* = vanilla limited charges (refilled every fight by default). *auto* = category picked by rule, not by hand. *review* = allowed, but watch it in playtests.

| Category | Offered | of which review | auto-classified |
|---|---|---|---|
| Damage (`damage`) | 63 | 7 | 60 |
| Digging (`digging`) | 12 | 4 | 0 |
| Spell modifiers (`modifier`) | 131 | 23 | 131 |
| Triggers & multicasts (`combo`) | 39 | 1 | 39 |
| Healing / Movement / Defence (`support`) | 25 | 8 | 2 |
| Interactables & consumables (`world`) | 60 | 8 | 16 |

## Damage (`damage`) - 63 spells

Projectiles whose main job is hurting the opponent.

| ID | Name | Type | Tiers | Uses | Flags |
|---|---|---|---|---|---|
| `BOUNCY_ORB` | Energy sphere | projectile | 0,2,4 |  | auto |
| `BUBBLESHOT` | Bubble spark | projectile | 0,1,2,3 |  | auto |
| `BUCKSHOT` | Triplicate bolt | projectile | 0,1,2,3,4 |  | auto |
| `CHAIN_BOLT` | Chain bolt | projectile | 0,4,5,6 |  | auto |
| `DISC_BULLET` | Disc projectile | projectile | 0,2,4 |  | auto |
| `DISC_BULLET_BIG` | Giga disc projectile | projectile | 0,2,4 |  | review, auto |
| `EXPLOSION` | Explosion | static_projectile | 0,2,4,5 |  | auto |
| `FIREBALL` | Fireball | projectile | 0,3,4,6 | 15 | auto |
| `FIRE_BLAST` | Explosion of brimstone | static_projectile | 0,1,3,5 |  | auto |
| `GRENADE` | Firebolt | projectile | 0,1,2,3,4 | 25 | auto |
| `GRENADE_ANTI` | Odd Firebolt | projectile | 0,1,2,3,4,5 | 25 | auto |
| `GRENADE_LARGE` | Dropper bolt | projectile | 0,1,2,3,4,5 | 35 | auto |
| `LIGHT_BULLET` | Spark bolt | projectile | 0,1,2 |  | auto |
| `POLLEN` | Pollen | projectile | 0,1,3,4 |  | auto |
| `PURPLE_EXPLOSION_FIELD` | Glittering field | static_projectile | 0,1,2,4,5,6 | 20 |  |
| `RUBBER_BALL` | Bouncing burst | projectile | 0,1,6 |  | auto |
| `SLIMEBALL` | Slimeball | projectile | 0,3,4 |  | auto |
| `SPITTER` | Spitter bolt | projectile | 0,1,2,3 |  | auto |
| `ACIDSHOT` | Acid ball | projectile | 1,2,3,4 | 20 | auto |
| `AIR_BULLET` | Burst of air | projectile | 1,2 |  | auto |
| `ALCOHOL_BLAST` | Explosion of spirits | static_projectile | 1,2,4,6 |  | auto |
| `ARROW` | Arrow | projectile | 1,2,4,5 |  | auto |
| `BALL_LIGHTNING` | Ball Lightning | projectile | 1,2,4,5 |  | auto |
| `BULLET` | Magic arrow | projectile | 1,2,3,4,5 |  | auto |
| `CURSED_ORB` | Cursed sphere | projectile | 1,2,3 |  | auto |
| `DEATH_CROSS` | Death cross | projectile | 1,2,3,4,5,6 |  | auto |
| `ELECTROCUTION_FIELD` | Circle of thunder | static_projectile | 1,3,5,6 | 15 |  |
| `FIREBOMB` | Firebomb | projectile | 1,2,3 |  | auto |
| `GRENADE_TIER_2` | Large firebolt | projectile | 1,2,3,4,5 | 20 | auto |
| `GRENADE_TIER_3` | Giant firebolt | projectile | 1,2,3,4,5 | 20 | auto |
| `HEAVY_BULLET` | Magic bolt | projectile | 1,2,3,4,5,6 |  | auto |
| `HOOK` | Hookbolt | projectile | 1,2,3,4,5 |  | auto |
| `LANCE` | Glowing lance | projectile | 1,2,5,6 |  | auto |
| `LASER` | Concentrated light | projectile | 1,2,4 |  | auto |
| `LASER_EMITTER` | Plasma beam | projectile | 1,2,3,4 |  | auto |
| `LASER_EMITTER_FOUR` | Plasma Beam Cross | projectile | 1,2,3,4,5 |  | review, auto |
| `LIGHTNING` | Lightning bolt | projectile | 1,2,5,6 |  | auto |
| `MISSILE` | Summon missile | projectile | 1,2,3,5 | 20 | auto |
| `POISON_BLAST` | Explosion of poison | static_projectile | 1,2,4,6 |  | auto |
| `ROCKET` | Magic missile | projectile | 1,2,3,4,5 | 10 | auto |
| `SLOW_BULLET` | Energy orb | projectile | 1,2,3,4 |  | auto |
| `SPORE_POD` | Prickly Spore Pod | projectile | 1,2,3,4,5 |  | auto |
| `THUNDER_BLAST` | Explosion of thunder | static_projectile | 1,3,5,6,10 |  | auto |
| `ANTIHEAL` | Deadly heal | projectile | 2,3,4,5 | 20 |  |
| `DEATH_CROSS_BIG` | Giga death cross | projectile | 2,3,4,5,6,10 | 8 | review, auto |
| `EXPANDING_ORB` | Expanding Sphere | projectile | 2,3,4,5,6 |  | auto |
| `EXPLOSION_LIGHT` | Magical Explosion | static_projectile | 2,3,5,6 |  | auto |
| `FLAMETHROWER` | Flamethrower | projectile | 2,3,4,6 | 60 | review, auto |
| `FREEZING_GAZE` | Freezing gaze | projectile | 2,3,4 | 20 | auto |
| `GLUE_SHOT` | Glue Ball | projectile | 2,3,4,5 |  | auto |
| `ICEBALL` | Iceball | projectile | 2,3,4,6 | 15 | auto |
| `INFESTATION` | Infestation | projectile | 2,3,4 |  | review, auto |
| `ROCKET_TIER_2` | Large magic missile | projectile | 2,3,4,5,6 | 8 | auto |
| `ROCKET_TIER_3` | Giant magic missile | projectile | 2,3,4,5,6 | 6 | auto |
| `SPITTER_TIER_2` | Large spitter bolt | projectile | 2,3,4,5 |  | auto |
| `DARKFLAME` | Path of dark flame | projectile | 3,5,6 | 60 | review, auto |
| `GLOWING_BOLT` | Pinpoint of light | projectile | 3,4,5,10 |  | auto |
| `LANCE_HOLY` | Holy Lance | projectile | 3,5,6 |  | auto |
| `MEGALASER` | Intense concentrated light | projectile | 3,4,5,6,10 |  | review, auto |
| `SPITTER_TIER_3` | Giant spitter bolt | projectile | 3,4,5,6 |  | auto |
| `TENTACLE` | Summon Tentacle | projectile | 3,4,5,6 |  | auto |
| `METEOR` | Meteor | projectile | 4,5,6,10 | 10 | auto |
| `SPIRAL_SHOT` | Spiral shot | projectile | 4,5,6 | 15 | auto |

## Digging (`digging`) - 12 spells

Spells that cut, drill or eat terrain.

| ID | Name | Type | Tiers | Uses | Flags |
|---|---|---|---|---|---|
| `BLACK_HOLE` | Black hole | projectile | 0,2,4,5 | 3 | review |
| `CHAINSAW` | Chainsaw | projectile | 0,2 |  |  |
| `LASER_EMITTER_CUTTER` | Plasma Cutter | projectile | 0,1,2,3,4 |  |  |
| `LASER_LUMINOUS_DRILL` | Luminous drill with timer | projectile | 0,2,6,10 |  |  |
| `LUMINOUS_DRILL` | Luminous drill | projectile | 0,2,10 |  |  |
| `DIGGER` | Digging bolt | projectile | 1,2 |  |  |
| `MATTER_EATER` | Matter eater | modifier | 1,2,4,5,10 | 10 | review |
| `BLACK_HOLE_DEATH_TRIGGER` | Black Hole with Death Trigger | projectile | 2,4,5,6 | 3 | review |
| `BOUNCE_HOLE` | Vacuum bounce | modifier | 2,4,6,10 | 20 | review |
| `CLIPPING_SHOT` | Drilling shot | modifier | 2,3,4,5,6 |  |  |
| `POWERDIGGER` | Digging blast | projectile | 2,3,4 |  |  |
| `STATIC_TO_SAND` | Ground to sand | modifier | 2,3,4,10 | 8 |  |

## Spell modifiers (`modifier`) - 131 spells

Modifiers and other casting tricks (triggers and multicasts have their own column).

| ID | Name | Type | Tiers | Uses | Flags |
|---|---|---|---|---|---|
| `BOUNCE_SMALL_EXPLOSION` | Sparkly bounce | modifier | 0,1,2 |  | auto |
| `HEAVY_SPREAD` | Heavy spread | modifier | 0,1,2,4,5,6 |  | auto |
| `LIGHT` | Light | modifier | 0,1,2,3,4 |  | auto |
| `ORBIT_FIREBALLS` | Fireball Orbit | modifier | 0,1,2,4,5 |  | auto |
| `ANTI_HOMING` | Anti Homing | modifier | 1,2,3,4,5,6 |  | auto |
| `ARC_FIRE` | Fire Arc | modifier | 1,2,3,4,5 |  | auto |
| `BLOODLUST` | Bloodlust | modifier | 1,3,4,5,6 |  | auto |
| `BOUNCE_LIGHTNING` | Lightning bounce | modifier | 1,3,5 |  | auto |
| `BOUNCE_SPARK` | Bubbly bounce | modifier | 1,2,3,4 |  | auto |
| `CHAOTIC_ARC` | Chaotic path | modifier | 1,3,5 |  | auto |
| `CLUSTERMOD` | Clusterbolt | modifier | 1,2,3 |  | auto |
| `CRITICAL_HIT` | Critical Plus | modifier | 1,2,3,4,5 |  | auto |
| `CURSE_WITHER_ELECTRICITY` | Weakening Curse - Electricity | modifier | 1,4,5,6,10 |  | auto |
| `DAMAGE` | Damage Plus | modifier | 1,2,3,4,5 |  | auto |
| `ELECTRIC_CHARGE` | Electric charge | modifier | 1,2,4,5 |  | auto |
| `FIREBALL_RAY` | Fireball thrower | modifier | 1,2,4,5 | 16 | auto |
| `FIREBALL_RAY_ENEMY` | Personal fireball thrower | modifier | 1,2,4,5 | 20 | auto |
| `FLOATING_ARC` | Floating arc | modifier | 1,3,5 |  | auto |
| `FLY_DOWNWARDS` | Fly downwards | modifier | 1,3,5 |  | auto |
| `FREEZE` | Freeze charge | modifier | 1,3,4,5 |  | auto |
| `GRAVITY_FIELD_ENEMY` | Personal gravity field | modifier | 1,2,4,5 | 20 | auto |
| `HITFX_BURNING_CRITICAL_HIT` | Critical on burning | modifier | 1,3,4,5 |  | auto |
| `HITFX_CRITICAL_BLOOD` | Critical on bloody enemies | modifier | 1,3,4,5 |  | auto |
| `HITFX_CRITICAL_OIL` | Critical on oiled enemies | modifier | 1,3,4,5 |  | auto |
| `HITFX_CRITICAL_WATER` | Critical on wet (water) enemies | modifier | 1,3,4,5 |  | auto |
| `HITFX_EXPLOSION_ALCOHOL` | Explosion on drunk enemies | modifier | 1,3,4,5 |  | auto |
| `HITFX_EXPLOSION_ALCOHOL_GIGA` | Giant explosion on drunk enemies | modifier | 1,3,4,5 | 20 | auto |
| `HITFX_EXPLOSION_SLIME` | Explosion on slimy enemies | modifier | 1,3,4,5 |  | auto |
| `HITFX_EXPLOSION_SLIME_GIGA` | Giant explosion on slimy enemies | modifier | 1,3,4,5 | 20 | auto |
| `HITFX_TOXIC_CHARM` | Charm on toxic sludge | modifier | 1,3,4,5 |  | auto |
| `HOMING` | Homing | modifier | 1,2,3,4,5,6 |  | review, auto |
| `HOMING_ACCELERATING` | Accelerative Homing | modifier | 1,2,3,4 |  | review, auto |
| `HOMING_SHORT` | Short-range Homing | modifier | 1,2,3,4,5,6 |  | review, auto |
| `HOMING_WAND` | Wand Homing | modifier | 1,2,4,5,6,10 |  | auto |
| `HORIZONTAL_ARC` | Horizontal path | modifier | 1,3,5 |  | auto |
| `I_SHOT` | Iplicate Spell | utility | 1,2,3 | 30 | auto |
| `LASER_EMITTER_RAY` | Plasma Beam Thrower | modifier | 1,2,3,4,5 | 16 | auto |
| `LIGHTNING_RAY` | Lightning thrower | modifier | 1,2,3,4,5 | 16 | auto |
| `LIGHTNING_RAY_ENEMY` | Personal lightning caster | modifier | 1,2,3,4,5 | 20 | auto |
| `LINE_ARC` | Linear arc | modifier | 1,3,5 |  | auto |
| `MANA_REDUCE` | Add mana | modifier | 1,2,3,4,5,6 |  | auto |
| `ORBIT_DISCS` | Sawblade Orbit | modifier | 1,2,4,5 |  | auto |
| `ORBIT_LASERS` | Plasma Beam Orbit | modifier | 1,2,4,5,10 |  | auto |
| `ORBIT_SHOT` | Orbiting Arc | modifier | 1,2,3,4 |  | auto |
| `PINGPONG_PATH` | Ping-pong path | modifier | 1,3,5 |  | auto |
| `QUAD_SHOT` | Quplicate Spell | utility | 1,2,4 | 20 | auto |
| `RECHARGE` | Reduce recharge time | modifier | 1,2,3,4,5,6 |  | auto |
| `ROCKET_DOWNWARDS` | Downwards bolt bundle | modifier | 1,2,3,4 |  | auto |
| `SPEED` | Speed Up | modifier | 1,2,3 |  | auto |
| `SPIRALING_SHOT` | Spiral Arc | modifier | 1,2,3,4 |  | auto |
| `SPREAD_REDUCE` | Reduce spread | modifier | 1,2,3,4,5,6 |  | auto |
| `TENTACLE_RAY` | Tentacler | modifier | 1,2,3,4,5 | 16 | auto |
| `TENTACLE_RAY_ENEMY` | Personal tentacler | modifier | 1,2,3,4,5 | 20 | auto |
| `Y_SHOT` | Yplicate Spell | utility | 1,2,3 | 30 | auto |
| `ACCELERATING_SHOT` | Accelerating shot | modifier | 2,3,4 |  | auto |
| `ARC_ELECTRIC` | Electric Arc | modifier | 2,3,4,5,6 |  | auto |
| `AREA_DAMAGE` | Damage field | modifier | 2,3,4,5,6 |  | auto |
| `AUTOAIM` | Auto-Aim | modifier | 2,3,4,5,6 |  | review, auto |
| `AVOIDING_ARC` | Avoiding arc | modifier | 2,4,6 |  | auto |
| `BOUNCE` | Bounce | modifier | 2,3,4,6 |  | auto |
| `BOUNCE_EXPLOSION` | Explosive bounce | modifier | 2,3,4,5 |  | auto |
| `CASTER_CAST` | Inner spell | utility | 2,4,5,6,10 |  | auto |
| `CHAIN_SHOT` | Chain Spell | modifier | 2,4,5 |  | auto |
| `CURSE` | Venomous Curse | modifier | 2,3,5,10 |  | review, auto |
| `CURSE_WITHER_EXPLOSION` | Weakening Curse - Explosives | modifier | 2,3,4,5,10 |  | auto |
| `DECELERATING_SHOT` | Decelerating shot | modifier | 2,3,4 |  | auto |
| `EXPLOSION_REMOVE` | Remove Explosion | modifier | 2,4,5,6 |  | auto |
| `EXPLOSION_TINY` | Concentrated Explosion | modifier | 2,4,5,6 |  | auto |
| `EXPLOSIVE_PROJECTILE` | Explosive projectile | modifier | 2,3,4 |  | auto |
| `FIREBALL_RAY_LINE` | Two-way fireball thrower | modifier | 2,3,4,5,6 | 20 | auto |
| `FLY_UPWARDS` | Fly upwards | modifier | 2,4,6 |  | auto |
| `GRAVITY` | Gravity | modifier | 2,3,4,5,6 |  | auto |
| `GRAVITY_ANTI` | Anti-gravity | modifier | 2,3,4,5,6 |  | auto |
| `HEAVY_SHOT` | Heavy Shot | modifier | 2,3,4 |  | auto |
| `HITFX_PETRIFY` | Petrify | modifier | 2,3,5,6 |  | review, auto |
| `HOMING_AREA` | Projectile Area Teleport | modifier | 2,3,4,5,6 |  | auto |
| `HOMING_CURSOR` | Aiming Arc | modifier | 2,3,4,5,6 |  | auto |
| `HOMING_ROTATE` | Rotate towards foes | modifier | 2,3,4,5,6 |  | review, auto |
| `HOMING_SHOOTER` | Boomerang | modifier | 2,3,4,6 |  | auto |
| `LARPA_CHAOS` | Chaos larpa | modifier | 2,3,4,5,10 |  | review, auto |
| `LARPA_DEATH` | Larpa Explosion | modifier | 2,3,4,5,10 | 30 | review, auto |
| `LARPA_DOWNWARDS` | Downwards larpa | modifier | 2,3,4,5,10 |  | review, auto |
| `LARPA_UPWARDS` | Upwards larpa | modifier | 2,3,4,5,10 |  | review, auto |
| `LASER_EMITTER_WIDER` | Plasma Beam Enhancer | modifier | 2,3,4 |  | auto |
| `LIGHT_SHOT` | Light shot | modifier | 2,3,4 |  | auto |
| `NOLLA` | Nolla | modifier | 2,4,5,6,10 |  | auto |
| `PHASING_ARC` | Phasing Arc | modifier | 2,3,4,5 |  | auto |
| `PIERCING_SHOT` | Piercing shot | modifier | 2,3,4,5,6 |  | auto |
| `QUANTUM_SPLIT` | Quantum Split | modifier | 2,3,4,5,6 |  | auto |
| `RECOIL` | Recoil | modifier | 2,4 |  | auto |
| `REMOVE_BOUNCE` | Remove Bounce | modifier | 2,3,4,5 |  | auto |
| `ROCKET_OCTAGON` | Octagonal bolt bundle | modifier | 2,3,4 |  | auto |
| `SINEWAVE` | Slithering path | modifier | 2,4,6 |  | auto |
| `SPELLS_TO_POWER` | Spells to Power | modifier | 2,3,4,5,6,10 |  | auto |
| `TRUE_ORBIT` | True Orbit | modifier | 2,3,4 |  | auto |
| `T_SHOT` | Tiplicate Spell | utility | 2,3,5 | 25 | auto |
| `W_SHOT` | Wuplicate Spell | utility | 2,3,5,6 | 20 | auto |
| `ZETA` | Zeta | other | 2,5,10 |  | review, auto |
| `BOUNCE_LASER` | Concentrated light bounce | modifier | 3,4,5 |  | auto |
| `BOUNCE_LASER_EMITTER` | Plasma Beam Bounce | modifier | 3,4,5 |  | auto |
| `CURSE_WITHER_MELEE` | Weakening Curse - Melee | modifier | 3,4,5,6,10 |  | auto |
| `CURSE_WITHER_PROJECTILE` | Weakening Curse - Projectiles | modifier | 3,4,5,6,10 |  | auto |
| `DAMAGE_RANDOM` | Random damage | modifier | 3,4,5 |  | auto |
| `DIVIDE_2` | Divide by 2 | other | 3,5,6,10 |  | review, auto |
| `FIZZLE` | Fizzle | modifier | 3,4,5 |  | auto |
| `HEXA_SHOT` | Heplicate Spell | utility | 3,4,5,6,10 | 20 | auto |
| `KNOCKBACK` | Knockback | modifier | 3,5 |  | auto |
| `LARPA_CHAOS_2` | Copy trail | modifier | 3,5,10 |  | review, auto |
| `LIFETIME` | Increase lifetime | modifier | 3,4,5,6,10 |  | auto |
| `LIFETIME_DOWN` | Reduce lifetime | modifier | 3,4,5,6,10 |  | auto |
| `ORBIT_LARPA` | Orbit Larpa | modifier | 3,4,6,10 |  | auto |
| `PENTA_SHOT` | Peplicate Spell | utility | 3,4,5,6,10 | 20 | auto |
| `RANDOM_EXPLOSION` | Chaos magic | modifier | 3,5,6 | 30 | auto |
| `RECOIL_DAMPER` | Recoil Damper | modifier | 3,6 |  | auto |
| `SLOW_BUT_STEADY` | Slow But Steady | modifier | 3,4,5,6,10 |  | auto |
| `ZERO_DAMAGE` | Null shot | modifier | 3,4,5,10 |  | auto |
| `BOUNCE_LARPA` | Larpa Bounce | modifier | 4,5,6 |  | auto |
| `DIVIDE_3` | Divide by 3 | other | 4,5,6,10 |  | review, auto |
| `SIGMA` | Sigma | other | 4,5,10 |  | review, auto |
| `ALPHA` | Alpha | other | 5,6,10 |  | review, auto |
| `DIVIDE_4` | Divide by 4 | other | 5,6,10 |  | review, auto |
| `DUPLICATE` | Spell duplication | other | 5,6,10 |  | review, auto |
| `GAMMA` | Gamma | other | 5,6,10 |  | review, auto |
| `MU` | Mu | other | 5,6,10 |  | review, auto |
| `PHI` | Phi | other | 5,6,10 |  | review, auto |
| `TAU` | Tau | other | 5,6,10 |  | review, auto |
| `IF_ELSE` | Requirement - Otherwise | other | 10 |  | auto |
| `IF_END` | Requirement - Endpoint | other | 10 |  | auto |
| `IF_HALF` | Requirement - Every Other | other | 10 |  | auto |
| `IF_HP` | Requirement - Low Health | other | 10 |  | auto |
| `IF_PROJECTILE` | Requirement - Projectile Spells | other | 10 |  | auto |

## Triggers & multicasts (`combo`) - 39 spells

Spells with a trigger, timer or expiration trigger, Add trigger / timer / expiration trigger, long-distance and teleporting casts, and every multicast and formation.

| ID | Name | Type | Tiers | Uses | Flags |
|---|---|---|---|---|---|
| `BOUNCY_ORB_TIMER` | Energy sphere with timer | projectile | 0,2,4 |  | auto |
| `BURST_2` | Double spell | draw_many | 0,1,2,3,4,5,6 |  | auto |
| `DELAYED_SPELL` | Delayed spellcast | static_projectile | 0,1,2,4,5,6 |  | auto |
| `GRENADE_TRIGGER` | Firebolt with trigger | projectile | 0,1,2,3,4,5 | 25 | auto |
| `LIGHT_BULLET_TRIGGER` | Spark bolt with trigger | projectile | 0,1,2,3 |  | auto |
| `LONG_DISTANCE_CAST` | Long-distance cast | utility | 0,1,2,4,5,6 |  | auto |
| `SCATTER_2` | Double scatter spell | draw_many | 0,1,2 |  | auto |
| `SCATTER_3` | Triple scatter spell | draw_many | 0,1,2,3 |  | auto |
| `SPITTER_TIMER` | Spitter bolt with timer | projectile | 0,1,2,3 |  | auto |
| `Y_SHAPE` | Formation - bifurcated | draw_many | 0,1,2,3 |  | auto |
| `BUBBLESHOT_TRIGGER` | Bubble spark with trigger | projectile | 1,2,3 |  | auto |
| `BULLET_TRIGGER` | Magic arrow with trigger | projectile | 1,2,3,4,5 |  | auto |
| `BURST_3` | Triple spell | draw_many | 1,2,3,4,5,6 |  | auto |
| `CIRCLE_SHAPE` | Formation - hexagon | draw_many | 1,2,3,4,5,6 |  | auto |
| `I_SHAPE` | Formation - behind your back | draw_many | 1,2,3 |  | auto |
| `LIGHT_BULLET_TIMER` | Spark bolt with timer | projectile | 1,2,3 |  | auto |
| `PENTAGRAM_SHAPE` | Formation - pentagon | draw_many | 1,2,3,4,5 |  | auto |
| `SCATTER_4` | Quadruple scatter spell | draw_many | 1,2,3,4,5,6 |  | auto |
| `SLOW_BULLET_TIMER` | Energy orb with a timer | projectile | 1,2,3,4,5,6 |  | auto |
| `SLOW_BULLET_TRIGGER` | Energy orb with a trigger | projectile | 1,2,3,4,5 |  | auto |
| `TELEPORT_CAST` | Teleporting cast | utility | 1,2,4,5,6 |  | auto |
| `T_SHAPE` | Formation - above and below | draw_many | 1,2,3,4 |  | auto |
| `BULLET_TIMER` | Magic arrow with timer | projectile | 2,3,4,5,6 |  | auto |
| `BURST_4` | Quadruple spell | draw_many | 2,3,4,5,6 |  | auto |
| `HEAVY_BULLET_TIMER` | Magic bolt with timer | projectile | 2,3,4,5,6 |  | auto |
| `HEAVY_BULLET_TRIGGER` | Magic bolt with trigger | projectile | 2,3,4,5,6 |  | auto |
| `LIGHT_BULLET_TRIGGER_2` | Spark bolt with double trigger | projectile | 2,3,5,6,10 |  | auto |
| `MINE_DEATH_TRIGGER` | Unstable crystal with trigger | projectile | 2,6 | 15 | auto |
| `PIPE_BOMB_DEATH_TRIGGER` | Dormant crystal with trigger | projectile | 2,3,4,5 | 20 | auto |
| `SPITTER_TIER_2_TIMER` | Large spitter bolt with timer | projectile | 2,3,4,5 |  | auto |
| `SUPER_TELEPORT_CAST` | Warp cast | utility | 2,4,5,6 |  | auto |
| `W_SHAPE` | Formation - trifurcated | draw_many | 2,3,4,5,6 |  | auto |
| `ADD_DEATH_TRIGGER` | Add expiration trigger | other | 3,4,5,10 |  | auto |
| `ADD_TIMER` | Add timer | other | 3,4,5,10 |  | auto |
| `ADD_TRIGGER` | Add trigger | other | 3,4,5,10 |  | auto |
| `TENTACLE_TIMER` | Summon Tentacle with timer | projectile | 3,4,5,6 |  | auto |
| `SPITTER_TIER_3_TIMER` | Giant spitter bolt with timer | projectile | 4,5,6 |  | auto |
| `BURST_8` | Octuple spell | draw_many | 5,6,10 |  | auto |
| `BURST_X` | Myriad Spell | draw_many | 5,6,10 | 30 | review, auto |

## Healing / Movement / Defence (`support`) - 25 spells

Heals, shields, barriers, teleports and other utility.

| ID | Name | Type | Tiers | Uses | Flags |
|---|---|---|---|---|---|
| `ENERGY_SHIELD_SECTOR` | Energy shield sector | passive | 0,1,2,3,4,5 |  | auto |
| `FREEZE_FIELD` | Circle of stillness | static_projectile | 0,2,4,5 | 15 |  |
| `TELEPORT_PROJECTILE` | Teleport bolt | projectile | 0,1,2,4,5,6 |  | review |
| `TELEPORT_PROJECTILE_CLOSER` | Homebringer Teleport Bolt | projectile | 0,1,2,4,5,6 |  | review |
| `TELEPORT_PROJECTILE_SHORT` | Small Teleport Bolt | projectile | 0,1,2,4,5,6 |  | review |
| `TELEPORT_PROJECTILE_STATIC` | Return | projectile | 0,1,2,4,5,6 |  | review |
| `TEMPORARY_PLATFORM` | Summon Platform | utility | 0,1,2,4,5 | 20 |  |
| `TEMPORARY_WALL` | Summon Wall | utility | 0,1,2,4,5 | 20 |  |
| `WALL_HORIZONTAL` | Horizontal barrier | static_projectile | 0,1,2,4,5 |  |  |
| `WALL_SQUARE` | Square barrier | static_projectile | 0,1,2,4,5,6 | 20 |  |
| `WALL_VERTICAL` | Vertical barrier | static_projectile | 0,1,2,4,5 |  |  |
| `ENERGY_SHIELD` | Energy shield | passive | 1,2,3,4,5,6 |  | auto |
| `LEVITATION_FIELD` | Circle of buoyancy | static_projectile | 1,2,3,4 | 15 |  |
| `REGENERATION_FIELD` | Circle of vigour | static_projectile | 1,2,3,4 | 2 | review |
| `BERSERK_FIELD` | Circle of fervour | static_projectile | 2,3,4 | 15 | review |
| `BIG_MAGIC_SHIELD` | Big magic guard | projectile | 2,4,5,6,10 |  |  |
| `ENERGY_SHIELD_SHOT` | Projectile energy shield | modifier | 2,3,4,5,6 |  |  |
| `HEAL_BULLET` | Healing bolt | projectile | 2,3,4 | 20 | review |
| `MAGIC_SHIELD` | Magic guard | projectile | 2,4,5,6 |  |  |
| `PROJECTILE_GRAVITY_FIELD` | Projectile gravity field | static_projectile | 2,5,6 | 6 |  |
| `PROJECTILE_TRANSMUTATION_FIELD` | Projectile transmutation field | static_projectile | 2,3,4,5,6 | 6 |  |
| `SHIELD_FIELD` | Circle of shielding | static_projectile | 2,3,4,5,6 | 10 |  |
| `VACUUM_ENTITIES` | Vacuum Field | static_projectile | 2,3,5,6 | 20 | review |
| `PROJECTILE_THUNDER_FIELD` | Projectile thunder field | static_projectile | 3,4,5,6 | 6 |  |
| `RESET` | Wand Refresh | utility | 10 |  |  |

## Interactables & consumables (`world`) - 60 spells

Trails, rain, liquids, material spells and limited-use throwables (bombs, rocks...).

| ID | Name | Type | Tiers | Uses | Flags |
|---|---|---|---|---|---|
| `BOMB` | Bomb | projectile | 0,1,2,3,4,5,6 | 3 |  |
| `BURN_TRAIL` | Burning trail | modifier | 0,1,2 |  |  |
| `CLOUD_ACID` | Acid cloud | static_projectile | 0,1,2,3,4,5 | 8 | review |
| `CLOUD_BLOOD` | Blood cloud | static_projectile | 0,1,2,3,4,5 | 3 |  |
| `CLOUD_OIL` | Oil cloud | static_projectile | 0,1,2,3,4,5 | 15 |  |
| `CLOUD_THUNDER` | Thundercloud | static_projectile | 0,1,2,3,4,5 | 5 |  |
| `CLOUD_WATER` | Rain cloud | static_projectile | 0,1,2,3,4,5 | 10 |  |
| `DYNAMITE` | Dynamite | projectile | 0,1,2,3,4 | 16 |  |
| `FIRE_TRAIL` | Fire trail | modifier | 0,1,2,3,4 |  |  |
| `GLITTER_BOMB` | Glitter bomb | projectile | 0,1,2,3,4 | 16 |  |
| `SUMMON_ROCK` | Rock | projectile | 0,1,2,3,4,5,6 | 3 |  |
| `WHITE_HOLE` | White hole | projectile | 0,2,4,6,10 | 3 |  |
| `ACID_TRAIL` | Acid trail | modifier | 1,2,3,4,5 |  | review |
| `ARC_GUNPOWDER` | Gunpowder Arc | modifier | 1,2,3,4,5 |  |  |
| `ARC_POISON` | Poison Arc | modifier | 1,2,3,4,5 |  |  |
| `CIRCLE_ACID` | Circle of acid | material | 1,2,3,4 | 4 | review, auto |
| `CIRCLE_FIRE` | Circle of fire | material | 1,2,3,4 | 15 | review, auto |
| `CIRCLE_OIL` | Circle of oil | material | 1,2,3,4 | 15 | review, auto |
| `CIRCLE_WATER` | Circle of water | material | 1,2,3,4 | 15 | review, auto |
| `CRUMBLING_EARTH_PROJECTILE` | Earthquake shot | modifier | 1,2,3,4,5 | 15 |  |
| `FIREWORK` | Fireworks! | projectile | 1,2,3,4,5,6 | 25 |  |
| `MATERIAL_BLOOD` | Blood | material | 1,2,3,4,5 | 250 | auto |
| `MATERIAL_OIL` | Oil | material | 1,2,3,4,5 |  | auto |
| `MATERIAL_WATER` | Water | material | 1,2,3,4,5 |  | auto |
| `MINE` | Unstable crystal | projectile | 1,3,4,6 | 15 |  |
| `MIST_ALCOHOL` | mist of spirits | projectile | 1,2,3,4 |  |  |
| `MIST_BLOOD` | Blood mist | projectile | 1,2,3,4 | 10 |  |
| `MIST_RADIOACTIVE` | Toxic mist | projectile | 1,2,3,4 |  |  |
| `MIST_SLIME` | Slime mist | projectile | 1,2,3,4 |  |  |
| `SOILBALL` | Chunk of soil | material | 1,2,3,5 |  |  |
| `TNTBOX` | Summon Explosive Box | projectile | 1,2,3,5 | 15 |  |
| `TOUCH_ALCOHOL` | Touch of Spirits | material | 1,2,3,4,5,6,7,10 | 5 | auto |
| `TOUCH_BLOOD` | Touch of Blood | material | 1,2,3,4,5,6,7,10 | 3 | auto |
| `TOUCH_GRASS` | Touch of Grass | material | 1,2,3,4,5,6,7,10 | 4 | auto |
| `TOUCH_OIL` | Touch of Oil | material | 1,2,3,4,5,6,7,10 | 5 | auto |
| `TOUCH_PISS` | Touch of Gold? | material | 1,2,3,4,5,6,7,10 | 4 | auto |
| `TOUCH_SMOKE` | Touch of Smoke | material | 1,2,3,4,5,6,7,10 | 5 | auto |
| `TOUCH_WATER` | Touch of Water | material | 1,2,3,4,5,6,7,10 | 5 | auto |
| `WATER_TRAIL` | Water trail | modifier | 1,2,3,4 |  |  |
| `BLOOD_TO_ACID` | Blood to acid | modifier | 2,3,4 |  |  |
| `BOMB_CART` | Bomb cart | projectile | 2,3,4,5,6 | 6 |  |
| `BOMB_DETONATOR` | Explosive Detonator | static_projectile | 2,3,4,5,6 |  |  |
| `CRUMBLING_EARTH` | Earthquake | projectile | 2,3,4,5,6 | 3 |  |
| `GUNPOWDER_TRAIL` | Gunpowder trail | modifier | 2,3,4 |  |  |
| `LAVA_TO_BLOOD` | Lava to blood | modifier | 2,3,4 |  |  |
| `LIQUID_TO_EXPLOSION` | Liquid Detonation | modifier | 2,3,4 |  |  |
| `MATERIAL_ACID` | Acid | material | 2,3,4,5,6 |  | review, auto |
| `MATERIAL_CEMENT` | Cement | material | 2,3,4,5,6 |  | auto |
| `OIL_TRAIL` | Oil trail | modifier | 2,3,4 |  |  |
| `PIPE_BOMB` | Dormant crystal | projectile | 2,3,4 | 20 |  |
| `POISON_TRAIL` | Poison trail | modifier | 2,3,4 |  |  |
| `PROPANE_TANK` | Propane tank | projectile | 2,3,4,5,6 | 10 |  |
| `THUNDERBALL` | Thunder charge | projectile | 2,4,6,10 | 3 |  |
| `TNTBOX_BIG` | Summon Large Explosive Box | projectile | 2,4,5 | 15 |  |
| `TOXIC_TO_ACID` | Toxic sludge to acid | modifier | 2,3,4 |  |  |
| `TRANSMUTATION` | Chaotic transmutation | modifier | 2,3,4,5,6,10 | 8 | review |
| `UNSTABLE_GUNPOWDER` | Firecrackers | modifier | 2,3,4 |  |  |
| `VACUUM_LIQUID` | Liquid Vacuum Field | static_projectile | 2,4,5,6 | 20 |  |
| `VACUUM_POWDER` | Powder Vacuum Field | static_projectile | 2,3,5,6 | 20 |  |
| `WATER_TO_POISON` | Water to poison | modifier | 2,3,4 |  |  |

## Banned (never offered) - 64

| ID | Name | Would-be category | Reason |
|---|---|---|---|
| `ALL_ACID` | Spells to acid | modifier | converts all projectiles |
| `ALL_BLACKHOLES` | Spells to black holes | modifier | converts all projectiles |
| `ALL_DEATHCROSSES` | Spells to death crosses | modifier | converts all projectiles |
| `ALL_DISCS` | Spells to giga sawblades | modifier | converts all projectiles |
| `ALL_NUKES` | Spells to nukes | modifier | converts all projectiles |
| `ALL_ROCKETS` | Spells to magic missiles | modifier | converts all projectiles |
| `ALL_SPELLS` | The end of everything | modifier | ends everything |
| `BLACK_HOLE_BIG` | Giga black hole | damage | arena-deleting |
| `BLACK_HOLE_GIGA` | Omega Black Hole | damage | arena-deleting |
| `BLOOD_MAGIC` | Blood magic | modifier | pays with HP - rewrite before allowing |
| `BLOOD_TO_POWER` | Blood to Power | modifier | HP-cost scaling - rewrite before allowing |
| `BOMB_HOLY` | Holy Bomb | world | instant arena wipe |
| `BOMB_HOLY_GIGA` | Giga Holy Bomb | world | instant arena wipe |
| `CESSATION` | Cessation | modifier | instant game end in vanilla |
| `CHAOS_POLYMORPH_FIELD` | Circle of unstable metamorphosis | damage | polymorph (unsafe for PvP + EW) |
| `COLOUR_INVIS` | Invisible Spell | modifier | invisible projectiles (unfair) |
| `DAMAGE_FOREVER` | Mana To Damage | modifier | permanent scaling exploit |
| `DESTRUCTION` | Destruction | world | kills everything on screen |
| `DISC_BULLET_BIGGER` | Summon Omega Sawblade | damage | oversized, near-unavoidable |
| `DIVIDE_10` | Divide by 10 | modifier | projectile explosion (lag) |
| `DRAW_3_RANDOM` | Copy three random spells | modifier | randomness - verify EW RNG sync first |
| `DRAW_RANDOM` | Copy random spell | modifier | randomness - verify EW RNG sync first |
| `DRAW_RANDOM_X3` | Copy random spell thrice | modifier | randomness - verify EW RNG sync first |
| `ESSENCE_TO_POWER` | Essence to Power | modifier | needs essences (not in this mode) |
| `EXPLODING_DEER` | Summon deercoy | damage | creature summon (entity sync risk) |
| `EXPLODING_DUCKS` | Flock of Ducks | damage | creature summon (entity sync risk) |
| `FISH` | Summon fish | damage | creature summon (entity sync risk) |
| `FRIEND_FLY` | Summon Friendly fly | damage | creature summon (entity sync risk) |
| `MASS_POLYMORPH` | Muodonmuutos | world | polymorph (unsafe for PvP + EW) |
| `METEOR_RAIN` | Meteorisade | world | screen-wide / lag |
| `MONEY_MAGIC` | Gold to Power | modifier | uses gold (no economy in this mode) |
| `NUKE` | Nuke | world | instant arena wipe |
| `NUKE_GIGA` | Giga Nuke | world | instant arena wipe |
| `OMEGA` | Omega | modifier | copies every spell (exploit / lag) |
| `ORBIT_NUKES` | Nuke Orbit | modifier | instant arena wipe |
| `PEBBLE` | Summon rock spirit | damage | creature summon (entity sync risk) |
| `POLYMORPH_FIELD` | Circle of transmogrification | world | polymorph (unsafe for PvP + EW) |
| `RANDOM_MODIFIER` | Random modifier spell | modifier | randomness - verify EW RNG sync first |
| `RANDOM_PROJECTILE` | Random projectile spell | damage | randomness - verify EW RNG sync first |
| `RANDOM_SPELL` | Random spell | modifier | randomness - verify EW RNG sync first |
| `RANDOM_STATIC_PROJECTILE` | Random static projectile spell | damage | randomness - verify EW RNG sync first |
| `SEA_ACID` | Sea of acid | world | floods the arena / heavy simulation |
| `SEA_ACID_GAS` | Sea of flammable gas | world | floods the arena / heavy simulation |
| `SEA_ALCOHOL` | Sea of alcohol | world | floods the arena / heavy simulation |
| `SEA_LAVA` | Sea of lava | world | floods the arena / heavy simulation |
| `SEA_MIMIC` | Sea of Mimicium | world | floods the arena / heavy simulation |
| `SEA_OIL` | Sea of oil | world | floods the arena / heavy simulation |
| `SEA_SWAMP` | Summon Swamp | world | floods the arena / heavy simulation |
| `SEA_WATER` | Sea of water | world | floods the arena / heavy simulation |
| `SUMMON_EGG` | Summon egg | world | creature summon (entity sync risk) |
| `SUMMON_HOLLOW_EGG` | Summon hollow egg | damage | creature summon (entity sync risk) |
| `SUMMON_PORTAL` | Summon portal | modifier | portal |
| `SUMMON_WANDGHOST` | Summon Taikasauva | modifier | creature summon (entity sync risk) |
| `SWAPPER_PROJECTILE` | Swapper | damage | position swap needs special network handling |
| `SWARM_FIREBUG` | Summon Firebug swarm | damage | creature summon (entity sync risk) |
| `SWARM_FLY` | Summon fly swarm | damage | creature summon (entity sync risk) |
| `SWARM_WASP` | Summon Wasp swarm | damage | creature summon (entity sync risk) |
| `TELEPORTATION_FIELD` | Circle of displacement | damage | random displacement |
| `TENTACLE_PORTAL` | Eldritch portal | world | portal + creatures |
| `TINY_GHOST` | Summon Tiny Ghost | support | companion summon (entity sync risk) |
| `WHITE_HOLE_BIG` | Giga white hole | damage | arena-deleting |
| `WHITE_HOLE_GIGA` | Omega white hole | damage | arena-deleting |
| `WORM_RAIN` | Matosade | world | screen-wide / creatures |
| `WORM_SHOT` | Worm Launcher | damage | creature summon (entity sync risk) |

## Excluded (useless in this mode) - 28

| ID | Name | Would-be category | Reason |
|---|---|---|---|
| `COLOUR_BLUE` | Blue Glimmer | modifier | cosmetic |
| `COLOUR_GREEN` | Green Glimmer | modifier | cosmetic |
| `COLOUR_ORANGE` | Orange Glimmer | modifier | cosmetic |
| `COLOUR_PURPLE` | Purple Glimmer | modifier | cosmetic |
| `COLOUR_RAINBOW` | Rainbow Glimmer | modifier | cosmetic |
| `COLOUR_RED` | Red Glimmer | modifier | cosmetic |
| `COLOUR_YELLOW` | Yellow Glimmer | modifier | cosmetic |
| `FUNKY_SPELL` | ??? | damage | debug/joke spell |
| `IF_ENEMY` | Requirement - Enemies | modifier | checks for enemies (none in arenas) |
| `KANTELE_A` | Kantele - note A | modifier | instrument |
| `KANTELE_D` | Kantele - note D | modifier | instrument |
| `KANTELE_DIS` | Kantele - note D# | modifier | instrument |
| `KANTELE_E` | Kantele - note E | modifier | instrument |
| `KANTELE_G` | Kantele - note G | modifier | instrument |
| `NECROMANCY` | Necromancy | modifier | no corpses/enemies in arenas |
| `OCARINA_A` | Ocarina - note A | modifier | instrument |
| `OCARINA_A2` | Ocarina - note A2 | modifier | instrument |
| `OCARINA_B` | Ocarina - note B | modifier | instrument |
| `OCARINA_C` | Ocarina - note C | modifier | instrument |
| `OCARINA_D` | Ocarina - note D | modifier | instrument |
| `OCARINA_E` | Ocarina - note E | modifier | instrument |
| `OCARINA_F` | Ocarina - note F | modifier | instrument |
| `OCARINA_GSHARP` | Ocarina - note G# | modifier | instrument |
| `RAINBOW_TRAIL` | Rainbow trail | modifier | cosmetic |
| `TORCH` | Torch | support | light only |
| `TORCH_ELECTRIC` | Electric Torch | support | light only |
| `TOUCH_GOLD` | Touch of Gold | world | no economy |
| `X_RAY` | All-seeing eye | modifier | map reveal is useless here |
