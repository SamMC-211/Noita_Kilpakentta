# Noita Kilpakenttä — Game design (v0.1)

This is the source of truth for the rules of the mode. Code constants live in
`mods/noita_kilpakentta/files/scripts/core/config.lua` and must match §9.
Change this document first, then the code.

Each rule is tagged:

- **[Decided]**: the user chose it (2026-12-02 Q&A).
- **[Default]**: Claude chose it as a reasonable starting value; tune it in playtests.
- **[Open]**: needs confirmation from the user.

---

## 1. Pitch

A round-based PvP arena mode for Noita, played over **Noita Entangled Worlds**. The loop borrows its structure from
ROUNDS (Landfall, 2021): short lethal fights, best-of-3 rounds, a first-to-N match, and a comeback bonus for round
losers. The progression between rounds is pure Noita:

- you draft real spells by category,
- pick a Holy Mountain perk,
- take a small wand-stat card,
- then get 30 seconds to rebuild and test your two wands before the next fight.

It is a mode **inspired by ROUNDS' gameplay loop**, not a recreation of ROUNDS. Names, card text, art and arenas
are all original.

## 2. Pillars

1. **Noita-native builds.** Progression is real Noita spells, perks and wand stats, so players discover combos the
   way Noita players already enjoy. **[Decided]**
2. **ROUNDS tempo.** Fights are fights, rounds are best-of-3, and the match is first-to-N. Every player progresses
   after every round, and losers get a little extra. **[Decided]**
3. **Destructible but bounded arenas.** You dig, burn and flood inside unbreakable borders, and every fight starts
   on fresh terrain. **[Decided: 1–2 screen arenas with a follow camera]**
4. **Readable and fair.** Offers come from host-seeded randomness, so everyone sees the same rules. Everything is
   tunable in the lobby, and anti-stalling is built in.
5. **Network-safe by construction.** Anything that changes how a shot behaves must be replicated. In practice that
   means it lives on the wand, comes from a perk Entangled Worlds (EW) syncs, or travels as an explicit message.

## 3. Glossary

| Term | Meaning |
|---|---|
| **Fight** | One life each. Ends when ≤1 player is alive. ROUNDS calls this a "point". |
| **Round** | The first player to win `points_to_win_round` (2) fights takes the round. |
| **Match** | The first player to win `rounds_to_win_match_*` rounds wins: 5 for a duel, 3 for a free-for-all (FFA). |
| **Progression phase** | Runs after every round, and once before the first fight. In order: spell draft → perk pick → card pick → edit window. |
| **Round loser(s)** | Everyone except the round winner. They receive the **loser bonus**. |
| **Offer** | The set of choices one player sees in a sub-phase, generated from host-broadcast seeds. |
| **Freeze** | Reserving one unpicked spell so it reappears in your next offer. |
| **Arena** | A pixel-scene map inside an unbreakable border. Fresh terrain every fight. |

## 4. Match flow

```
LOBBY ─► (match start) ─► PROGRESSION* ─► COUNTDOWN ─► FIGHT ─► FIGHT OVER ─┬─► (round not decided) ─► COUNTDOWN …
                                                                            └─► ROUND OVER ─► (match decided?) ─► MATCH OVER
                                                                                     └─► PROGRESSION ─► COUNTDOWN …
* the opening progression phase runs if start_with_progression = true [Default]
```

- **Players:** 2–4 **[Decided]**, all in free-for-all. 1v1 is playable first; the logic is built for N players
  from day one. Teams (2v2) come later (§10).
- **Scoring:** a fight win = 1 point. `points_to_win_round` = **2** (best of 3) **[Decided, lobby-tunable]**. The
  match goes to the first to **5** rounds in a duel and **3** rounds with 3–4 players **[Default]**. FFA follows
  RoundsWithFriends' choice.
- **Draws:** if the fight ends with nobody alive (simultaneous deaths), **no point is awarded** and the fight is
  replayed on a new arena with no progression **[Default]**.
