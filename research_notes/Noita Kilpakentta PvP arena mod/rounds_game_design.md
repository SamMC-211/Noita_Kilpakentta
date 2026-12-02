# ROUNDS (Landfall Games, 2021): gameplay loop, systems, community mods, and design lessons for a Noita PvP arena mod

Research date: 2026-12-01. How reliable the sources are: (a) Landfall's own pages (Steam store page, Steam announcements) are authoritative but give few numbers. (b) Two community sources supply most of the hard numbers. The first is a data-mined card spreadsheet, `stat.csv` in the bgkillas/round repo, which the ROUNDS fandom wiki links to. The second is a modder's notes on a Thunderstore page (VeryBalancedRoundsMod) that quote base values "read from the game's data". (c) Mod source code (RoundsWithFriends and Map Embiggener) re-implements or patches vanilla logic, and some of it is labeled "vanilla" in comments. (d) Wiki pages: rounds.fandom.com is small and partly opinion. rounds.wiki.gg could not be fetched (HTTP 401). The fandom wiki was read through its MediaWiki API. Launch-era guides (e.g., gameplay.tips) give pre-patch-1.05 values. Where values conflict, both are listed.

## 1. Match structure: points vs. rounds vs. match, between-point flow, who picks cards and when, FFA/teams, pick UI/timers, ties

### Takeaway
A vanilla ROUNDS match is a 1v1 "Arms Race" with three levels:
- A **point** is one fight. Each player has one life, and the last one alive wins the point.
- A **round** goes to whoever first wins **2 points**.
- The **match** goes to whoever first wins **5 rounds**.

Card picks work like this:
- Every player picks **1 starting card** at the beginning.
- After every *round*, never after a single point, the **round loser picks 1 of 5** randomly dealt cards. The winner gets nothing.
- A **new map loads after every point**.

The FFA/team mod (RoundsWithFriends) generalizes this: every player not on a round-winning team picks. Its FFA mode defaults to 2 points per round and 3 rounds per match.

