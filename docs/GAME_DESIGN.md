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
ROUNDS (Landfall, 2021): short lethal fights, rounds won by fight wins (an orb), a first-to-N match, and a comeback bonus for round
losers. The progression between rounds is pure Noita:

- you draft real spells by category,
- pick a Holy Mountain perk,
- take a small wand-stat card,
- then get some time to rebuild and test your three wands before the next fight.

It is a mode **inspired by ROUNDS' gameplay loop**, not a recreation of ROUNDS. Names, card text, art and arenas
are all original.

## 2. Pillars

1. **Noita-native builds.** Progression is real Noita spells, perks and wand stats, so players discover combos the
   way Noita players already enjoy. **[Decided]**
2. **ROUNDS tempo.** Fights are fights, a round is first to 4 fight wins (an orb), and the match is first-to-N. Every player progresses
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
| **Round** | The first player to win `points_to_win_round` (4; the host's -/+ in the waiting room, 1-6) fights takes the round: they complete an **orb**. |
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
- **Scoring:** a fight win = 1 point. `points_to_win_round` = **4** **[Decided 2026-12-04, lobby-tunable; was 2 = best of 3]**;
  the host changes it with **Fight wins per orb [-] N [+]** in the waiting room, 1-6 **[Decided 2026-12-06, D109]** -
  between rounds at once, otherwise from the next round. The
  match goes to the first to **5** rounds in a duel and **3** rounds with 3–4 players **[Default]**. FFA follows
  RoundsWithFriends' choice.
- **Draws:** if the fight ends with nobody alive (simultaneous deaths), **no point is awarded** and the fight is
  replayed on a new arena with no progression **[Default]**.
- **Round display [Decided 2026-12-03]:** every round is an **orb** (the game's Orb of True Knowledge look) built
  from fight wins - **in quarters** with the default 4 wins **[Decided 2026-12-04]**: pie slices filled clockwise from
  the bottom (bottom-left, top-left, top-right, bottom-right); with 2 wins the left half, then the right half. It
  burns until complete, then the flame goes out. With N fight wins per orb it has N pieces (up to 6). Small orb rows at
  the top centre at the start of each fight - the countdown and 3 s after FIGHT! - and a framed scoreboard at the
  bottom centre while Tab is held or the inventory is open **[Decided 2026-12-06, D110]** (your orbs blue, everyone
  else's red); after each fight a big
  **orb board** shows the new piece (a completed orb: flash + the game's orb sound); in the waiting room each player's
  orbs float over their statue. When someone completes an orb, everyone else's unfinished orb empties (as in ROUNDS).
- **Transitions [Decided 2026-12-03]:** the screen fades to black before every teleport (next arena, waiting room)
  and back in once the destination has loaded. A completed orb shows for `round_result_delay` (5 s) before the draft;
  the final board for 6 s before the waiting room.
- **Cadence:** the progression phase follows **every round** **[Decided]**. Every player takes part **[Decided]**,
  and round losers get the loser bonus (§6.5). With `points_to_win_round = 1`, progression follows every fight.
- **Match end [Decided 2026-12-06, D100]:** when someone completes the last orb, the **host chooses** in the waiting
  room: **Continue** - the target goes up by **2 orbs** (3 → 5, and again if wanted), everyone keeps everything
  (orbs, wands, spells, perks, upgrades) and the round's draft follows, everyone but the winner getting the loser
  bonus; or **New game** - perks, upgrades, HP, wands, spells and orbs are reset and a fresh match starts with the
  opening draft. Every match start is such a new game (the first one too).
- **Expected length:** a duel with defaults is at least 20 fights (5 orbs × 4 wins) plus up to 9 drafts - likely
  40 minutes or more, much longer than ROUNDS' ~10 (the user chose more fighting between drafts, 2026-12-04). Lower
  *Orbs to win* for a shorter match. The **Quick** preset (first to 3 orbs, shorter timers) is planned. **[Default]**
- **Leavers [Decided 2026-12-03]:** a player who leaves (quits, crashes, restarts their game) loses their place
  and orbs; a fight in progress counts them as eliminated. With fewer than two players left the match waits 60 s
  in the waiting room for someone to join; then the last one standing wins.
- **Joining a running match [Decided 2026-12-03]:** a latecomer - or a player back after a restart - is brought to
  where everyone is and watches fights from the spectator gallery; at the next draft they join with the starting
  loadout and no orbs. Solo matches (vs the sparring enemies) take nobody in.
- **One world, the host's word [Decided 2026-12-03]:** every player is in the same arena world (an older save is
  refused with a notice). The host's commands move everyone: whoever isn't where the host's match is gets brought
  there within ~2 s. The host can't start anything while the setup checklist lists a problem.
- **The developer side is the host's [Decided 2026-12-06, D105]:** in another player's game (a guest) the dev panel
  is a read-only Info view and every dev tool refuses; in a running game a guest's Mod Settings menu shows only their
  own settings (audio, shield key, the Info view, logging); the looks (All sight, brightness, time of day, sky, arena
  lighting) are the host's - a guest started with another arena lighting is on the host's checklist. **Developer tools
  are off by default** and guests leave them off; the testing host switches them on **[Decided 2026-12-06, D112]**.

## 5. Starting loadout

**[Decided]** Every player starts with **three wands**, the same for everyone, defined by a lobby **preset**:

1. **Caster wand:** holds one **starter damage spell**. That spell varies a little, like vanilla's starter
   "Bolt staff": Spark bolt (`LIGHT_BULLET`), Spitter bolt (`SPITTER`), Bouncing burst (`RUBBER_BALL`) or Energy
   sphere (`BOUNCY_ORB`).
2. **Digger wand:** holds one basic digging spell, `DIGGER` (Digging bolt) by default. Alternatives in the lobby:
   `POWERDIGGER`, `LUMINOUS_DRILL`, `CHAINSAW`.
3. **Reservoir wand [Decided 2026-12-04]:** empty. Many slots for big combos and a huge mana pool, but the mana
   refills very slowly and the recharge is long (the user: "a very low mana recharge rate but a really big mana pool
   and a lot of slots for casting big combos of spells but takes forever to recharge").

| Preset `standard` [Default] | Caster | Digger | Reservoir |
|---|---|---|---|
| Capacity | 6 | 4 | 16 |
| Spells/cast | 1 | 1 | 1 |
| Cast delay | 10 f (0.17 s) | 6 f (0.10 s) | 20 f (0.33 s) |
| Recharge | 24 f (0.40 s) | 20 f (0.33 s) | 120 f (2.0 s) |
| Mana max / charge | 200 / 60 | 150 / 40 | 1500 / 20 (75 s from empty) |
| Spread / shuffle | 0° / no | 0° / no | 0° / no |
| Spell | starter spell | digger spell | none |

A second preset, `roomy`, has bigger wands for long matches. Both are in `config.lua`.

- **Starter spell mode [Open → Default `mirrored_random`]:**
  - `mirrored_random` (default): one random starter spell per match, the same for everyone.
  - `per_player_random`: each player rolls their own (closest to vanilla).
  - `fixed`: always the configured spell.

  The user's wording ("a little variety in the starting damage spell") supports more than one reading, so this
  is a lobby setting.
- **HP:** 100 (vanilla) **[Default]**, set when the match starts. Fights heal you to full and keep your max HP:
  perks (Extra Health) and Health upgrades raise it for the whole match **[Decided 2026-12-06, D97]** (it used to be
  set back to 100 at every fight start). Spell damage stays vanilla because early spells are deliberately weak
  **[Decided: "not tuned to two-hit kills… stay that way initially"]**. Fight length is limited by the fight
  timer and sudden death (§7.3), not by buffing damage.
- **Flasks every fight [Decided 2026-12-07, D119]**, no gold, no vanilla starting items: at match start everything
  the player carries is removed and the three wands are given (`starting_flask`: none since 0.3.20). At **every fight
  start** the item slots become the fight kit: a full **water flask**, a full flask from the game's own **starting-flask
  list** (its odds: mostly water and its cousins, sometimes blood, acid, the polymorph liquids, berserkium, pheromone or
  hastium), and the **drafted items** (§6.7). Host setting `fight_potions` (water + random / water only / none).

## 6. Progression phase

**Where [Decided 2026-12-02]:** the whole progression phase happens in one **shared waiting room**, the game's own
Holy Mountain (loaded from the player's game files): the **whole shrine** - left end, shop hall, right room - with
temple brick all around and the **exit shaft blocked** (unbreakable brick that looks like the game's own):
- **nobody can be hurt there**: friendly fire is off and your own spells don't hurt you either (no griefing while
  testing);
- **wand editing** works anywhere in the room (since 0.3.19 everywhere, at any time - §6.4);
- **one damage-test statue per player** (temple statue look), with rising damage numbers and a last hit / DPS /
  total readout;
- the hall's two **water tanks top themselves back up**, so flasks can always be refilled;
- every fight starts with full flasks and the drafted items (§5, §6.7).

While a pick panel (spells, perk, upgrade) is open the player is **frozen** (no walking, no casting, no inventory)
**[Decided 2026-12-02]**; after picking they wait, free to move, until everyone has picked. A match **starts** when
every other player has clicked **Ready** in the waiting room and the host presses **Start match** (the host's click
is their ready); solo matches are played against the sparring enemies, one on every spawn point no player uses. Between fights of the same round the players go **straight to the next arena**; the
waiting room comes between rounds **[Decided 2026-12-02]**.

**Every player goes through the picks on their own [Decided 2026-12-07, D126]:** spell draft → perk → upgrade,
straight after one another (no waiting for the others between them), each pick on its own timer from when it opens.
When a pick's time runs out, a random valid choice is made. A player who is done is free at once: their test window
(§6.4) starts. The shared test window countdown starts when the last player is done (or when all three timers have run
out - then the stragglers' remaining picks are made at random). Everyone's picks so far are shown in a summary strip
under the panels, as ROUNDS does. (Until 0.3.20 each pick waited for everyone - players edited wands while waiting and
dropped spells when the next pick opened.)

### 6.1 Spell draft [Decided]

- **Categories** (ids in code), for the user's five categories:

  | id | Name | Contents (from the generated catalog) | Offered spells |
  |---|---|---|---|
  | `damage` | Damage | projectile spells whose job is hurting | 63 |
  | `digging` | Digging | drills, digging bolts, black hole, matter eater… | 12 |
  | `modifier` | Spell modifiers | modifiers and other casting tricks | 131 |
  | `combo` | Triggers & multicasts **[Decided 2026-12-03]** | every spell with a trigger / timer / expiration trigger, Add trigger / timer / expiration trigger, long-distance and teleporting casts, all multicasts and formations | 39 |
  | `support` | Healing / Movement / Defence | heals, shields, barriers, teleport bolts, fields | 25 |
  | `world` | Interactables & consumables | trails, rain clouds, liquids/material spells, bombs, rocks, dynamite (limited uses) | 60 |

  Membership comes from `tools/data/spell_rules.json`, and the generator `tools/data/build_catalogs.py` produces
  `files/data/spell_catalog.lua` plus a review table, `docs/generated/spell_catalog.md`.
- **Offer:** for each enabled category, show `draft_categories[cat]` spells, **2 by default**. That makes 12
  spells to choose from (6 columns; *Combo* was split off on 2026-12-03 because triggers and multicasts - what makes
  wand building fun - hardly ever came up inside the big Damage and Modifier columns). Offers have no duplicates and are generated from host seeds. **Tailorable before a game**
  **[Decided]**: the host can disable categories and change the per-category counts in the lobby.
- **Spell-pool editor [Decided 2026-12-02]:** every spell in the game in a grid that looks like the game's own spell
  book (Progress menu art: grid boxes, tabs, frame), one tab per column. Left click puts a spell in or out of the
  draft pool, right click moves it to another column. Banned and excluded spells (`spell_rules.json`) are listed
  too: they start out of the pool, carry a warning mark and show the reason; the host may switch them on. Opens
  from the waiting room, the dev panel and Mod Settings. The pool is saved as overrides of the rules file, and the
  **host's** pool travels with every spell draft, so edits apply from the next draft. A spell switched on that the
  game never spawns at the current tier still gets a small chance.
- **Picks:** choose **2** spells (`spell_picks`) **[Decided]**, plus the loser bonus (§6.5); a player's **first draft
  of a match** takes **3** (`opening_spell_picks`) **[Decided 2026-12-06, D104]**. Picked spells go into your
  inventory; you slot them into wands in the edit window.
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
  of every fight** (`refill_limited_uses = per_fight`) **[Default]** **and on the way back to the waiting room after
  a round** **[Decided 2026-12-06, D103]**, the game's own way (the Spell Refresher's), so Unlimited Spells stays
  unlimited.
- **Bans:** 64 spells are banned (seas, giga holes, nukes, polymorph, creature summons, random-spell spells until
  RNG sync is verified, and so on). 28 more are excluded as useless here (instruments, cosmetics). See
  `docs/generated/spell_catalog.md`. Spells flagged **review** are allowed but watched in playtests.
- **Unlocks:** spells are offered regardless of each player's own save unlocks (`ignore_unlock_flags = true`)
  **[Default]**.

### 6.2 Perk pick [Decided]

- Pick **1 of 3** perks from the Holy Mountain pool (`perk_offer = 3`).
- Vanilla stacking rules apply: a non-stackable perk you own is not offered again, and stackable perks respect
  their maximum (implemented in 0.3.17).
- 56 perks are in the pool by default. Banned perks include PvE, economy and radar perks, companions/creature summons,
  EDIT_WANDS_EVERYWHERE (everyone can edit wands everywhere already) and NO_WAND_EDITING, and SAVING_GRACE/RESPAWN until they are
  re-implemented. **Glass Cannon and Homing Shots are allowed but out of the pool by default** **[Decided 2026-12-06,
  D99, D108]**. See
  `docs/generated/perk_catalog.md`.
- **Perk pool editor [Decided 2026-12-06, D99]:** the pool editor's **Perks** tab shows every perk; left click puts
  it in or out of the pool (banned ones too, marked). Saved as overrides; the **host's** pool travels with every perk
  pick.
- **The mod's own perks [Decided 2026-12-07, D122]:** Monstrous Return, Child of the Deep, Mending Sigil, (0.3.24)
  Divine Intervention, (0.3.25) Duck you! and (0.3.29) Acid Reflux (§7.9)
  are in the pool by default, in their own **Modded perks** row under the game's perks in the pool editor; right click
  opens a perk's settings. **Breathless** is out of the pool by default (Child of the Deep replaces it).
- Perks are granted with `perk_pickup(..., no_perk_entity=true)`, and EW syncs them to other peers. Entangled
  Worlds' co-op sharing of "world" perks (Unlimited Spells, No More Shuffle, ...) is switched off: a pick is the
  picker's own **[Decided 2026-12-06, D103]**.

### 6.3 Upgrades (wand and player) [Decided 2026-12-06]

What the game does now (`files/scripts/progression/upgrades.lua`, D98, D99): pick **1 of 3** upgrades (+1 offer for
round losers) from the host's upgrade pool. Every upgrade can come again in a later round and **stacks**; an offer never
shows the same one twice.

| Upgrade | Kind | Per pick | Default |
|---|---|---|---|
| +1 capacity | wand | every wand you carry: +1 slot | in |
| -4 cast delay | wand | −4 frames | in |
| -6 recharge | wand | −6 frames | in |
| +60 max mana | wand | +60 | in |
| +30 mana charge | wand | +30 per second | in |
| -4 spread | wand | −4° | **out** (user 2026-12-06) |
| +20% speed | wand | projectiles ×1.2 | in |
| +75 max HP | player | +75 max HP and +75 HP | in |
| +15% move speed | player | walking / running +15 % of normal | in |
| +20% fly speed | player | levitation sideways and up +20 % of normal | in |
| +1 s levitation | player | +1 s (vanilla 3 s) | in |
| Shorter shield cooldown | player | −0.75 s, then 2/3 of the previous pick (−0.50, −0.33 …; D107); never below the up time + 0.5 s; not offered once a pick would take off < 0.1 s | in |
| +0.6 s shield | player | the shield stays up 0.6 s longer (D107); past the 0.5 s gap the cooldown grows with it | in |

- Wand upgrades live on the wands (Entangled Worlds syncs them); player upgrades are kept for the whole match and
  cleared by a new game. Player upgrades' tooltips show the real before → after numbers ("Max HP 175 → 250").
- **Upgrade pool editor:** the pool editor's **Upgrades** tab - the wand and the player upgrades as two lists, left
  click = in / out of the pool.

**Later (Phase 8, planned):** named wand-stat cards with rarities and mixed effects. Pick **1 of 5** cards
(`card_offer = 5`), each a small change to every wand the player carries **[Decided 2026-12-04]**.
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

- Lasts until **everyone clicks Ready**, at most **60 s** (`edit_window`) [Decided 2026-12-02].
- Everyone is in the shared waiting room (above): unbreakable walls, a statue per player that shows damage
  numbers, no damage between players.
- **Wand editing works everywhere, at any time [Decided 2026-12-06, D113]:** in the waiting room, during fights,
  while spectating - every player has the game's `EDIT_WANDS_EVERYWHERE` effect all the time, and closing the
  inventory sends your wands to the other games at once. The host's *Wand editing* setting can limit it to the
  waiting room again (the rule before 0.3.19, when it worked only in the window).
- Players can move spells between wands and inventory, and test-fire freely. Other players can't hurt them.
- A **Ready** button ends the window early once everyone has pressed it. **Since 0.3.21** a player's window starts as
  soon as their own picks are done (Ready counts from then); the 60 s countdown starts when the last player is done.
- **The end is announced [Decided 2026-12-07, D127]:** a chime 10 s before, then a tick and a big 5-4-3-2-1 for the
  last 5 seconds - so nobody is still dragging a spell when the next fight starts.

### 6.5 Loser bonus [Decided: losers get a bonus; Default: which bonus]

- Default `extra_spell_pick`: round losers pick **3** spells instead of 2. The amount is `loser_bonus_amount`.
- Other choices in the lobby:
  - `extra_card_pick`: two cards.
  - `extra_offer_per_category`: +1 spell shown in every category.
  - `reroll_token`: re-roll one offer.
  - `none`.
- In FFA every non-winner gets the bonus.
- There is no bonus in the opening phase.

### 6.7 Items in the spell draft [Decided 2026-12-07, D119, D125]

- The spell draft's last column, **Items**, offers as many items as a spell column (2) from the **host's item pool**
  (pool editor, Items tab; defaults in `tools/data/item_rules.json` - useful stones and flasks in, the useless,
  untested or game-breaking ones out, ambrosia / invisibility / worm pheromone banned). An item already drafted isn't
  offered again. **Taking an item counts as one of your picks**; items can't be frozen. (0.3.20 had a separate item
  pick after the upgrade; the user: "another column in the spell select portion of the draft phase, not its own round".)
- The item is in your inventory at once (try it in the test window) and **comes back, full, at every fight start**.
- **Two drafted items at most** (Noita's four item slots; the two flasks take the other two). Confirming more shows all
  of them - the ones you hold and the new ones: click the ones that go. At the deadline the oldest go.
- A new game clears them. Host setting `item_pick` switches the column off.

### 6.6 Timers [Default]

| Sub-phase | Default |
|---|---|
| Spell draft | 45 s |
| Perk pick | 25 s |
| Card pick | 25 s |
| Edit & test window | 60 s (`edit_window`), from when the last player is done picking |

Each pick's timer starts when that player reaches it (0.3.21). Expiry auto-picks at random; picking early moves you
straight on to your next pick.

## 7. Fights

### 7.1 Arenas [Decided: 1–2 screens, follow camera]

- **Size classes:** M = 640×360 (~1.5 screens) and L = 848×480 (~2 screens) are used in matches; XL = 1272×720
  (~3 screens, 2026-12-03) for grand showpiece maps (*Drowned Colosseum*, *Worldroot*). S = 420×240
  (single screen) is for tests. The camera follows each player, as in vanilla. The two orb maps are a wider 896×480.
  **[Decided 2026-12-05, D89]** The hard cap is one fresh fight spot, 1984×1184; *Flooding Grounds* is 1400×1000
  (tagged XL).
- **Structure:**
  - an unbreakable border ring (`nk_arena_wall`, durability 120000) including floor and roof;
  - a destructible interior of vanilla materials;
  - small hazards only (lava, acid and water pools), plus hazard orbs (below).
- **Avoid physics-body (box2d) materials:** EW doesn't sync them.
- **Fresh terrain every fight.** The arena is chosen by the host: `random_no_repeat` over the pool filtered by
  size tags and player count.
- Arenas are made by hand or generated by Claude; see `docs/ARENA_TOOLING.md`.
- **Hazard orbs [Decided 2026-12-03]:** glass orbs full of acid or lava in precarious spots (hanging from ceilings, on
  spires, under islands, half sunk into walls; never above a spawn). Any shot that chips the glass shatters the whole
  orb and the liquid floods the ground below: shoot one above a rival. Every fight starts with all orbs whole. Maps:
  *Acid Orchard* (open jungle, 10 acid orbs) and *Lava Lanterns* (volcanic hall, 10 lava orbs); arena tag `orbs`.
- **Arena turrets [Decided 2026-12-03]:** an arena can carry an enemy emplacement that fires on everyone during the
  fight. First one: *The Warden's Bowl* - the game's IT-Tankki (Hiisi rocket tank) on an unbreakable plinth at the
  bottom centre, immune, pinned, firing homing rockets that hunt for ~5 s, one every 2 s; the blasts dig terrain.
  Players spawn on an arc of ledges around it and fight while dodging its rockets. Arena tag `turret`.
  **[Decided 2026-12-04, D85]** It must threaten every player equally: every game runs its own copy, the host picks
  the target (the nearest fighter it can see) and every game fires the same rocket. Any future NPC hazard works the
  same way.
- **Saw spawners [Decided 2026-12-05, D86]:** an arena can launch the game's Giga disc from a spot and keep it
  bouncing off every wall for the whole fight at its own speed, with another one every 30 s (the arena sets it). First
  map: *Bouncing Saw Prism* (the user's sketch) - a diamond hall of Holy Mountain brick that only black holes, the
  Luminous drill and the biggest blasts break. A disc cuts whoever it passes; every player dodges the same discs.
- **Flooding Grounds [Decided 2026-12-05, D90-D96]** (the user's sketch, 1400×1000): a jungle floor with two spawns on
  the hilltops and two on the floor, five floating temple-brick platforms, two hollow ornate temple pipes from the side
  walls (CR-047: narrow - 34-42 px inside, room for a player and a bigger creature), a jungle bank over them (lowered
  with the pipes' tops: the gap under the mine is ~150-250 px), and a mine hanging from the ceiling with a big oil tank
  in its middle - temple brick above and below, wooden columns at the sides: burn or blast them and the oil pours down
  the shafts beside it and out through the slot between the mine's tips. CR-047: the mine's inside is generated like
  the Mines (D94: lumpy galleries that wander and change height, a tall hall, lofts up chimneys, doorways in its steps;
  the tips hang on rock pillars), with the Mines' own back wall and timber frames behind it. (CR-048's version from the
  game's own Mines tiles was played once and rolled back on 2026-12-06 - the user preferred this one; it is archived.)
  10 s after FIGHT! **chaotic polymorphine** gushes from both pipes and fills the jungle bottom
  by ~70 s (the floor spawns go under), then stops. On this map players **can be polymorphed** (a random creature, the
  game's full list, until 10 s after the last touch); a creature that dies is eliminated, kill credit to whoever did
  it. Two of the Mines' **hanging sea mines** hang under the mine's tips - the stepping stones up to its entrance and a
  bomb (a ~50 px blast that spills burning liquid); one use per fight; a blast in any game is a blast in every game.
  Arena tags `flood`, `polymorph`.
- **Spawns [Decided 2026-12-04, D82]:** every spawn has an open way to every other spawn - nobody ever has to dig out
  of where they start.
- **Heal fountains [Decided 2026-12-03]:** an arena can carry a fountain that rains the game's healing bolts onto a
  spot worth fighting over. First one: *The Healing Nexus* (the user's sketch) - an unbreakable stone font hangs from
  the ceiling of an overgrown cavern and rains onto the central mound. User choices: ~8 HP/s for a player standing in
  the middle of the stream (a lone weak starter can't out-damage it; stronger starters, two attackers or drafted damage
  can; Mod Settings → *Healing fountain*), steady from FIGHT! until sudden death, then it runs dry (the zone closes
  onto it). Bolts heal the first creature they touch, so whoever is higher in the stream catches more. Arena tag
  `fountain`.

- **Water pools [Decided 2026-12-07, D123]:** the designed arenas with little water of their own get two or three small
  basins of water on their floors (to put out fires), stamped over the arena right after it - the arenas' own files
  stay as they are.

### 7.2 Spawning & countdown [Default]

- The host assigns spawn slots: a seeded shuffle over the arena's spawn list, wrapping if players outnumber spawns.
- Each player is teleported, fully healed and cleansed, and has limited-use charges refilled and every wand's mana
  filled (2026-12-04: the Reservoir refills far too slowly to carry its mana from fight to fight).
- During the **3 s countdown** players have `PROTECTION_ALL` and controls locked. Everything unlocks on **FIGHT**.
- **Grace** (0.3.23, D130): a shield bubble surrounds each player from the fight start (the trip in, the loading, the
  countdown) until **3 s after FIGHT!** (the host's *Grace after FIGHT!*, 0 = off). In those seconds they take no
  damage but can move and shoot; their first shot ends it.

### 7.3 Death zone & sudden death [Decided 2026-12-02: shrinking zone]

- **Always on:** being outside the arena rectangle (plus a margin) deals damage that grows with distance. This
  backstops anything that escapes the walls.
- **Sudden death:** after `fight_time_limit` (180 s; 120 s until 0.3.15, user CR-047: "3 minutes instead of 2",
  D95) the safe zone shrinks to the arena centre over 30 s. The zone
  edge is drawn on screen. This anti-stalling rule is **core**, not optional: Noita players can dig in, hide in
  liquid and hover, which ROUNDS players can't.

### 7.4 Death, elimination & spectating [Default]

- The real player entity **never dies**: a real death triggers Noita's Game Over (and under Entangled Worlds its
  ghost takes the body). A fatal hit leaves 1 HP and means **eliminated** instead (outside a fight: healed).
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
- **Polymorph:** players get permanent polymorph protection, and polymorph spells are banned. **Exception [Decided
  2026-12-05, D90]:** an arena can allow polymorph (its liquids polymorph: *Flooding Grounds*); there the protection is
  lifted for its fights (a drafted perk's protection stays), the polymorph is the game's own, and a creature that dies
  is eliminated. The spells stay banned everywhere.
- **Flight:** vanilla levitation (3 s). Arenas have roofs.
- **No Holy Mountains, shops, gold, enemies or vanilla progression.**
- **Self-damage:** vanilla. Your own spells hurt you, and dying to yourself hands the fight to the others **[Decided]**.
- **Hits under Entangled Worlds [Decided 2026-12-06, D102]:** each player's own game decides whether he was hit (the
  shot is replayed there from where the shooter appears, about one ping late); other players' bodies on your screen
  are immortal. A hit that counted in the victim's game shows the shooter a **hit marker** - the damage rising over the
  victim. A hit seen without a number didn't count.
- **Effects a shot leaves on its target [Decided 2026-12-06, D101]:** the "personal" throwers (Personal Fireball
  Thrower, Lightning Caster, Tentacler, Gravity Field) follow the hit player's own game: every game shows exactly the
  ones his own game has, and each game decides its own player's damage from them.
- **Lighting:** fog of war off, Noita lighting kept, warm lamps inside arenas **[Decided]**. A Mod Setting offers
  fully bright or vanilla darkness.

### 7.6 Shield (block / parry) [Decided 2026-12-02]

- **Every player has it.** In fights, the shield key - **Q** by default since 0.3.28 (E in 0.3.27, the right mouse
  button before; Mod Settings > Shield (block) > *Shield key*: every player their own, from a list of keys and mouse buttons,
  D135) - raises the
  Shield perk's full-circle shield around you for **0.5 s**; then it is on **cooldown for 3 s**, counted from the
  press (both host settings; 0.3 s / 4 s until 0.3.18, D107; 0.75 s in 0.3.18-19, D118).
- **Reflect:** a projectile that reaches the raised shield flies **straight back** along the line it came in on and
  becomes yours: it can hurt whoever shot it - players and the sparring enemies alike - never you. Your own
  projectiles pass through. Two shields can bounce a shot back and forth.
- **Only the block takes shots over (0.3.30, D137):** the game's own shields (the Energy Shield spells, Projectile
  Energy Shield, the Shield perk) work as normal: they bounce shots off, but a bounced shot stays its shooter's (it
  keeps homing on the shield's bearer and can't hurt the player who fired it). The game would otherwise hand it to the
  bearer, as the block does.
- **No damage at all** while the shield is up (explosions, fire, melee included).
- **Throwing:** right click throws as usual. Only a player who puts the shield on the right mouse button can't
  throw flasks and wands **during fights**: a throw that winds up is cancelled, and anything thrown anyway is put
  straight back.
- **HUD:** a hotbar-style slot with the Shield perk icon under the hotbar: ready (key shown), raised, or the
  cooldown running out (seconds left).
- **Multiplayer:** a block is a network event; every client raises that player's shield on its own copy and reflects
  the projectiles it simulates, because Entangled Worlds replays shots everywhere and each client decides its own
  player's damage. Small timing differences between clients are possible.
- **Upgrades [Decided 2026-12-06, D98, D107]:** each *+0.6 s shield* and *shorter shield cooldown* pick changes your
  own shield (the block message carries its length). Cooldown picks take 0.75 s, then 2/3 of the previous one each
  time. The shield always drops for at least 0.5 s between blocks (or the host's own base gap if shorter): cooldown
  picks stop there and Duration picks lengthen the cooldown past it - never a permanent shield. **Since 0.3.20 all
  these numbers are host settings** (Mod Settings → Shield (block): up time, cooldown, Duration upgrade, Cooldown
  upgrade (first), Later cooldown upgrades, Shortest gap), from the next match on (D118).

### 7.7 Arena music [Decided 2026-12-06, D106]

- The host's game picks a song for every fight (each song once before any repeats) and everyone hears the same one,
  from FIGHT! until the fight ends (it fades out); a fight longer than its song goes on to the next one.
- The songs come from `music/` in the project, built into the mod's FMOD bank by `tools/audio/build_music.py` (FMOD
  Studio 2.01.05). They play on the game's own music bus at the game's music level, so Noita's Music volume applies.
- Each player's own settings (Mod Settings → Audio): **Music volume** (0 = off), Noita's own music in fights (faded
  out while a song plays, by default), the song title at the bottom, and a fallback playback through Noita's music
  system. A zip made with `package_mod.ps1 -NoMusic` has no songs; its players hear none.

### 7.8 Screen layout [Decided 2026-12-06, D110, D111]

GUI coordinates (640 × 360 at 16:9). Nothing of ours may cover another piece or the game's own HUD:

| Where | What |
|---|---|
| top left | Noita's hotbar; under it the shield tile (20, 50); the dev panel right under the tile at (22, 76), its frame in line with the tile's, 246 wide (folded: the fold button and its title) (D116) |
| top centre | the fight line (y 16) and the second line (y 27: countdown, spectating, watching); the orb rows from y 38 at a fight's start; FIGHT! under them; in the waiting room the waiting room panel (288 wide, y 24, from x 186 - right of the hotbar, and of the open dev panel; folded: its title row; under the open inventory's spell row at y 46, folded) instead (D117) |
| top right | Noita's bars and, under them at the edge, its perk and status icons; the kill feed right-aligned 64 px from the edge from y 62; **with the inventory open**: the fight line(s) right-aligned under the bars at y 55 (D115) |
| bottom centre | "Now playing"; the Tab scoreboard above it |
| bottom right | **with the inventory open**: the Tab scoreboard, right edge 108 px from the screen's (left of the perk names the game lists then) (D115) |
| centre | the orb board and the fades between fights; pick panels and the pool editor (the other panels fold or hide meanwhile) |

### 7.9 The mod's own perks [Decided 2026-12-07, D122]

In the perk pick like the game's perks (and synced by Entangled Worlds like them). The numbers are the host's (Mod
Settings → Custom perks, or the pool editor: right click the perk), fresh at every fight.

- **Monstrous Return:** once per fight, when you would be eliminated, you rise again as a random creature from the
  host's pool - the game's own polymorph: the creature's HP, its attacks. **The clock (0.3.31, D138):** the creature has
  **30 s** to take a life, and every player it knocks out of the fight adds **30 s** (host settings); when the time runs
  out you are out. When it dies you are out (the kill goes to whoever killed it). The creature counts as alive: if
  everyone else falls, it wins the fight; two creatures fight on until one is left. The pool (right click): the game's creatures with HP and a picture, the strongest in
  by default (`tools/data/creature_rules.json`); **Try** turns you into one for 10 s in the waiting room.
  The creature moves like you (your speed, jump, gravity and upgrades). If it flies (wizards, ghosts, skulls,
  drones...) you fly freely; otherwise you have your normal levitation (D129, for every polymorph). A comeback creature
  starts with the same **3 s grace** as a fight start (bubble, no damage, shooting ends it; D130).
- **Child of the Deep:** you never drown; in water (fresh, salt, swamp) you move about twice as fast; in water during
  a fight a tentacle (the game's Tentacles perk) lashes at every enemy within 90 px, each every 1.2 s. Each player's
  own game decides the hits on them: every game lashes from its copy of the perk holder at its own player.
- **Mending Sigil:** stand still and the Shield perk's shield rises around you while a big golden sigil (radius 100 px)
  is drawn outward under you; when it is complete (8 s) you heal to full, and it starts over. Moving or casting breaks
  it, hits don't. Every player sees the sigil.
- **Divine Intervention (0.3.24, D131):** once per fight, when you are eliminated, the game's holy bomb hangs where
  you fell (200 damage, 180 px, a crater). A ring of sparks shows its reach, and it goes off after 2 s (0.3.25; host setting). If its blast
  kills a player (solo test fights: a sparring enemy), you come back there with 50% of your max health and the 3 s
  grace bubble. A blow that turns the victim into their Monstrous Return creature counts. The fight's end waits for
  the bomb, so it also works when only one opponent is left: if it takes them, you win the fight. With Monstrous
  Return as well, the creature comes first, and the bomb drops when the creature dies.
- **Duck you! (0.3.25, D133):** when an enemy hurts you (another player, their creature or a creature - not your own
  spells, fire or poison ticks, falls, or the arena's turrets and saws), the game's Flock of Ducks flies at the nearest
  living enemy: three ducks that wobble, bounce and burst as usual, with the Homing spell's homing (each duck: 40 on
  the hit, 30 fire, a 60 burst). Then it recharges for 7 s (host settings: the cooldown, and the ducks' damage,
  10-300 %, which scales all three parts). Also while you are a creature.
- **Acid Reflux (0.3.29, D136):** every 10 s after FIGHT! you throw up a 3 s stream of real acid where you aim (a strong
  jet, about 60 px), with the game's own retching sound. You keep moving and shooting, and acid can't hurt you while you
  have the perk. Not while you are a creature. Host settings: how often, how long, how much.

## 8. Content rules

- **Spell pool:** `tools/data/spell_rules.json` → `docs/generated/spell_catalog.md`.
- **Perk pool:** `tools/data/perk_rules.json` → `docs/generated/perk_catalog.md`.
- **Item pool (0.3.20):** `tools/data/item_rules.json` → `docs/generated/item_catalog.md`.
- **Monstrous Return's creatures (0.3.20):** `tools/data/creature_rules.json` → `docs/generated/creature_catalog.md`.
- **Water pools in the arenas (0.3.20):** `tools/arena/add_pools.py` → `files/arenas/<id>/pools.lua`.
- **Arena palette:** `tools/arena/arena_palette.json` → `docs/generated/arena_palette.md`.
- **Arena materials:** `mods/noita_kilpakentta/files/materials/materials.xml`.

## 9. Lobby settings

The host edits these before a match; they are frozen once the match starts. The canonical list with defaults is
`files/scripts/core/config.lua` (`M.defaults`).

| Group | Settings (default) |
|---|---|
| Match | `points_to_win_round` (4; 1-6, also in the waiting room), `rounds_to_win_match_duel` (5), `rounds_to_win_match_ffa` (3), `draw_replays_fight` (true), `start_with_progression` (true) |
| Catch-up | `loser_bonus` (extra_spell_pick), `loser_bonus_amount` (1) |
| Loadout | `starting_hp` (100), `wand_preset` (standard), `starter_spell_mode` (mirrored_random), `starter_spell_pool` (LIGHT_BULLET, SPITTER, RUBBER_BALL, BOUNCY_ORB), `digger_spell` (DIGGER), `starting_flask` (none since 0.3.20), `fight_potions` (water_random; or water, off) |
| Spell draft | `draft_categories` (2 each), `spell_picks` (2), `opening_spell_picks` (3), `freeze_enabled` (true), `freeze_limit` (1), `freeze_penalty` (2), `tier_start` (1), `tier_step` (1), `tier_max` (6), `refill_limited_uses` (per_fight; also in the waiting room), `ignore_unlock_flags` (true) |
| Pools | the pool editor's Spells / Perks / Items / Upgrades tabs (Mod Settings `draft_pool`, `perk_pool`, `item_pool`, `upgrade_pool`, and Monstrous Return's `comeback_pool`: overrides of the rules) - the host's; guests see them read-only |
| Perks / cards | `perk_offer` (3), `perk_picks` (1), `card_offer` (5), `card_picks` (1), `card_rarity_weights` (1 / 0.4 / 0.1) |
| Timers | `timer_spell_pick` (45), `timer_perk_pick` (25), `timer_card_pick` (25) - each from when the player reaches it; `item_pick` (true: the spell draft's item column); `edit_window` (60, from the last player done), `countdown` (3), `fight_time_limit` (180), `sudden_death_close_time` (30) |
| Arenas | `arena_selection` (random_no_repeat), `arena_tags_any` (M, L) |
| Shield | `shield_window` (0.5 s), `shield_cooldown` (3 s), `shield_up_step` (0.6 s), `shield_cd_step` (0.75 s), `shield_cd_decay` (2/3), `shield_gap` (0.5 s) |
| Custom perks | `aquatic_speed_pct` (100), `aquatic_range` (90 px), `aquatic_every` (1.2 s), `aquatic_damage_pct` (100), `stillness_seconds` (8) - fresh every fight |
| Combat | `damage_multiplier` (1.0), `explosion_multiplier` (0.35), `levitation_seconds` (3.0), `polymorph_protection` (true), `wand_editing` (anywhere; or waiting_room) |

**Presets [Default]:**

| Preset | Settings |
|---|---|
| Standard | the table above |
| Quick | first to 3 rounds; timers 30/15/15/20 s; `tier_start` 2 |
| Chaos | `spell_picks` 3; `tier_start` 3; `card_offer` 6; `wand_preset` roomy |

## 10. Out of scope for v1 / later ideas

- **Teams (2v2):** team spawns, a friendly-fire filter (EW has a team setting), and team pick order.
- **On-block cards** (ROUNDS-style effects when you block) on top of the shield (§7.6).
- **Arena voting, card art and animations, sounds, translations.**
- **Re-implemented SAVING_GRACE / RESPAWN** for PvP, and random-spell spells once EW's RNG replay is verified.
- **Public Steam Workshop release** as Noita Kilpakenttä **[Decided: friends first, Workshop later]**.

## 11. Assumptions to confirm with the user

1. **Starter spell variety:** `mirrored_random` (same random starter for everyone each match) versus
   per-player random.
2. **Loser bonus type:** default +1 spell pick.
3. **Freeze penalty size:** 2 fewer spells shown next phase.
4. **Starting HP:** 100, with vanilla damage. If early fights feel too long, lower HP before raising damage.
5. **Opening progression phase:** everyone drafts once before fight 1.