- **Cadence:** the progression phase follows **every round** **[Decided]**. Every player takes part **[Decided]**,
  and round losers get the loser bonus (§6.5). With `points_to_win_round = 1`, progression follows every fight.
- **Expected length:** a duel with defaults takes about 20–30 minutes, longer than ROUNDS' ~10 because drafting
  takes time. The **Quick** preset (first to 3 rounds, shorter timers) takes about 12–15 minutes. **[Default]**
- **Leavers:** a disconnected player is removed from the roster. If only one player remains, they win the match.
  **[Default]**

## 5. Starting loadout

**[Decided]** Every player starts with **two identical wands** defined by a lobby **preset**:

1. **Caster wand:** holds one **starter damage spell**. That spell varies a little, like vanilla's starter
   "Bolt staff": Spark bolt (`LIGHT_BULLET`), Spitter bolt (`SPITTER`), Bouncing burst (`RUBBER_BALL`) or Energy
   sphere (`BOUNCY_ORB`).
2. **Digger wand:** holds one basic digging spell, `DIGGER` (Digging bolt) by default. Alternatives in the lobby:
   `POWERDIGGER`, `LUMINOUS_DRILL`, `CHAINSAW`.

| Preset `standard` [Default] | Caster | Digger |
|---|---|---|
| Capacity | 6 | 4 |
| Spells/cast | 1 | 1 |
| Cast delay | 10 f (0.17 s) | 6 f (0.10 s) |
| Recharge | 24 f (0.40 s) | 20 f (0.33 s) |
| Mana max / charge | 200 / 60 | 150 / 40 |
| Spread / shuffle | 0° / no | 0° / no |

A second preset, `roomy`, has bigger wands for long matches. Both are in `config.lua`.

- **Starter spell mode [Open → Default `mirrored_random`]:**
  - `mirrored_random` (default): one random starter spell per match, the same for everyone.
  - `per_player_random`: each player rolls their own (closest to vanilla).
  - `fixed`: always the configured spell.

  The user's wording ("a little variety in the starting damage spell") supports more than one reading, so this
  is a lobby setting.
- **HP:** 100 (vanilla) **[Default]**. Spell damage stays vanilla because early spells are deliberately weak
  **[Decided: "not tuned to two-hit kills… stay that way initially"]**. Fight length is limited by the fight
  timer and sudden death (§7.3), not by buffing damage.
- **No flask, no gold, no vanilla starting items** **[Default]**. `starting_flask` is a lobby option.

## 6. Progression phase

All players go through the phase **at the same time**, each in a private workshop room. The host advances to the
next sub-phase when every player has finished or the sub-phase timer expires. When the timer runs out, the game
makes a random valid choice for any player still undecided. Everyone's picks are shown to everyone in a summary
strip, as ROUNDS does.

### 6.1 Spell draft [Decided]

- **Categories** (ids in code), for the user's five categories:

  | id | Name | Contents (from the generated catalog) | Offered spells |
  |---|---|---|---|
  | `damage` | Damage | projectile spells whose job is hurting | 79 |
  | `digging` | Digging | drills, digging bolts, black hole, matter eater… | 12 |
  | `modifier` | Spell modifiers | modifiers, multicasts, triggers, casting tricks | 152 |
  | `support` | Healing / Movement / Defence | heals, shields, barriers, teleport bolts, fields | 25 |
  | `world` | Interactables & consumables | trails, rain clouds, liquids/material spells, bombs, rocks, dynamite (limited uses) | 62 |

  Membership comes from `tools/data/spell_rules.json`, and the generator `tools/data/build_catalogs.py` produces
  `files/data/spell_catalog.lua` plus a review table, `docs/generated/spell_catalog.md`.
- **Offer:** for each enabled category, show `draft_categories[cat]` spells, **2 by default**. That makes 10
  spells to choose from. Offers have no duplicates and are generated from host seeds. **Tailorable before a game**
  **[Decided]**: the host can disable categories and change the per-category counts in the lobby. Moving spells
  between categories is done in `spell_rules.json`. An in-lobby pool editor is a later idea.