### Cited Findings
- Store description: "Rounds is a 1v1 rogue-lite shooter where each round gets more intense"; "The losing player of each round unlocks upgrades to build a better counter to their opponent." — [Steam store page](https://store.steampowered.com/app/1557740/ROUNDS/)
- Wiki premise text, quoting the official description: "At the beginning, each player chooses a starting card. Then, each round consists of both players attempting to kill the other player, causing the survivor to gain a half-point. Once a person scores a full point, that round of the game ends, and the losing player … chooses one of 5 unique upgrades to create a better build to counter their opponent next round. This repeats until one of the players reaches 5 points, or when a person loses after collecting 5 cards." The same page claims "The round limit can be changed in the Steam version." — [Fandom: Rounds](https://rounds.fandom.com/wiki/Rounds)
  - The wiki's "half-point/full point" wording = the code's "point/round"; its "5 points" = 5 rounds.
- Cards are granted "upon the start of the game, or following round that the player did not presently win (for balance reasons)." — [Fandom: Cards](https://rounds.fandom.com/wiki/Cards)
- Cards can be picked "at the very start of the match or whenever a player loses 2 times in a row … creating a tug of war kind of dynamic"; "The player is only ever going to be able to pick a single card from a pool of max 5 cards each time." — [Fandom: Ability cards](https://rounds.fandom.com/wiki/Ability_cards)
  - "2 times in a row" is imprecise; see Inferences.
- RoundsWithFriends (RWF), a mod that re-implements the vanilla flow for N players, uses defaults `pointsToWinRound = 2, roundsToWinGame = 5`. — [RWFGameModeHandler.cs](https://github.com/olavim/RoundsWithFriends/blob/main/RoundsWithFriends/GameModes/RWFGameModeHandler.cs)
- RWF game-start flow:
  - It shows "LETS GOO!", loads a map, then calls `CardChoice.instance.DoPick(1, player.playerID, PickerType.Player)` for **every** player in pick order.
  - During each pick, `CardChoiceVisuals.instance.Show(player.playerID, true)` displays the picker's choice to everyone.
  - Then the battle starts. — [RWFGameMode.cs](https://github.com/olavim/RoundsWithFriends/blob/main/RoundsWithFriends/GameModes/RWFGameMode.cs)
- RWF point end: a point-visualizer sequence (~1 s wait), then `MapManager.instance.LoadNextLevel`, then players are revived on the new map. **No picks between points.** — [RWFGameMode.cs](https://github.com/olavim/RoundsWithFriends/blob/main/RoundsWithFriends/GameModes/RWFGameMode.cs)
- RWF round end:
  - Team points reset to 0 and the winner's round count goes up by 1.
  - The game checks whether anyone has reached `roundsToWinGame`. If so: "VICTORY!" and a rematch prompt.
  - Otherwise a win sequence plays and the next map loads. Then each player whose team is **not** in `winningTeamIDs` picks 1 card. — [RWFGameMode.cs](https://github.com/olavim/RoundsWithFriends/blob/main/RoundsWithFriends/GameModes/RWFGameMode.cs)
- Draws in RWF: if a point ends with no winning team (`winningTeamIDs.Count() == 0`), `PointOver` runs with no winners. No point is awarded and the game moves to the next map. — [RWFGameMode.cs](https://github.com/olavim/RoundsWithFriends/blob/main/RoundsWithFriends/GameModes/RWFGameMode.cs)
- RWF mode defaults:
  - FFA "Deathmatch": 2 points per round, **3 rounds** to win. Description: "Free For All Deathmatch. Last player standing wins." — [DeathmatchHandler.cs](https://github.com/olavim/RoundsWithFriends/blob/main/RoundsWithFriends/GameModes/DeathmatchHandler.cs)
  - "Team Deathmatch": 2 points per round, 5 rounds to win, "Last team standing wins." — [TeamDeathmatchHandler.cs](https://github.com/olavim/RoundsWithFriends/blob/main/RoundsWithFriends/GameModes/TeamDeathmatchHandler.cs)
- RWF pick order uses a `RoundRobinStrategy`:
  - Winning teams are skipped.
  - Within each losing team, the player order rotates every round, so a different teammate picks first.
  - The team order also rotates. — [PickOrder.cs](https://github.com/olavim/RoundsWithFriends/blob/main/RoundsWithFriends/Algorithms/PickOrder.cs)
- Pick dealing animation: "Change how long the delay between each card draw is … Vanilla default is 0.1 seconds." — [PickNCards README](https://github.com/pdcook/PickNCards)
- Pick timers come from mods, not vanilla:
  - Competitive Rounds' "Pick Phase Timer: A countdown timer during the pick phase. When it runs out, the player is forced to pick a random card of the five presented." — [CompetitiveRounds README](https://github.com/pdcook/CompetitiveRounds)
  - PickTimer: "Add a timer in the pick phase that stops people from going afk" (~358k downloads). — [Thunderstore ROUNDS package API](https://thunderstore.io/c/rounds/api/v1/package/)
- Match-point tie-breaks: Competitive Rounds' "Win By Two Rounds / Points: When enabled, ties at match point must be broken by winning two rounds (or points) in a row." — [CompetitiveRounds README](https://github.com/pdcook/CompetitiveRounds)
- Hand generation bug: the vanilla `CardChoice.SpawnUniqueCard` "would not properly check if the `allowMultiple` or `blacklistedcategories` fields of a card should have prevented it from being offered". The method was also recursive "with no garunteed exit". — [CardChoiceSpawnUniqueCardPatch](https://github.com/Rounds-Modding/CardChoiceSpawnUniqueCardPatch)
- Rarity weights:
  - "The default rarities of Common, Uncommon, and Rare are 66.67%, 26.67% and 6.67% respectively." — [Deck Customization README](https://github.com/pdcook/DeckCustomization)
  - RarityLib: "relativeRarity … (Common is 1, Rare is 0.1)". — [RarityLib README](https://github.com/Tess-y/RarityLib)
- Match length: "Each game lasts about 10 minutes" (paraphrased by the fetch tool). — [Gfinity, 2026-07-24](https://www.gfinityesports.com/article/i-hate-1v1-competitive-games-but-rounds-is-the-unhinged-exception)
- A 2026 ranked mod's FFA rules: "last player standing takes the half point, first to 5 points wins"; "Simultaneous card picks (no 10-player pick queue)"; "rolling 5-card deck cap". — [Sid's Competitive Rounds (Thunderstore)](https://thunderstore.io/c/rounds/p/Team_Sid/SidsCompetitiveRounds/)

### Inferences
- **Card count ceiling in vanilla 1v1:** 1 starting card + 1 per round lost. The match ends on the 5th round win, so a player gets picks for at most 4 lost rounds. That makes 5 cards maximum each; a 5–4 final means both hold 5 cards. This matches the wiki's "loses after collecting 5 cards". At 4–0 the leader has 1 card and the trailer has 5.
- **Match length bounds:** at least 5 rounds × 2 points = 10 points (10 maps); at most 9 rounds × 3 points = 27 points.
- **What "lose twice" means:** the round loser is whoever the opponent beats to 2 points, which is not necessarily 2 losses in a row (2–1 rounds exist).
- **FFA in RWF:** every non-winner picks, so a round winner falls one card behind each of N−1 opponents. That is a much stronger anti-leader effect than in 1v1.
- **Per-card offer odds:** the per-card weights work out to Common 1.0, Uncommon 0.4, Rare 0.1 (26.67/66.67 = 0.4). With 17 common, 33 uncommon and 17 rare vanilla cards, each offered slot is about 53% common, 41% uncommon and 5% rare. The chance of at least one rare in a 5-card hand is about 24%. This assumes independent weighted draws without duplicates and is approximate.
- **Pre-fight countdown:** RWF contains commented-out code: a "3, 2, 1" countdown at 0.5 s steps, then "FIGHT". This looks copied from vanilla Arms Race, so vanilla probably had (or has) a ~1.5 s countdown before each fight. Weak inference.
- **Transition times:** from RWF's waits, the gap between points is roughly 1.5–2 s. Round transitions add the pick phase, which has no time limit in vanilla.

### Gaps
- How vanilla (not RWF) scores simultaneous deaths was not confirmed.
- Whether vanilla Steam really lets players change rounds-to-win (the wiki claim) is unverified. The SetRounds mod (~1.0M downloads) suggests it was not possible, at least historically.
- The exact pick-UI controls and timers in vanilla were not documented. "No vanilla timer" is inferred from mods that add one.
- I found no point time-limit or sudden death in vanilla.

## 2. Base player/gun stats, movement, knockback, out-of-bounds

### Takeaway
Base values, from modder notes based on game data:
- **100 HP** and **55 damage per bullet**, so a kill takes 2 hits.
- A **3-round magazine** and **0.3 s between shots**.
- **4 s block cooldown**.
- **One jump**, usable from the ground or in the air.

Screen edges act as damaging walls. Touching one deals **51 damage** and knocks you back inward; blocking at that moment negates the damage and launches you harder (a "shield bounce"). The base reload time and the movement/jump numbers were not found.

### Cited Findings
- Vanilla baselines, from the VeryBalancedRoundsMod modder notes:
  - Health ~100 ("health ~100"); bullet damage ~55 ("bullet 55").
  - Attack speed "0.3s between shots"; ammo 3; block cooldown 4 s.
  - Player gravity 1000 and bullet gravity 1, "both read from the game's data".
  - Ammo clamp `Mathf.Clamp(maxAmmo, 1, 90)`. "Total gun damage has a floor of 0.25x."
  - Bullet radius: `damage^0.85 / 400 + 0.3 + size`.
  - "`Gun.attackSpeed` is a cooldown, not a rate … Bigger is slower."
  - Block cooldown is "`(cooldown + cdAdd) * cdMultiplier`" with "no floor". `Gun.reloadTimeAdd` is additive.
  - Card setup multipliers: "2f doubles, 0.5f halves".
  - Vanilla bugs: "Vanilla ROUNDS has a `Gun.unblockable` flag but never reads it"; "Vanilla never resets player gravity between games."
  - — [VeryBalancedRoundsMod (Thunderstore)](https://old.thunderstore.io/c/rounds/p/SigmaCharple/VeryBalancedRoundsMod/)
- "By default, you have 3 ammo, and deal enough damage to remove about 60% of an opponents health." — [Fandom: Moveset](https://rounds.fandom.com/wiki/Moveset)
- Jump: "The player has a jump which can be stored up to one. It can be used either on the ground or in the air, but jumping off the ground will not allow you to jump in the air. The one jump will be restored upon touching the ground." — [Fandom: Moveset](https://rounds.fandom.com/wiki/Moveset)
- Shield bouncing: "If you perform a shield right before hitting one of the 4 edges of the screen instead of taking damage, you instead will be reflected against the edge and will be launched … used at the bottom of the map … to gain tons of height." — [Fandom: Moveset](https://rounds.fandom.com/wiki/Moveset)
- Out-of-bounds code, in a branch commented "vanilla out of bounds damage":
  - Every 0.1 s while outside the bounds, the game checks for a block.
  - If the player is blocking, it calls `ShieldOutOfBounds`, sets velocity to zero, and applies an impulse of `400 × launchCorrection × mass` inward.
  - Otherwise it applies an impulse of `200 × … × mass` and calls `TakeDamage(51f …)`.
  - `launchCorrection` uses `(maxX−minX)/71.12f` and `(maxY−minY)/40f` and "makes sure we almost always launch about 60% of the map size".
  - An "almost out of bounds" warning plays first.
  - — [Map Embiggener OutOfBoundsHandlerPatch.cs](https://github.com/pdcook/MapEmbiggener/blob/HEAD/Patches/OutOfBoundsHandlerPatch.cs)
- Edge deaths count as a thing: an achievement "Accidental Winner: Win 10 rounds by your opponent falling out" was added in Nov 2024. — [Steam announcement 2024-11-26](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/1783872412144380)
- Knockback: Thruster bullets "can immobilize or even kill a player by smashing them into the borders"; stacking Thrusters "gives the thruster more thrust". — [Fandom: Thrusters](https://rounds.fandom.com/wiki/Thrusters)
- Vanilla physics/stat bugs that mods patch:
  - PlayerJumpPatch ("erroneous PlayerJump.Jump").
  - LegRaycastersPatch ("physics issues for small players").
  - Grow_Patch ("Grow's power to depend on framerate").
  - ResetAttackCooldownPatch ("attack-cooldown to persist between rounds, points, and death").
  - GravityPatch and RegenerationPatch (stats persisting between games).
  - StopShootingYoureDead ("bursts and blocking persisting between rounds").
  - — [Thunderstore ROUNDS package API](https://thunderstore.io/c/rounds/api/v1/package/)

### Inferences
- **Time to kill:** at base it takes 2 hits, so a perfect double-tap kills in ~0.3 s.
- **Reload as the vulnerability:** with 3 shots per magazine, you can miss once and still kill before reloading. The reload window is the main vulnerability, which makes bait-the-block / bait-the-magazine play central.
- **Edges are lethal:** an edge hit (51) is just over half of base HP, so two edge contacts kill an un-upgraded player. HP cards indirectly make edges safer, while knockback cards (Thruster, Shockwave) turn edges into kill zones.
- **Map size:** the 71.12 × 40 normalization constants suggest a vanilla playfield of roughly 71 × 40 world units (16:9, single screen).
- **Stacking:** stats stack multiplicatively. HP, damage and shot-cooldown are stored as multipliers in the data-mined sheet (e.g., Tank ×2 with Huge ×1.8 gives 360 HP), while ammo, reload-add and block-add are additive. Moderate confidence.

### Gaps
- Base reload time, block active-window length, run speed, jump height/impulse, and wall interactions (wall-jump or wall-slide rules) were not found in accessible sources. The fandom wiki and wiki.gg blocked direct fetches, and no public decompile was found.
- Base projectile speed in absolute units was not found.

## 3. Block mechanic

### Takeaway
Block is the second core verb:
- It gives a brief immunity window that **deflects bullets back**.
- It is on a **4 s cooldown** at base.
- It does **not** stop damage-over-time.
- It can negate edge damage (a shield bounce).

About a quarter of all vanilla cards (17 of 67) are on-block triggers, and 4 more manipulate the block itself. That makes "block builds" a full alternative to gun builds.

### Cited Findings
- "Shielding allows you to temporarily gain immunity from bullets. Any shots will be deflected back. This has a cooldown on it which is factored by certain cards. Blocking will not stop damage over time cards like poison from harming you." The same page advises blocking early, since "shielding may not work if you shield right before a bullet hits you". — [Fandom: Moveset](https://rounds.fandom.com/wiki/Moveset)
- Base cooldown 4 s; cooldown formula `(cooldown + cdAdd) * cdMultiplier` with no floor; the vanilla `Gun.unblockable` flag is never read, so in practice all bullets are blockable. — [VeryBalancedRoundsMod](https://old.thunderstore.io/c/rounds/p/SigmaCharple/VeryBalancedRoundsMod/)
- Edge interaction: if `block.IsBlocking()` while out of bounds, there is no damage and a stronger launch. — [Map Embiggener OutOfBoundsHandlerPatch.cs](https://github.com/pdcook/MapEmbiggener/blob/HEAD/Patches/OutOfBoundsHandlerPatch.cs)
- Block-modifying cards:
  - Most block cards add "+0.25s Block cooldown". Supernova and Shields Up add +0.5 s.
  - Defender and Teleport cut block cooldown by 30%.
  - Echo: "Blocking triggers another, delayed block".
  - Shield Charge: "Blocking launches you forward and gives you a second automatic block upon ending the charge".
  - Shields Up: "Firing your last bullet triggers a block. Disabled continuous reloading."
  - Refresh: "You get block back when dealing damage"; the wiki notes it "has a hidden cooldown".
  - Tactical Reload: "Blocking reloads your weapon".
  - Empower: "Blocking increases the damage and speed of your next shot. The shot also triggers any on block abilities where it lands."
  - — [Fandom: All Cards](https://rounds.fandom.com/wiki/All_Cards); [stat.csv](https://github.com/bgkillas/round/blob/master/stat.csv)
- Abyssal Countdown: after standing still long enough, the card produces "repeated blocks with no cooldown. These blocks trigger your on-block effects and can effectively make you invincible. Moving will reduce the countdown at the same rate that standing still charges it." Its stats line is "Standing still triggers repeated blocks for 10 seconds". — [Fandom: Abyssal Countdown](https://rounds.fandom.com/wiki/Abyssal_Countdown)
- On-block effects stack with multi-blocks: "if the player uses the card Bombs Away, which causes the player to release 6 bombs nearby when the player blocks, and Echo … these cards will synergize to let the player release 12 bombs." — [Fandom: Rounds](https://rounds.fandom.com/wiki/Rounds)
- Block bugs patched by mods: BlockForcePatch ("some block stats not working properly"); StopShootingYoureDead ("blocking persisting between rounds"). — [Thunderstore ROUNDS package API](https://thunderstore.io/c/rounds/api/v1/package/)

### Inferences
- **The core mind game:** the magazine of 3 against a 4 s block creates a read. Shoot to bait the block, then punish during the cooldown. Or block the last shots of a magazine to trigger on-block cards. A fan-made guide (shapes.inc, low reliability) surfaced in search described the same bait-the-clip pattern.
- **Block builds:** almost all on-block cards bundle +25–50% HP, so block builds are inherently tanky. This gives players with weaker aim a viable archetype.
- **Multi-trigger cards are the force multipliers:** Echo, Shield Charge, Abyssal Countdown, Empower and Radar Shot multiply every other on-block card. This is the same "trigger × payload" structure as Noita's wand triggers and modifiers.

### Gaps
- Block duration (window length), whether reflected bullets change owner or keep their damage, and whether block stops explosions or area effects were not found.

## 4. Card catalog: all 67 vanilla cards with stats, rarity, theme and category; synergies and degenerate builds

### Takeaway
Vanilla has **67 cards** (the Steam store says "65+"): 17 Common, 33 Uncommon, 17 Rare, across **9 colour themes**. Nearly every card trades a large upside for a small universal tax (+0.25 s or +0.5 s to reload or block cooldown). The six functional families are:
- gun-stat trades
- bullet behaviours
- on-block triggers
- block economy
- HP/sustain/auras
- movement/tempo

There are **no curse cards in vanilla**; curses come from mods. The in-game stat text uses inconsistent percentage conventions.

### Cited Findings
- **Sources for the tables below:** the in-game text (post-1.05) comes from [Fandom: All Cards](https://rounds.fandom.com/wiki/All_Cards). The data-mined values come from [bgkillas stat.csv](https://github.com/bgkillas/round/blob/master/stat.csv), whose columns are AMO+, DMG\*, RLD+, RLD\*, ATKSPD\*, BULLETSPEED\*, BOUNCE+, BULLETS+, SPRD+, HP\*, LFST+, BLK+ and BLK\*. Launch-era values are from [gameplay.tips](https://gameplay.tips/guides/10273-rounds.html). Changes come from [patch 1.05, 2021-04-11](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/4117954073009758826).
  - Abbreviations: "shot-cd" is the time between shots; ×2 = half the fire rate. Themes: Yellow=FirepowerYellow, Red=DestructiveRed, Blue=DefensiveBlue, White=TechWhite, Purple=EvilPurple, Cold=ColdBlue, Pink=MagicPink, Green=PoisonGreen, Brown=NatureBrown.
- **Card count, store claims and rarity display:** the fandom table lists 67 cards "present within a vanilla installation". Steam says "65+ unique powerups" and "over 11.2 million different powerup combinations". Rarity is shown by the corner triangles: none = Common, blue = Uncommon, magenta = Rare.
  - — [Fandom: All Cards](https://rounds.fandom.com/wiki/All_Cards); [Steam](https://store.steampowered.com/app/1557740/ROUNDS/); [Fandom: Cards](https://rounds.fandom.com/wiki/Cards)
- **Display conventions (from comparing in-game text with stat.csv):**
  - "-100% HP" on Glass Cannon is HP ×0.5.
  - "-150% ATKSPD" on Careful Planning is shot-cd ×2.5.
  - "-25% ATKSPD" on Tank is ×1.25.
  - "+1000% ATKSPD" on Spray is shot-cd ×0.0909.
  - Phoenix's "-35% HP" is ×0.65, so that one is linear.
  - — [stat.csv](https://github.com/bgkillas/round/blob/master/stat.csv); [Fandom: All Cards](https://rounds.fandom.com/wiki/All_Cards)
- **Theme naming:** "Every card in ROUNDS has a theme, easily identified by the border color of the card … in the vanilla game, Echo is 'Destructive Red' whereas multiple members of the community have agreed it 'should' be 'Defensive Blue.'" — [Deck Customization README](https://github.com/pdcook/DeckCustomization)

#### A. Gun-stat trade cards (14)
| Card | Rar | Theme | In-game stat text | Data-mined | Notes |
|---|---|---|---|---|---|
| Barrage | U | Yellow | +4 Bullets, +5 Ammo, −70% DMG, +0.25s reload | ammo+5, dmg×0.3, proj+4, spread+0.13, rld+0.25 | volley |
| Buckshot | U | Red | +4 Bullets, +5 AMMO, −60% DMG, +0.25s reload | ammo+5, dmg×0.4, proj+4, spread+0.5, speed×3.5 (hidden), rld+0.25 | modder notes: "drag 10, bullets removed after 0.2s", so short range ([VeryBalanced](https://old.thunderstore.io/c/rounds/p/SigmaCharple/VeryBalancedRoundsMod/)) |
| Burst | C | Yellow | +2 Bullets (in sequence), +3 AMMO, −60% DMG, +0.25s | ammo+3, dmg×**0.6**, spread+0.04, rld+0.25 | CSV ×0.6 conflicts with the "−60%" text (which implies ×0.4); unresolved |
| Spray | U | Yellow | +1000% ATKSPD, +12 AMMO, −75% DMG, +0.25s | ammo+12, dmg×0.25, shot-cd×0.0909, spread+0.1, rld+0.25 | launch guide notes a "hidden accuracy penalty" |
| Combine | C | Yellow | +100% DMG, −2 AMMO, +0.5s | ammo−2, dmg×2, rld+0.5 | |
| Careful Planning | U | Yellow | +100% DMG, −150% ATKSPD, +0.5s | dmg×2, shot-cd×2.5, rld+0.5 | was −100% ATKSPD at launch; changed in 1.05 |
| Wind Up | C | Yellow | +100% bullet speed, +60% DMG, −100% ATKSPD, +0.5s | dmg×1.6, shot-cd×2, speed×2, rld+0.5 | |
| Fastball | C | Yellow | +250% bullet speed, −50% ATKSPD, +0.25s | speed×3.5, shot-cd×1.5, rld+0.25 | |
| Quick Shot | C | Yellow | +150% bullet speed, +0.25s | speed×2.5, rld+0.25 | |
| Fast Forward | C | Yellow | "Bullets keep the default trajectory", +100% projectile speed, +30% reload speed | rld×0.7 | |
| Steady Shot | C | Yellow | +40% HP, +100% bullet speed, +0.25s | HP×1.4, speed×2, rld+0.25 | |
| Quick Reload | U | Yellow | −70% reload time | rld×0.3 | |
| Glass Cannon | U | Yellow | +100% DMG, −100% HP, +0.25s | dmg×2, HP×0.5, rld+0.25 | |
| Big Bullet | C | Yellow | "Bigger bullets", +0.25s | rld+0.25 | |

#### B. Bullet-behaviour cards (19)
| Card | Rar | Theme | In-game text / stats | Data-mined | Notes |
|---|---|---|---|---|---|
| Bouncy | U | Red | +2 bounces, +25% DMG, +0.25s | bounce+2, dmg×1.25, rld+0.25 | missing from launch-era guide |
| Mayhem | U | Red | +5 bounces, −15% DMG, +0.5s | bounce+5, dmg×0.85, rld+0.5 | |
| Ricochet | U | Yellow | "Bullets lose half of their speed when they bounce", +2 bounces, +25% ATKSPD, +0.25s | bounce+2, shot-cd×0.75, rld+0.25 | |
| Trickster | R | Red | "Bullets deal 80% more DMG per bounce", +2 bounces, −20% DMG, +0.5s | bounce+2, dmg×0.8, rld+0.5 | wiki: the bonus is capped at the bounces Trickster itself grants |
| Target Bounce | U | White | "Bullets aim for visible targets when bouncing", +1 bounce, −20% DMG, +0.25s | bounce+1, dmg×0.8, rld+0.25 | |
| Homing | U | White | "Bullets home towards visible targets", −25% DMG, −50% ATKSPD, +0.25s | dmg×0.75, shot-cd×1.5, speed×0.7 (hidden) | |
| Sneaky | U | White | "Bullets avoid the ground", +0.25s | rld+0.25 | |
| Remote | R | White | "Steer bullet with right stick / mouse", −40% bullet speed, +0.25s | speed×0.6, rld+0.25 | wiki: counter by rushing the shooter |
| Drill Ammo | R | Yellow | "+7m Bullets drill through walls", +0.25s | rld+0.25 | wiki: "Good for hiding or killing hiders" |
| Grow | U | Yellow | "Bullets get more damage over time when travelling", +0.25s | rld+0.25 | 1.05: full damage at 40 m (was 30 m), max +160% (was +180%); damage depended on framerate until Grow_Patch |
| Explosive Bullet | U | Red | "Bullet explodes on impact", −100% ATKSPD, +0.25s | shot-cd×2, rld+0.25 | |
| Timed Detonation | C | Red | "Bullets spawn bombs that explode after half a second", −15% DMG, +0.25s | dmg×0.85, rld+0.25 | |
| Toxic Cloud | R | Green | "Bullets spawn a poison cloud on impact. Clouds deal damage and slow.", −20% ATKSPD, +0.5s | shot-cd×1.2, rld+0.5, dmg×0.75 | 1.05 "Removed the −25% dmg stat"; the CSV still lists ×0.75, so it is unclear whether the effect or only the text was removed |
| Poison | C | Green | "Bullets deal damage over 3 seconds", +70% DMG, +30% reload speed, −1 ammo | ammo−1, dmg×1.7, rld×0.7 | 1.05: +60%→+70% and −1 ammo added |
| Parasite | U | Purple | "Bullets deal damage over 5 seconds", +50% life steal, +25% HP, +25% DMG, +0.25s | dmg×1.25, HP×1.25, lifesteal+0.5, rld+0.25 | 1.05: HP 30%→25% |
| Cold Bullets | C | Cold | +70% bullet slow, +0.25s | rld+0.25 | 1.05: "now stack past just the first 2" |
| Dazzle | C | Pink | "Bullets stun the opponent multiple times", +0.25s | rld+0.25 | 1.05: duration +25% |
| Thruster | U | White | "Bullets have thrusters that push targets", +0.25s | rld+0.25 | knockback/pinning; see section 2 |
| Demonic Pact | R | Purple | "Shooting costs 10HP. Removes shooting cooldown", +9 bullets, +2 splash DMG, +0.25s | ammo+9, shot-cd×0.025, rld+0.25 | DemonicPactPatch: "breaks certain cards after a rematch" |

#### C. On-block trigger cards (17)
| Card | Rar | Theme | In-game text / stats | Data-mined | Notes |
|---|---|---|---|---|---|
| Bombs Away | U | Red | "Spawn a bunch of small bombs around you when you block", +30% HP, +0.25s block cd | HP×1.3, blk+0.25 | 6 bombs; 12 with Echo |
| Echo | U | Red | "Blocking triggers another, delayed block", +30% HP, +0.25s block cd | HP×1.3 | multiplies all on-block cards |
| EMP | U | White | "Blocking spawns a ring of slowing projectiles", +30% HP, +0.25s | HP×1.3, blk+0.25 | launch guide: weakens projectiles |
| Empower | U | White | next shot gains damage and speed and triggers on-block abilities where it lands, +0.25s | blk+0.25 | wiki: Empower + Teleport works like an "enderpearl" |
| Frost Slam | C | Cold | "Slows enemies around you when you block", +30% HP, +0.25s | HP×1.3, blk+0.25 | |
| Healing Field | C | Brown | "Blocking creates a healing field", +30% HP, +0.25s | HP×1.3, blk+0.25 | 1.05: activation 2 s→1.5 s |
| Implode | U | White | "Blocking pulls enemies towards you", +50% HP, +0.25s | HP×1.5, blk+0.25 | |
| Overpower | U | Red | "Deal 15% of your max HP to enemies around you when you block", +30% HP, +0.25s | HP×1.3, blk+0.25 | scales with HP cards |
| Radar Shot | U | White | "Blocking scans the area for enemies. You automatically shoot any enemy found.", +30% HP, +0.25s | HP×1.3, blk+0.25 | launch guide: ~5 m radius |
| Saw | R | Red | "Blocking spawns a saw around you for a short while", +30% HP, +0.25s | HP×1.3, blk+0.25 | launch guide: 2 s, 100 total damage |
| Shield Charge | U | Blue | dash forward plus a second automatic block at the end, +0.25s | blk+0.25 | 1.05 fixed charge range scaling with HP |
| Shockwave | U | White | "Blocking pushes enemies away", +50% HP, +0.25s | HP×1.5, blk+0.25 | |
| Silence | U | Pink | "Blocking silences enemies nearby", +25% HP, +0.25s | HP×1.25, blk+0.25 | |
| Static Field | U | Cold | "Blocking creates a field that slows and deals damage", +0.25s | blk+0.25 | |
| Supernova | R | Red | "Spawns a field that pulls enemies in and stuns after a while", +50% HP, +0.5s | HP×1.5, blk+0.5 | |
| Tactical Reload | R | White | "Blocking reloads your weapon", +0.25s | blk+0.25 | |
| Teleport | R | Red | "Blocking teleports you forward", −30% block cd | blk×0.7 | wiki: "Goes through objects"; TeleportPatch fixes several issues |

#### D. Block-economy cards (4)
| Card | Rar | Theme | In-game text / stats | Data-mined | Notes |
|---|---|---|---|---|---|
| Defender | U | Blue | −30% block cd, +30% HP | HP×1.3, blk×0.7 | launch guide had the sign wrong |
| Shields Up | R | Blue | "Firing your last bullet triggers a block. Disabled continuous reloading.", +0.5s reload, +0.5s block cd | rld+0.5, blk+0.5 | wiki: with Tactical Reload it is "overpowered as hell" |
| Refresh | R | White | "You get block back when dealing damage" | — | hidden cooldown (wiki) |
| Abyssal Countdown | R | Purple | "Stand still to summon dark powers" | — | repeated no-cooldown blocks for 10 s (wiki); 1.05: "Decreased time to trigger … and increased its duration" |

#### E. HP / sustain / aura cards (10)
| Card | Rar | Theme | In-game text / stats | Data-mined | Notes |
|---|---|---|---|---|---|
| Huge | C | Blue | +80% HP | HP×1.8 | |
| Tank | C | Blue | +100% HP, −25% ATKSPD, +0.5s | HP×2, shot-cd×1.25, rld+0.5 | |
| Leech | C | Blue | +75% life steal, +30% HP | HP×1.3, lifesteal+0.75 | 1.05 changed the wording from "bullet life steal" to "life steal" |
| Decay | U | Purple | "Damage done to you is dealt over 4 seconds", +50% HP | HP×1.5 | |
| Phoenix | R | Blue | "Respawn once on death", −35% HP | HP×0.65 | RespawnPatch: "players getting less respawns than they should" |
| Pristine Perseverance | R | Blue | "+400% HP when above 90% HP" | — | launch guide said "+400 HP" |
| Brawler | U | Blue | "+200% HP 3s after dealing DMG" | — | launch guide said "+200 HP" |
| Lifestealer | R | Purple | "Steal hp from your opponent when near", +25% HP | HP×1.25 | 1.05: steal amount 8→4 |
| Chilling Presence | R | Cold | "Slightly slow nearby enemies", +25% HP | HP×1.25 | |
| Radiance | R | Red | "Spawn damaging sun waves when reloading. The rate increases during the reload sequence.", +30% HP | HP×1.3 | |

#### F. Movement / tempo cards (3)
| Card | Rar | Theme | In-game text / stats | Data-mined | Notes |
|---|---|---|---|---|---|
| Chase | U | Red | "+60% movement when moving towards the opponent", +30% Health | — | wiki: needs line of sight |
| Taste of Blood | U | Red | "+50% movement speed 3s after dealing DMG", +30% life steal | lifesteal+0.3 | |
| Scavenger | U | Purple | "Dealing damage reloads your weapon", +0.5s reload | rld+0.5 | |

- **Sources for the notes columns:** [Fandom: All Cards](https://rounds.fandom.com/wiki/All_Cards) (strategy column); [Thunderstore package API](https://thunderstore.io/c/rounds/api/v1/package/) (patch mods); [patch 1.05](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/4117954073009758826).
- **Launch-era differences:** a launch guide listed 65 cards, without Bouncy and Homing. It gave pre-1.05 values such as Careful Planning −100% ATKSPD, Poison +60% DMG and Parasite +30% HP. — [gameplay.tips](https://gameplay.tips/guides/10273-rounds.html)
- **Synergies and "degenerate" builds reported by the community** (opinions):
  - Bombs Away + Echo = 12 bombs per block. — [Fandom: Rounds](https://rounds.fandom.com/wiki/Rounds)
  - From the wiki strategy column — [Fandom: All Cards](https://rounds.fandom.com/wiki/All_Cards):
    - Shields Up + Tactical Reload: "overpowered as hell".
    - Buckshot + 3× Fast Forward: "the best build".
    - Grow: "Best card by far, shoot into the sky for max damage".
    - Phoenix: "VERY annoying to fight against".
    - Overpower is amplified by Huge or Tank; Pristine Perseverance "Works well with overpower or lifesteal".
    - Radiance + Scavenger, Taste of Blood or Brawler is a "deadly combo".
    - Abyssal Countdown + any block card or Teleport/Frost Slam; Abyssal Countdown + Glass Cannon to hold angles.
    - Spray + Combine; Demonic Pact + Combine or Careful Planning; Poison + Scavenger; Homing + Thruster.
    - Glass Cannon: "Beware the spray and homing".
  - "Toxic poison, homing missiles, and giant bouncing bullets … that combo was OP." — [Gfinity](https://www.gfinityesports.com/article/i-hate-1v1-competitive-games-but-rounds-is-the-unhinged-exception)
  - Landfall's CEO "said this [Abyssal Countdown] was his least favorite card". This is wiki trivia and unverified. — [Fandom: Abyssal Countdown](https://rounds.fandom.com/wiki/Abyssal_Countdown)

### Inferences
- **Family sizes:** 14 gun-stat, 19 bullet-behaviour, 17 on-block, 4 block-economy, 10 HP/sustain/aura, 3 movement/tempo. Gun and bullet cards (33) roughly balance block and HP cards (31), which gives two parallel build paths.
- **Theme counts:** Firepower Yellow 16, Destructive Red 15, Tech White 12, Defensive Blue 9, Evil Purple 6, Cold Blue 4, Magic Pink 2, Poison Green 2, Nature Brown 1.
- **Rarity:** big rule-changing effects (Phoenix, Teleport, Supernova, Remote, Drill Ammo, Demonic Pact, Trickster) are Rare (weight 0.1). Pure numeric stats are Common or Uncommon.
- **The universal tax:** +0.25 s or +0.5 s to reload or block cooldown on nearly every card acts as a built-in soft cap. Each card makes the next one slightly costlier to exploit. HP bundled on block cards keeps block builds alive long enough to use the block.
- **Degenerate patterns cluster around:**
  - (a) multiplying triggers: Echo, Shield Charge, Abyssal Countdown and Empower multiply the payloads of the other on-block cards;
  - (b) loops that refund resources: Shields Up + Tactical Reload, Scavenger, Refresh;
  - (c) multiplicative damage stacking: Glass Cannon × Combine × Careful Planning gives ~8× damage, about 440 per bullet;
  - (d) HP-scaling payloads: Overpower with Tank/Huge/Pristine Perseverance.
- **Overpower example:** Overpower + Tank + Huge gives 100 × 1.3 × 2 × 1.8 ≈ 468 HP, so each Overpower block deals ~70 damage, more than one base bullet (55). Echo doubles that per block press. This assumes HP multipliers stack multiplicatively.
- **Readability:** stat text is short, but it understates or misstates the real multipliers. Card text clarity was tolerated because each player only ever has ≤5 cards.

### Gaps
- Exact numbers for effect cards (Saw damage in the current version, Radiance damage, Static Field damage and slow values, Dazzle stun duration, Healing Field heal rate, Phoenix respawn rules) were not found beyond launch-era guide figures.
- The Burst ×0.6 vs "−60% DMG" conflict and the Toxic Cloud hidden ×0.75 remain unresolved.

## 5. Maps: count, size, objects, hazards, out-of-bounds, rotation, map editors

### Takeaway
ROUNDS ships **70+ single-screen 16:9 maps**, and a fresh one loads every point. They are built from a small vocabulary:
- static ground and circles
- pushable/physics boxes and destructible boxes
- background boxes, ropes, and balls/wrecking balls
- static and moving saws
- animated moving platforms
- spawn points

Hazards are physics objects and saws. The screen frame is a damaging, bouncy border. The community built a full map ecosystem: the MapsExtended editor (~1.9M downloads), large map packs, and Map Embiggener for scaling maps up for more players.

### Cited Findings
- "70+ maps" — [Steam](https://store.steampowered.com/app/1557740/ROUNDS/); [Nintendo listing](https://www.nintendo.com/en-gb/Games/Nintendo-Switch-download-software/ROUNDS-2928998.html)
- Patch 1.02 (2021-04-07): "Added 4 new maps". — [Steam announcement](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/4117954072995142355)
- Patch 1.1.1 (2024-03-15): "Wrecking ball and moving platforms now render correctly". These are vanilla dynamic map elements. — [Steam announcement](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/7309977427439158953)
- Map themes: patch of 2024-02-23 "Fixed the issue where you could no longer press shift to change the map theme". — [Steam announcement](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/5728086065185505639)
- Stick Fight maps: Map Embiggener v1.2.4 changelog: "Support for the new Stickfight maps". So a vanilla update added Stick Fight-themed maps at some point. — [Map Embiggener README](https://github.com/pdcook/MapEmbiggener)
- **Map object types in the community editor:**
  - MapsExtended's core map-object classes are `Ground`, `GroundCircle`, `Box`, `BoxDestructible`, `BoxBackground`, `Ball`, `Rope`, `Saw`, `SawDynamic` and `Spawn`.
  - Their properties are `Animation` (keyframed movement), `Damageable`, `Position`, `Rotation`, `Scale`, `RopePosition` and `SpawnID`.
  - — [RoundsMapsExtended source tree](https://github.com/olavim/RoundsMapsExtended/tree/HEAD/MapsExtended.Core/src/MapObjects)
- MapsExtended: "Map editor mod for ROUNDS", opened from the main menu. Maps are saved to and loaded from `ROUNDS/maps` and also from `BepInEx/plugins`, so maps can be shared via Thunderstore packages. Core ~1.9M downloads; 403 dependants. — [MapsExtended (Thunderstore)](https://thunderstore.io/c/rounds/p/olavim/MapsExtended/)
- Download counts — [Thunderstore package API](https://thunderstore.io/c/rounds/api/v1/package/):
  - MapsExtendedEditor ~904k.
  - BossSloth ExtraMapObjects ~879k ("Adds a variety of extra things to the MapsExtended").
  - WillsWackyMapObjects ~1.48M.
  - ZenithMaps ~844k ("73 Unique & Fun Maps", still updated in Nov 2026).
- **Map Embiggener:**
  - "Adjustable Map Sizes!" with a slider from 0.25× to 5×.
  - "Sudden Death mode", where bounds close in (the source has closing-speed constants such as `SuddenDeathYSpeed = 1.5f`).
  - "Chaos mode": bounds move and rotate; "OOB damage now accelerates over time … scales with distance from the nearest bound"; players can still shield-bounce.
  - Out-of-bounds damage modes: Normal (vanilla), OverTime, Instakill, None.
  - Compatible with MapsExtended maps.
  - — [Map Embiggener README](https://github.com/pdcook/MapEmbiggener); [MapEmbiggener.cs](https://github.com/pdcook/MapEmbiggener/blob/HEAD/MapEmbiggener.cs); [DefaultBoundsController.cs](https://github.com/pdcook/MapEmbiggener/blob/HEAD/Controllers/Default/DefaultBoundsController.cs); [OutOfBoundsHandlerPatch.cs](https://github.com/pdcook/MapEmbiggener/blob/HEAD/Patches/OutOfBoundsHandlerPatch.cs)
- Map rotation: in RWF's re-implementation, `MapManager.instance.LoadNextLevel` runs after every point and every round. — [RWFGameMode.cs](https://github.com/olavim/RoundsWithFriends/blob/main/RoundsWithFriends/GameModes/RWFGameMode.cs)
- RWF includes a `GeneralizedSpawns` algorithm (`GeneralizedSpawnPositions.cs`, `MapGraph.cs`) for placing more than 2 players on maps. — [RWF repository](https://github.com/olavim/RoundsWithFriends)
- The 2026 ranked mod's FFA maps "scale up with lobby size". — [Sid's Competitive Rounds](https://thunderstore.io/c/rounds/p/Team_Sid/SidsCompetitiveRounds/)
- The wiki flags edge-related risks on cards: Bombs Away "Careful trying to void jump"; Shield Charge "be careful of trying to void jump though". Void jumping means shield-bouncing off the bottom edge. — [Fandom: All Cards](https://rounds.fandom.com/wiki/All_Cards)

### Inferences
- **Vanilla maps are designed for 2 spawns and one screen.** Multi-player play needed spawn generation and map scaling mods.
- **Destructible boxes are the closest ROUNDS gets to Noita's destructible terrain.** In ROUNDS, destruction is limited to discrete objects and resets every point.
- **The map vocabulary maps cleanly onto Noita:**

  | ROUNDS object | Noita counterpart |
  |---|---|
  | Ground | static solid material |
  | BoxDestructible | breakable materials / physics bodies |
  | Box, Ball | physics bodies |
  | Rope | chains |
  | Saw / SawDynamic | sawblades / moving hazards |
  | Animation | moving platforms |
  | Spawn | spawn markers |

- **Map selection** appears random from the pool. Whether it is a shuffle or independent random picks was not confirmed.

### Gaps
- The exact vanilla map count, map names, and whether maps are randomly or shuffle-selected were not confirmed.
- The release date and content of the Stick Fight map update were not found.
- No official Landfall map editor exists in sources; all editors are community-made.

## 6. Multiplayer modes, platforms, updates/DLC, sequels/successors (as of late 2026)

### Takeaway
Vanilla ROUNDS is strictly **2-player**: 1v1 local on a shared screen, or 1v1 online with quick match, lobbies, direct connect, and room codes from 2024. It expanded to Xbox (Feb 2024, with crossplay), PlayStation (Nov 2024, with crossplay), Switch (30 Sep 2025) and Mac (Oct 2025). There has been no DLC and no sequel as of Dec 2026. 2v2, FFA and up to 16–32 players exist only through mods, mainly RoundsWithFriends.

### Cited Findings
- **Release and store facts:**
  - Released 2021-04-01 by Landfall.
  - Steam features: "Online PvP; Shared/Split Screen PvP; Remote Play Together"; "Twitch-based matchmaking"; "AAA Face Customizer".
  - No DLC listed. Base price $5.99.
  - Reviews: 96% of 26,982 English reviews ("Overwhelmingly Positive") at time of fetch.
  - — [Steam](https://store.steampowered.com/app/1557740/ROUNDS/)
- ROUNDS was Landfall's April 1st ("Landfall Day") 2021 game: "Last year's Landfall Day game was actually Rounds". — [Steam announcement 2022-04-01](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/4347669995464443283)
- **Early patches:**
  - 1.01 (2021-04-06): "Improved matchmaking times". — [Steam announcement](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/4023377846292817491)
  - Optimization Update (2021-04-27): "frame rates have almost doubled in certain cases". — [Steam announcement](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/4074045244022291129)
- **2024-02-21, Xbox release:** "Added achievements, Added localization, Added room code joining, Added Xbox Crossplay, Optimized rendering, Optimized bullet spawning". — [Steam announcement](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/5728086065178388976)
  - The fandom wiki dates the Xbox release to 22 Feb 2024, a likely timezone difference. — [Fandom: Rounds](https://rounds.fandom.com/wiki/Rounds)
- **2024-03-15, patch 1.1.1:** Landfall acknowledged "fan-made mods no longer working since the update" and linked the modder-run Discord. — [Steam announcement](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/7309977427439158953)
- **2024-11-26, PlayStation release:**
  - PlayStation crossplay; options in the pause menu; mute chat; new achievements.
  - Beta branches added: "Old ROUNDS for mods" for the pre-2023 version, and "version_1.1.1".
  - — [Steam announcement](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/1783872412144380); [PlayStation Store](https://store.playstation.com/en-us/concept/10009990)
- **Switch:** release date 30/09/2025; "Single System (1-2), Online (2)"; online requires Nintendo Switch Online. The listing does not mention crossplay. — [Nintendo UK listing](https://www.nintendo.com/en-gb/Games/Nintendo-Switch-download-software/ROUNDS-2928998.html)
- **Mac:** "Alongside the Switch port we also finally released a version of the game for Mac users" (2025-10-01). — [Steam announcement](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/1811772772436033)
- **ROUNDS 3D prototype:** released free inside "Landfall Archives" on 2023-03-31: "A 3-dimensional version of the game that never really went anywhere." — [Steam announcement](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/6839319551985542915)
- **Online modes:** a 2024 Steam thread says "Quick Match, Lobby's, and Direct connect just refuse to function", which shows these online modes exist. — one of [Steam discussion A](https://steamcommunity.com/app/1557740/discussions/0/4336473780320777414) / [Steam discussion B](https://steamcommunity.com/app/1557740/discussions/0/4331977787521757789) (seen via search snippets; which quote belongs to which thread was not resolved)
- **No sequel found:** Landfall is quoted (via search summary; not fetched directly) as saying "Last year was our busiest ever, with the PEAK release, Haste, TABS: Pocket Edition, and ROUNDS ports". The same coverage notes Landfall is "not a live-service studio". — [GamesRadar](https://www.gamesradar.com/games/co-op/any-update-is-a-bonus-not-a-right-peak-co-developer-landfall-reminds-impatient-fans-its-not-a-live-service-studio/)
- **RoundsWithFriends (RWF):**
  - "supports up to 16 players in local and private online lobbies"; Team Deathmatch and Deathmatch (FFA); continue/rematch; ~2.2M downloads. — [RWF (Thunderstore)](https://thunderstore.io/c/rounds/p/olavim/RoundsWithFriends/)
  - The code sets `MaxPlayersHardLimit = 32` and `MaxCharactersPerClientHardLimit = 2`. — [RoundsWithFriends.cs](https://github.com/olavim/RoundsWithFriends/blob/main/RoundsWithFriends/RoundsWithFriends.cs)
- **Sid's Competitive Rounds (2026):** a ranked mod "for vanilla ROUNDS v1.1.2 (the 'Default Public Version' on Steam)" with Glicko-2 rankings for 1v1 (BO3 series), 2v2, and 3–10 player FFA, plus anti-cheat. — [Thunderstore](https://thunderstore.io/c/rounds/p/Team_Sid/SidsCompetitiveRounds/)

### Inferences
- **Players moved to mods for group play.** RWF's 2.2M downloads against roughly 27k English Steam reviews suggest a large share of the active PC audience played modded multiplayer, because vanilla never shipped 2v2 or FFA.
- **The PC version line splits** into pre-2023 "mod" builds, 1.1.1, and the current public build. Mod compatibility therefore depends on the version, which matters for any "ROUNDS-like" mod ecosystem.

### Gaps
- What "Twitch-based matchmaking" does exactly was not found.
- Whether Switch has crossplay was not stated.
- No official statement on a ROUNDS sequel was found. The absence of evidence is as of Dec 2026.
- Steam's review API redirected, so systematic review sentiment could not be sampled.

## 7. Design analysis: why the loop works, round length, readability, comeback mechanics; common criticisms and balancing approaches

### Takeaway
The loop works because of four things:
- **Very short, lethal points.** Two-hit kills on one screen with a new map each time.
- **A loser-picks rubber band.** Losing a round is always rewarded with power, and the winner gets nothing.
- **Readable, combinable cards.** One-line effects with at most ~5 per player, and huge combo space.
- **Noodle-armed physics comedy.**

The main criticisms are:
- online desync and connection failures, and a high-ping advantage
- AFK or stalling in pick phases (no timer)
- RNG in the 5-card offer and degenerate combos
- the winner getting nothing, which some groups dislike
- long-lived vanilla bugs and update-driven mod breakage
- vanilla being 1v1-only

Mods answer almost each of these: pick timers, card caps, ban phases, win-by-two, winner picks, rarity tuning, a lag balancer, and FFA/team support.

### Cited Findings
- **Loser picks as design intent:** "The losing player of each round unlocks upgrades to build a better counter to their opponent." — [Steam](https://store.steampowered.com/app/1557740/ROUNDS/). The wiki calls it "a tug of war kind of dynamic". — [Fandom: Ability cards](https://rounds.fandom.com/wiki/Ability_cards)
- **Player experience** — [Gfinity, 2026-07-24](https://www.gfinityesports.com/article/i-hate-1v1-competitive-games-but-rounds-is-the-unhinged-exception):
  - "losing wasn't a punishment"
  - games last ~10 minutes, making it an "easily digestible shooter party game"
  - the game "didn't focus on who was the most skilled"; the winner is whoever assembles the most unhinged card stack
- **Combinatorial pitch:** "over 11.2 million different powerup combinations" and "shotgun-rocket-launcher-that-shoots-heat-seeking-bouncy-missiles". — [Nintendo listing](https://www.nintendo.com/en-gb/Games/Nintendo-Switch-download-software/ROUNDS-2928998.html)
- **Netcode complaints:** 2024 Steam threads report constant severe desync ("almost impossible to actually tell what's going on") and quick match, lobbies and direct connect failing. — [Steam discussion A](https://steamcommunity.com/app/1557740/discussions/0/4336473780320777414); [Steam discussion B](https://steamcommunity.com/app/1557740/discussions/0/4331977787521757789) (both seen via search snippets)
  - Pykess's Lag_Balancer "Mitigates the competitive advantages high-ping players have". — [Thunderstore package API](https://thunderstore.io/c/rounds/api/v1/package/)
- **AFK in the pick phase:** PickTimer, "stops people from going afk" (~358k downloads). Competitive Rounds' pick timer auto-picks a random card. — [Thunderstore package API](https://thunderstore.io/c/rounds/api/v1/package/); [CompetitiveRounds README](https://github.com/pdcook/CompetitiveRounds)
- **Card accumulation and RNG countermeasures** — Competitive Rounds:
  - "Maximum Card Count … forced to discard a card"
  - "Pre-Game Ban Phase … number of cards each player is allowed to ban"
  - "Pre-Game Pick Phase … pick from the entire deck"
  - "Win By Two Rounds / Points"
  - — [CompetitiveRounds README](https://github.com/pdcook/CompetitiveRounds)
- **Other RNG and cap fixes:**
  - Deck Customization: rarity and theme weight tuning. — [README](https://github.com/pdcook/DeckCustomization)
  - Sid's mod: "rolling 5-card deck cap". — [Thunderstore](https://thunderstore.io/c/rounds/p/Team_Sid/SidsCompetitiveRounds/)
  - Will's Wacky Managers: RerollManager. — [WWM README](https://github.com/willuwontu/WillsWackyManagers)
  - UpgradeDraft (2026): "4-card pool with upgrade cards plus a 5th skip/reroll action card". — [Thunderstore package API](https://thunderstore.io/c/rounds/api/v1/package/)
- **Winner-gets-nothing alternatives:**
  - WinnerPick: "Allows the winner to pick cards" (~51k downloads). — [Thunderstore package API](https://thunderstore.io/c/rounds/api/v1/package/)
  - Will's Wacky Game Modes modifier "Winners Need Hugs Too: When players choose cards, winners also get a card". — [Thunderstore](https://thunderstore.io/c/rounds/p/willuwontu/WillsWackyGameModes/)
- **Bugs and update churn:**
  - Many popular "patch" mods fix base-game logic (CardChoice uniqueness, Grow framerate dependence, attack-cooldown persistence, Teleport, Demonic Pact after a rematch, gravity and regen persistence). — [Thunderstore package API](https://thunderstore.io/c/rounds/api/v1/package/)
  - Landfall admitted the 2024 update broke mods and added legacy beta branches. — [Steam 2024-03-15](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/7309977427439158953); [Steam 2024-11-26](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/1783872412144380)
- **Landfall's balancing approach (patch 1.05, 10 days after launch):** numeric nerfs and buffs only.
  - Nerfs: Lifestealer steal 8→4; Grow max +180%→+160% with full damage at 40 m (was 30 m); Parasite HP +30%→+25%; Careful Planning ATKSPD −100%→−150%; Poison loses 1 ammo but +60%→+70% damage.
  - Buffs: Abyssal Countdown triggers faster and lasts longer; Cold Bullets stack; Dazzle +25% duration; Healing Field triggers in 1.5 s.
  - No new systems were added.
  - — [Steam announcement](https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/4117954073009758826)
- **Stalling and camping:**
  - The wiki labels Healing Field "For campers" and calls Drill Ammo "Good for hiding or killing hiders". — [Fandom: All Cards](https://rounds.fandom.com/wiki/All_Cards)
  - Abyssal Countdown rewards standing still. — [Fandom: Abyssal Countdown](https://rounds.fandom.com/wiki/Abyssal_Countdown)
  - Map Embiggener offers a "Sudden Death mode" with closing bounds. — [Map Embiggener source](https://github.com/pdcook/MapEmbiggener/blob/HEAD/MapEmbiggener.cs)
  - Root's Round_Start_Timer "Adds a timer before players can fight at the start of each point" (~128k downloads). — [Thunderstore package API](https://thunderstore.io/c/rounds/api/v1/package/)

### Inferences
- **The rubber band is strong but bounded.** The card gap equals the difference in rounds lost, and at most 5 cards per player keeps builds legible. But a single strong early pick plus a weak offer for the trailing player can still decide matches. That is why competitive mods add bans, caps, rerolls and pre-game drafts rather than removing loser-picks.
- **Short points give stalling little room.** Two-hit kills, a 3-shot magazine, a single screen and damaging edges keep points short. Camping only becomes a problem with defensive cards (Healing Field, Abyssal Countdown, block-loop builds). A Noita version with diggable terrain and levitation will have much more room to stall, so sudden death or a closing border should be core rather than optional.
- **The modding scene treats loser-picks as non-negotiable.** Its most-downloaded loop changes are about multiplayer scale (RWF), more picks (PickNCards), timers, and rarity and categories, not about replacing loser-picks. WinnerPick has far fewer downloads (~51k against RWF's 2.2M).
- **Balance philosophy:** Landfall tolerates "broken" combos as part of the fun ("build the wildest combo"). Balance work focused on outliers that were unfun to play against: sustain/lifesteal (Lifestealer, Parasite) and long-range damage (Grow).

### Gaps
- No rigorous review sample was available. Steam's review API was blocked and Reddit was not reached, so criticism frequencies are anecdotal.
- No developer post-mortem or GDC-style talk on ROUNDS design was found.

## 8. Community mods that change the loop (what they do and what problem they solve)

### Takeaway
The ROUNDS Thunderstore community has **1,246 packages**, 300 of them created in 2026, so it is still very active. The loop-changing mods fall into six groups:
- **Scale:** RoundsWithFriends, Map Embiggener, generalized spawns.
- **Pick-phase control:** PickNCards, PickTimer, MorePicksPatch, PickPhaseImprovements, Competitive Rounds.
- **Deck integrity:** CardChoiceSpawnUniqueCardPatch, RarityLib, Deck Customization, Classes Manager Reborn, CardThemeLib.
- **Curses and rerolls:** Will's Wacky Managers, Root Curses, Poppycars curses.
- **Maps:** MapsExtended, its editor and object packs.
- **Alternate modes:** Will's Wacky Game Modes, Game Mode Collection, Simple Gamemodes, ranked mods.

### Cited Findings
- **Ecosystem size:** 1,246 packages; packages created per year: 2021: 92, 2022: 207, 2023: 264, 2024: 188, 2025: 194, 2026: 300. Download counts below are totals across versions, fetched Dec 2026. — [Thunderstore ROUNDS package API](https://thunderstore.io/c/rounds/api/v1/package/)
- **UnboundLib** (~3.06M): "a helpful utility for ROUNDS modders aimed at simplifying common tasks". RWF and many others depend on it; it provides the game-mode handler and settings API (e.g., `GameModeManager.CurrentHandler.Settings["roundsToWinGame"]`). — [Thunderstore package API](https://thunderstore.io/c/rounds/api/v1/package/); [RWFGameMode.cs](https://github.com/olavim/RoundsWithFriends/blob/main/RoundsWithFriends/GameModes/RWFGameMode.cs)
- **RoundsWithFriends** (~2.2M): up to 16 players (hard limit 32 in code), FFA and Team Deathmatch, fair round-robin pick orders, rematch/continue. **Problem solved:** vanilla being 2-player only. — [RWF (Thunderstore)](https://thunderstore.io/c/rounds/p/olavim/RoundsWithFriends/); [RWF source](https://github.com/olavim/RoundsWithFriends)
- **Pick N Cards** (~1.18M):
  - "Pick any number of cards each pick phase."
  - "Pick how many cards are drawn from the deck during each pick phase … up to 20 cards."
  - Draw delay is configurable; vanilla is 0.1 s.
  - It "was made to replace PickTwoCards, who's implementation was incompatible with several other mods".
  - **Problem solved:** faster power curves and bigger choice sets. — [PickNCards README](https://github.com/pdcook/PickNCards)
- **CardChoiceSpawnUniqueCardPatch** (~2.07M): fixes the vanilla hand generator ignoring `allowMultiple` and `blacklistedCategories`. It adds cross-mod `CardCategory` support so cards can be exclusive or incompatible with each other. **Problem solved:** duplicate or invalid offers and crashes. — [README](https://github.com/Rounds-Modding/CardChoiceSpawnUniqueCardPatch)
- **RarityLib** (~2.33M): custom rarities. The example is `AddRarity("Legendary", 0.025f, …)`, and the README notes "Common is 1, Rare is 0.1". It also lists the Epic and Scarce rarities added by Will's Wacky Managers. **Problem solved:** a finer power and rarity ladder for big card packs. — [RarityLib README](https://github.com/Tess-y/RarityLib)
- **Classes Manager Reborn** (~2.0M): "tools for modmakers to create class structures and tectree like requirements for obtaining cards". **Problem solved:** coherent builds or archetypes and gating of combo pieces. — [ClassesManagerReborn README](https://github.com/Tess-y/ClassesManagerReborn)
- **Will's Wacky Managers** (~1.85M): "CurseManager" and "RerollManager", plus Epic/Scarce/Mythical rarities. **Problem solved:** negative cards (curses) as a balancing or troll axis, and rerolling bad offers. — [WWM README](https://github.com/willuwontu/WillsWackyManagers)
- **Curse packs:** Root Curses ("Evil effects", ~238k); ChaosPoppycarsCards (177 cards, "10 of which are curses", ~1.2M); Poppycars curses (~252k). — [Thunderstore package API](https://thunderstore.io/c/rounds/api/v1/package/)
- **Competitive Rounds** (~54k): pick timer, maximum card count with discard, pass options, pre-game ban phase, pre-game pick or deckbuilding phase, win-by-two. **Problem solved:** AFK, unbounded decks, unwanted cards, and RNG. — [CompetitiveRounds README](https://github.com/pdcook/CompetitiveRounds)
- **Deck Customization** (~743k): adjust Common/Uncommon/Rare weights (defaults 66.67/26.67/6.67%), per-theme and per-pack weights, rarity shown as text for colourblind players, exact percentages. — [README](https://github.com/pdcook/DeckCustomization)
- **Timers and setup** — [Thunderstore package API](https://thunderstore.io/c/rounds/api/v1/package/):
  - PickTimer (~358k)
  - Round_Start_Timer (~128k)
  - SetRounds (~1.0M): "Set the amount of rounds you want to play per game, as well as the point per round"
  - MorePicksPatch (~350k)
  - PickPhaseImprovements (~228k, 2026)
  - Card_Draft_Freeze_Fix (2026): "Prevents the card draft screen from getting stuck empty when card categories, class systems, or deck blacklists … exhaust the available card pool"
- **Maps:** MapsExtended plus editor, ExtraMapObjects, WillsWackyMapObjects, Map Embiggener and map packs; see section 5. — [Thunderstore package API](https://thunderstore.io/c/rounds/api/v1/package/)
- **Will's Wacky Game Modes** (~457k) — [Thunderstore](https://thunderstore.io/c/rounds/p/willuwontu/WillsWackyGameModes/):
  - "Stud Draw": all cards drawn before play; "No further picks are recieved between rounds".
  - "Rolling Cardbar": old cards drop off as new ones come in.
  - "Draft": players draw a hand and pass cards between each other.
  - Modifiers: "Extra Starting Picks"; "Singleton" (no duplicates of others' cards); "Winners Need Hugs Too".
- **Game Mode Collection** (~242k; Pykess and BossSloth): Crown Control, Dodgeball, Hide & Seek, Trouble In ROUNDS Town, and "ROUNDS Battle Royale (Coming Soon)". — [Game Mode Collection site](https://pdcook.github.io/Game-Mode-Collection/); [Thunderstore](https://thunderstore.io/c/rounds/p/Pykess/Game_Mode_Collection/)
- **More modes and mechanics:** WinnerPick (~51k); PickupsPlus ("Enhance your matches with pickups!", ~264k); SoleSurvivor (2026, an RWF FFA mode where "losers get a random card. First to 5"); Lag_Balancer (~125k). — [Thunderstore package API](https://thunderstore.io/c/rounds/api/v1/package/)
- **Big card packs:**
  - CR / Cosmic Rounds: "Adds new 100 cards", with a Legendary rarity, ~2.23M downloads. Its notes include "Most block cards have had their ability cooldowns completely removed!" — [CR (Thunderstore)](https://thunderstore.io/c/rounds/p/XAngelMoonX/CR/)
  - VeryBalancedRoundsMod: 78 custom cards. — [VeryBalancedRoundsMod](https://old.thunderstore.io/c/rounds/p/SigmaCharple/VeryBalancedRoundsMod/)

### Inferences
- **Infrastructure came first.** A shared library (UnboundLib), a hand-generation fix with categories and blacklists, rarity and class libraries, and a map format plus editor came before content. The loop-changing mods are small settings layered on that base. A Noita PvP mod should expose these hooks from day one: card registration, categories/blacklists, rarity weights, pick-phase hooks, game-mode handler, and map format.
- **The 2026 surge of new mods** (ranked play, freeze fixes, draft variants) shows that the ROUNDS loop still has demand five years on, and that players want competitive structure (ranked, caps, timers) layered on top.

### Gaps
- Exact rules of each Game Mode Collection mode were not fetched; their guide pages were not opened.
- Download counts are cumulative across versions and include automatic dependency installs, so they overstate unique users.

## 9. Lessons for a Noita adaptation (what must be kept, what must change)

### Takeaway
Keep:
- the three-level tempo: one-life points, first-to-2 rounds, first-to-5 matches (FFA ~3), with a fresh arena every point
- loser-picks 1-of-5 with a universal starting pick
- big-upside-plus-small-tax stacking stat cards with a card ceiling of about 5
- a parry-style block verb with an on-block card family
- a hostile arena border with counterplay

Change:
- the damage scale, because Noita's PvE spells are far too weak or too swingy for 2-hit time-to-kill
- movement: levitation replaces the jump, and the border becomes a death-zone frame
- terrain: destruction must be bounded and synchronised
- cards: express them through wand stats and modifiers that stay readable
- stalling and digging: a closing border and a point timer become core rules
- pick timers and simultaneous FFA picks from the start

A ROUNDS-style Noita PvP mod (Evaisa's "Noita Arena") already exists as prior art.

### Cited Findings
- **Prior art, Noita Arena by Evaisa:**
  - "Rounds style online PvP"; an optional card system where "players get to pick a card whenever the round ends".
  - Configurable shops; "Custom map support".
  - "A death zone to keep people from flying off into space", which can move over time.
  - Requires Noita Online. Posted Sep 14, 2023.
  - When fetched in Dec 2026 the Workshop page showed a removal/visibility notice, so its current status is uncertain.
  - — [Steam Workshop: Noita Arena](https://steamcommunity.com/sharedfiles/filedetails/?id=3035468502)
- **Sync scope:** Noita Arena reportedly "only synchronizes the player movements and spells cast", and Noita Entangled Worlds credits Evaisa for code from Noita Arena. — [Noita Entangled Worlds README](https://remotebranch.eu/Stowage/noita_entangled_worlds/raw/branch/master/README.md) (via search snippet; see the sibling notes on Noita multiplayer mods for verified details)
- **ROUNDS reference values to emulate:**
  - 100 HP vs 55 damage; 3 ammo; 0.3 s shot cooldown; 4 s block.
  - Edge hit of 51 damage plus knockback, negated by blocking.
  - 2 points per round, 5 rounds per match (FFA 3); loser picks 1 of 5; card weights 1 / 0.4 / 0.1.
  - — [VeryBalancedRoundsMod](https://old.thunderstore.io/c/rounds/p/SigmaCharple/VeryBalancedRoundsMod/); [Map Embiggener OOB patch](https://github.com/pdcook/MapEmbiggener/blob/HEAD/Patches/OutOfBoundsHandlerPatch.cs); [RWF handlers](https://github.com/olavim/RoundsWithFriends/blob/main/RoundsWithFriends/GameModes/DeathmatchHandler.cs); [Deck Customization](https://github.com/pdcook/DeckCustomization)

### Inferences
Noita mechanics below are from general knowledge and were not researched for this note; the sibling research notes cover them.

**Keep (these are the load-bearing parts of ROUNDS' loop):**
1. **Tempo hierarchy and fresh arenas.**
   - Points last seconds, rounds are first to 2, the match is first to 5 (1v1) or about 3 (FFA), and the whole match is about 10 minutes.
   - Load a new arena every point. In Noita this also wipes accumulated terrain damage, fire, and spilled fluids, which suits the destructible world.
2. **Loser-picks exactly as ROUNDS does it.**
   - Everyone makes 1 starting pick. After each round, each round loser picks 1 of 5. Winners get nothing by default.
   - Offer "winners also pick" or "win-by-two" only as lobby options.
   - In FFA, let all non-winners pick **simultaneously** to avoid long pick queues (Sid's mod), using round-robin fairness for tie-breaks (RWF).
3. **Pick UX from day one.**
   - A visible pick timer that auto-picks at random when it runs out.
   - Unique cards within a hand, with category blacklists: build in what CardChoiceSpawnUniqueCardPatch had to fix.
   - Rarity weights around 1 / 0.4 / 0.1.
   - Show everyone the picker's choice, as ROUNDS does.
4. **Card grammar.**
   - One-line effect, then 1–4 stat lines, then a small universal tax: in Noita terms, +recharge time, +cast delay, or +parry cooldown.
   - Keep the ~5-card ceiling (it falls out naturally from first-to-5).
   - Fix ROUNDS' confusing percentage text by showing real before/after numbers.
5. **Two build axes.** Gun/wand cards and parry/HP cards, with roughly a quarter of cards being on-parry triggers so players with weaker aim have a path.
6. **A hostile border with skill counterplay.** ROUNDS' edge does about half of base HP in damage plus a launch, and blocking turns it into a mobility tool (the "void jump"). A Noita death-zone frame could deal heavy damage and repel the player, with a parry-bounce exception.

**Change (Noita-specific):**
1. **Lethality scale.** Default Noita PvE spells are tuned for many hits on many enemies, and Noita also contains effectively instant-kill tools (e.g., polymorph, large explosives, black holes, insta-death fluids).
   - Give everyone a standard **arena wand** tuned to roughly 2–3 hits to kill at 100 HP: per-hit damage ~35–55% of base HP, a small "magazine" (wand capacity / spells per cast) and a clear recharge window.
   - Ban, cap or make rare the swing effects that remove counterplay.
2. **Map ROUNDS stats onto wand stats** so cards stay legible:

   | ROUNDS stat | Noita wand stat |
   |---|---|
   | ammo / magazine | capacity × casts before recharge |
   | reload | recharge time |
   | attack speed (shot cooldown) | cast delay |
   | bullet speed | speed multiplier |
   | spread | spread |
   | damage | damage modifier |
   | bounces | bounce modifiers |
   | homing / Target Bounce | homing modifiers |
   | Drill Ammo | digging / piercing |
   | Explosive / Timed Detonation | explosive payloads |

   Prefer cards that modify the arena wand or player stats over handing out raw spells. Raw spells reopen Noita's very large combo space, which is fun but unreadable in a 10-minute duel. If spells are granted, cap the number of wand slots.
3. **Add a block/parry verb, since Noita has none.**
   - A short window (ROUNDS' exact length is unknown; make it tunable) that reflects projectiles back with a 4 s base cooldown.
   - Like ROUNDS, it does not stop damage-over-time: fire, toxic, and poison stains.
   - Define clearly what it stops in Noita (projectiles: yes; explosions, lasers, materials, fluids: decide explicitly) and give clear visual and audio feedback.
   - Port the on-block family as hooks: bombs, pull, push, slow field, saw, teleport-forward, reload-on-parry, echo parry.
4. **Movement.** Replace ROUNDS' single jump with Noita levitation, but cap levitation (shorter meter or slower regen) so the arena stays readable and players cannot ceiling-camp. Movement cards become levitation capacity or regen, run speed, and a "Chase"-style speed boost toward the enemy.
5. **Terrain and synchronisation.**
   - ROUNDS limits destruction to discrete boxes that reset every point. In Noita every explosive or drill card reshapes the arena, so:
     - (a) use an indestructible frame plus destructible interior cover;
     - (b) regenerate the arena each point from an authored template (ROUNDS-like map vocabulary: ground, destructible blocks, physics props, chains, saw hazards, moving platforms, spawn markers);
     - (c) treat terrain sync as a first-class risk. If the mod syncs only player movement and spells (as Noita Arena reportedly does), clients' pixel worlds diverge, so hit detection and damage should be authoritative and terrain-altering cards limited or deterministic.
   - ROUNDS players already complain about desync with far simpler physics.
6. **Fluids and fire as ROUNDS-style hazards.** These are Noita's equivalent of saws and wrecking balls, but they spread and persist. Fire and toxic damage-over-time interact with the "parry doesn't stop DoT" rule. Use them deliberately per arena (e.g., water pools as fire counterplay), and gate fluid-spawning cards as Rare so points don't become random stalemates.
7. **Anti-stalling must be core.** ROUNDS avoids stalling through 2-hit kills, one screen and damaging edges. Noita players can dig in, hide in fluids, or hover. Make these rules from the start:
   - a point timer that ends in a closing death zone, like Map Embiggener's Sudden Death and Noita Arena's moving death zone;
   - "Drill Ammo"-style counters always available in the card pool;
   - possibly damage-over-time in the border.
8. **Extensibility.** Expose from the start the APIs the ROUNDS scene needed: a card registry with categories, blacklists and rarities; game-mode handlers (FFA, teams, draft, stud); and a sharable arena format with an editor-friendly pixel-scene workflow.

### Gaps
- No ROUNDS-to-Noita adaptation post-mortem was found.
- Noita Arena's exact loop (scoring, shop vs cards, catch-up) was not verified here; see the sibling Noita multiplayer notes.
- ROUNDS' block-window duration and base reload time are unknown, so they need tuning by playtest rather than copying.