- **Picks:** choose **2** spells (`spell_picks`) **[Decided]**, plus the loser bonus (§6.5). Picked spells go into
  your inventory; you slot them into wands in the edit window.
- **Freeze [Decided]:**
  - After picking, you may **freeze 1 more** offered spell (`freeze_limit`). It is guaranteed to appear in your
    **next** offer, in its own category's slots.
  - The price: your next offer shows `freeze_penalty` = **2 fewer spells** in total **[Default value]**. They are
    taken from the largest categories, and the frozen spell is never removed. The offer never shrinks below
    `spell_picks + 1` spells.
  - A freeze lasts one phase only. Re-freeze to keep holding a spell.
- **Power curve (tiers):**
  - Phase *k* offers spells whose vanilla spawn level is ≤ `min(tier_start + (k−1)·tier_step, tier_max)`. With
    defaults, phase 1 allows tier ≤1, phase 2 tier ≤2, and so on up to 6. **[Default]**
  - This keeps beginner-spell damage low at first **[Decided intent]**. Every category has plenty of spells at
    tiers 0–1, for example damage 52 and digging 7.
  - The 6 spells that only exist at special levels (>6) count as tier 4.
- **Weighting:** use the vanilla spawn probability at the highest allowed level, so rare spells stay rare.
- **Limited-use spells** (bombs, rock, dynamite…) keep their vanilla charge counts. **Charges refill at the start
  of every fight** (`refill_limited_uses = per_fight`) **[Default]**.
- **Bans:** 64 spells are banned (seas, giga holes, nukes, polymorph, creature summons, random-spell spells until
  RNG sync is verified, and so on). 28 more are excluded as useless here (instruments, cosmetics). See
  `docs/generated/spell_catalog.md`. Spells flagged **review** are allowed but watched in playtests.
- **Unlocks:** spells are offered regardless of each player's own save unlocks (`ignore_unlock_flags = true`)
  **[Default]**.

### 6.2 Perk pick [Decided]

- Pick **1 of 3** perks from the Holy Mountain pool (`perk_offer = 3`).
- Vanilla stacking rules apply: a non-stackable perk you own is not offered again, and stackable perks respect
  their maximum.
- 57 perks are allowed. Banned perks include PvE, economy and radar perks, companions/creature summons,
  EDIT_WANDS_EVERYWHERE (editing is limited to the edit window), and SAVING_GRACE/RESPAWN until they are
  re-implemented. See `docs/generated/perk_catalog.md`.
- Perks are granted with `perk_pickup(..., no_perk_entity=true)`, and EW syncs them to other peers.

### 6.3 Wand-stat cards [Decided]

- Pick **1 of 5** cards (`card_offer = 5`). Each makes a **small change to one stat of one wand**; the player
  picks which wand.
- Rarity weights are common 1.0, uncommon 0.4 and rare 0.1, with no duplicate cards in one hand. **[Default]**
- Card text always shows the real before → after numbers, e.g. "Cast delay 0.17 s → 0.10 s".
- Initial set (`files/scripts/cards/card_defs.lua`, original names):

| Card | Rarity | Effect |
|---|---|---|
| Quick Hands | common | cast delay −4 f |
| Swift Recharge | common | recharge −6 f |
| Deep Pool | common | max mana +60 |
| Fast Flow | common | mana recharge +25 |
| Steady Aim | common | spread −4° |
| Velocity | common | projectile speed ×1.15 |
| Extra Slot | uncommon | capacity +1 |
| Overcharge | uncommon | max mana +150, cast delay +3 f |
| Hair Trigger | uncommon | cast delay −8 f, spread +5° |
| Quicksilver | uncommon | recharge −12 f, max mana −30 |
| Ley Line | uncommon | mana recharge +60, max mana −40 |
| Twin Cast | rare | spells/cast +1, cast delay +6 f, recharge +10 f |
| Orderly | rare | no shuffle, capacity +1 (only offered if a wand shuffles) |
| Grimoire | rare | capacity +3, recharge +10 f |
| Arcane Core | rare | max mana +200, mana recharge +80 |

### 6.4 Edit & test window [Decided]

- Lasts **30 s** (`edit_window`).
- Each player is in a private room: unbreakable walls, a training dummy that shows damage numbers, and room to
  test digging.
- Wand editing works only during the window. It uses a temporary `EDIT_WANDS_EVERYWHERE` effect.
- Players can move spells between wands and inventory, and test-fire freely. Other players cannot reach them.
- A **Ready** button ends the window early once everyone has pressed it.

### 6.5 Loser bonus [Decided: losers get a bonus; Default: which bonus]

- Default `extra_spell_pick`: round losers pick **3** spells instead of 2. The amount is `loser_bonus_amount`.
- Other choices in the lobby:
  - `extra_card_pick`: two cards.
  - `extra_offer_per_category`: +1 spell shown in every category.
  - `reroll_token`: re-roll one offer.
  - `none`.
- In FFA every non-winner gets the bonus.
- There is no bonus in the opening phase.

### 6.6 Timers [Default]

| Sub-phase | Default |
|---|---|
| Spell draft | 45 s |
| Perk pick | 25 s |
| Card pick | 25 s |
| Edit & test window | 30 s (fixed by design) |

Expiry auto-picks at random. Picking early skips the rest of the timer, and the host advances when everyone is
done.

## 7. Fights

### 7.1 Arenas [Decided: 1–2 screens, follow camera]

- **Size classes:** M = 640×360 (~1.5 screens) and L = 848×480 (~2 screens) are used in matches. S = 420×240
  (single screen) is for tests. The camera follows each player, as in vanilla.
- **Structure:**
  - an unbreakable border ring (`nk_arena_wall`, durability 120000) including floor and roof;
  - a destructible interior of vanilla materials;
  - small hazards only (lava, acid and water pools).
- **Avoid physics-body (box2d) materials:** EW doesn't sync them.
- **Fresh terrain every fight.** The arena is chosen by the host: `random_no_repeat` over the pool filtered by
  size tags and player count.
- Arenas are made by hand or generated by Claude; see `docs/ARENA_TOOLING.md`.

### 7.2 Spawning & countdown [Default]

- The host assigns spawn slots: a seeded shuffle over the arena's spawn list, wrapping if players outnumber spawns.
- Each player is teleported, fully healed and cleansed, and has limited-use charges refilled.
- During the **3 s countdown** players have `PROTECTION_ALL` and controls locked. Everything unlocks on **FIGHT**.

### 7.3 Death zone & sudden death [Default]

- **Always on:** being outside the arena rectangle (plus a margin) deals damage that grows with distance. This
  backstops anything that escapes the walls.
- **Sudden death:** after `fight_time_limit` (120 s) the safe zone shrinks to the arena centre over 30 s. The zone
  edge is drawn on screen. This anti-stalling rule is **core**, not optional: Noita players can dig in, hide in
  liquid and hover, which ROUNDS players can't.

### 7.4 Death, elimination & spectating [Default]

- The real player entity **never dies**: a real death triggers Noita's Game Over. A fatal hit means **eliminated**
  instead.
- An eliminated player gets:
  - a ragdoll effect,
  - their own entity hidden and made invulnerable in a safe spot,
  - a camera that follows a living player.
- The last player alive wins the fight. Kill credit is shown in the feed.

### 7.5 Combat rules [Default unless noted]

- **Damage:** vanilla. `damage_multiplier` = 1.0 and the player explosion multiplier stays at vanilla 0.35;
  both are lobby knobs. Crits follow vanilla, where players resist crits; review this in playtests.
- **Friendly fire:** players must be hostile to each other. The EW host enables *PvP* + *Friendly fire* in the
  proxy (to be verified in spike S1).
- **Polymorph:** players get permanent polymorph protection, and polymorph spells are banned.
- **Flight:** vanilla levitation (3 s). Arenas have roofs.
- **No Holy Mountains, shops, gold, enemies or vanilla progression.**

## 8. Content rules

- **Spell pool:** `tools/data/spell_rules.json` → `docs/generated/spell_catalog.md`.
- **Perk pool:** `tools/data/perk_rules.json` → `docs/generated/perk_catalog.md`.
- **Arena palette:** `tools/arena/arena_palette.json` → `docs/generated/arena_palette.md`.
- **Arena materials:** `mods/noita_kilpakentta/files/materials/materials.xml`.

## 9. Lobby settings

The host edits these before a match; they are frozen once the match starts. The canonical list with defaults is
`files/scripts/core/config.lua` (`M.defaults`).

| Group | Settings (default) |
|---|---|
| Match | `points_to_win_round` (2), `rounds_to_win_match_duel` (5), `rounds_to_win_match_ffa` (3), `draw_replays_fight` (true), `start_with_progression` (true) |
| Catch-up | `loser_bonus` (extra_spell_pick), `loser_bonus_amount` (1) |
| Loadout | `starting_hp` (100), `wand_preset` (standard), `starter_spell_mode` (mirrored_random), `starter_spell_pool` (LIGHT_BULLET, SPITTER, RUBBER_BALL, BOUNCY_ORB), `digger_spell` (DIGGER), `starting_flask` (false) |
| Spell draft | `draft_categories` (2 each), `spell_picks` (2), `freeze_enabled` (true), `freeze_limit` (1), `freeze_penalty` (2), `tier_start` (1), `tier_step` (1), `tier_max` (6), `refill_limited_uses` (per_fight), `ignore_unlock_flags` (true) |
| Perks / cards | `perk_offer` (3), `perk_picks` (1), `card_offer` (5), `card_picks` (1), `card_rarity_weights` (1 / 0.4 / 0.1) |
| Timers | `timer_spell_pick` (45), `timer_perk_pick` (25), `timer_card_pick` (25), `edit_window` (30), `countdown` (3), `fight_time_limit` (120), `sudden_death_close_time` (30) |
| Arenas | `arena_selection` (random_no_repeat), `arena_tags_any` (M, L) |
| Combat | `damage_multiplier` (1.0), `explosion_multiplier` (0.35), `levitation_seconds` (3.0), `polymorph_protection` (true), `edit_wands_only_in_window` (true) |

**Presets [Default]:**

| Preset | Settings |
|---|---|
| Standard | the table above |
| Quick | first to 3 rounds; timers 30/15/15/20 s; `tier_start` 2 |
| Chaos | `spell_picks` 3; `tier_start` 3; `card_offer` 6; `wand_preset` roomy |

## 10. Out of scope for v1 / later ideas

- **Teams (2v2):** team spawns, a friendly-fire filter (EW has a team setting), and team pick order.
- **ROUNDS-style block/parry:** a key-bound short `PROTECTION_ALL` window that deflects nearby projectiles. It
  needs a networked block event, and an on-block card family could follow. Not part of the user's design;
  optional later.
- **Arena voting, an in-lobby spell-pool editor, card art and animations, sounds, translations.**
- **Re-implemented SAVING_GRACE / RESPAWN** for PvP, and random-spell spells once EW's RNG replay is verified.
- **Public Steam Workshop release** as Noita Kilpakenttä **[Decided: friends first, Workshop later]**.

## 11. Assumptions to confirm with the user

1. **Starter spell variety:** `mirrored_random` (same random starter for everyone each match) versus
   per-player random.
2. **Loser bonus type:** default +1 spell pick.
3. **Freeze penalty size:** 2 fewer spells shown next phase.
4. **Starting HP:** 100, with vanilla damage. If early fights feel too long, lower HP before raising damage.
5. **Opening progression phase:** everyone drafts once before fight 1.
