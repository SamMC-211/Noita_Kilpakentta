# Change requests

Write down what you want changed after testing (bugs, balance, ideas, arena tweaks). **Claude reads this file at
the start of every session**, as `CLAUDE.md` instructs. It works through the **Open** items top to bottom, then
moves each one to **Done** with a note of what changed and what to re-test.

**How to add an item:**
1. Copy the template into **Open**, under the last item.
2. Give it the next number.
3. One problem or idea per item.

Rough notes are fine, and so are partial answers ("feels too slow"). If you're unsure whether something is a
bug, add it anyway as a *question*.

Tests are described in [TESTING.md](TESTING.md). Logs and screenshots help a lot (TESTING.md §5).

---

## Template (copy me)

```markdown
### CR-001 · <short title>
- **Type:** bug / balance / feature / arena / UI / question
- **Where:** <test from TESTING.md, e.g. T4, or what you were doing> · build <version from the dev panel Info tab>
- **What happened:**
- **What I want instead:**
- **Priority:** high / medium / low
- **Logs / screenshots:** <paste [noita_kilpakentta] lines or file names>
```

---

## Open

*(nothing yet - add items here)*

## Parked (remind the user)

- **Fresh arena spots that never repeat** (2026-12-04). Each fight goes to a fresh spot from a list of 140 (D71); the
  list loops after 140 fights in one world, and a reused spot can bring an earlier fight's wreckage back (Entangled
  Worlds still holds it). Offered fix: never loop - keep placing arenas further out past the map's edge (the world
  repeats sideways; it is empty in the arena world), at the cost of a save that grows a little per fight. **You said:
  "leave it capped for now but remind me later."** Claude reminds you at the start of a later session and before a long
  multiplayer session. The real fix is the Entangled Worlds fork (IMPLEMENTATION_PLAN.md Phase 14).

## In progress

## Done

Items CR-105 and CR-106 come from the 2026-12-07 multiplayer playtest. **Done in 0.3.31-dev, untested:** T53, T54. The
third item of that message (perks you unchecked off by default) waits: you'll send the perk pool later.

### CR-106 · Two players spawned inside terrain (Mossy Grotto, 2026-12-07 playtest)
- **Type:** bug · **What you said:** "not sure why but 2 of us spawned inside terrain during one of the rounds" - on
  Mossy Grotto.
- **What the logs show** (`debugging/logger20261207.txt`, Kirby's5thDUI's game, fight 18): the arena loaded and was
  cleaned up (3 stamps) in 0.1 s as usual, then FIGHT! was held because the floor under that player's spawn was no
  longer there; after 20 s the game started anyway. Brian's game started on time. The host's own log was gone
  (Noita rewrites `logger.txt` at every launch). The most likely cause is the one from CR-041: Entangled Worlds wrote an
  older copy of those chunks over the freshly stamped arena in some games - the floor vanished, and the arena's rock came
  back later around players who had moved in the meantime. The old log line also blamed "the floor" whatever the cause.
- **Done (D139):**
  - **The arena is stamped again before FIGHT!** whenever, after the clean-up, the floor under your spawn is gone or
    there is rock in it (twice at most).
  - **Stuck inside rock in the first 5 s after FIGHT!:** you are put back on your spawn if it is clear, or a small pocket
    is cleared around you (up to 3 times a fight). Message "You were stuck inside the rock - freed".
  - **The log says why FIGHT! waits:** ground loaded, floor under the spawn, rock in the spawn, the fade, the stamps.
- **Re-test:** T54 (a multiplayer session; send everyone's logs - copy `logger.txt` into `debugging\` before
  relaunching Noita).

### CR-105 · Monstrous Return: 30 s to take a life, +30 s per kill (2026-12-07)
- **Type:** feature · **What you asked:** "the player has 30 seconds to kill another player upon killing another player
  their timer for staying as a monster gets extended another 30 seconds, if their timer runs out they die, if all
  players die while the monster is still alive then the player that is the monster wins the round".
- **Your answers:** eliminations count (a Divine Intervention victim counts; a blow that only turns someone into their
  own creature doesn't, killing that creature later does; solo: sparring enemies count); two monsters fight on.
- **Done (D138):**
  - the clock starts when the creature appears (its 3 s grace bubble is part of it): **30 s**; every player it knocks
    out of the fight adds **30 s** (both host settings: Mod Settings > Custom perks, or right click Monstrous Return in
    the pool editor - the two numbers are at the top of its creature window);
  - the creature's player sees "MONSTROUS RETURN: N s to take a life" under the fight timer (red and blinking for the
    last 10 s); everyone's kill feed says when someone becomes a creature, gets more time, or runs out;
  - time up: the creature goes and the player is out of the fight ("Monstrous Return: time ran out" - a holy bomb
    drops if they have Divine Intervention);
  - winning: the creature counts as alive, so when everyone else has fallen it wins the fight - this already worked
    that way; two creatures fight on, the last one left wins (both out at the same moment: a draw).
- **Re-test:** T53.

Item CR-104 is a bug (2026-12-07). **Done in 0.3.30-dev, untested:** T52.

### CR-104 · Only the Q shield takes shots over - the shield spells work as normal (2026-12-07)
- **Type:** bug · **What you said:** "when the shield spells are reflecting spells it is changing ownership of the
  spell similar to the shielding function during regular arena rounds, the only shield that should reflect spells back
  towards the enemy, reverse homing, etc. should be the Q shield itself. Make the shield spells function as normal."
- **Why it happened:** not the mod's block code (it only runs while Q is up) and not Entangled Worlds. The game itself
  does it: when one of its own shields (Energy Shield, Energy Shield Sector, Projectile Energy Shield, the Shield perk)
  bounces a shot, the engine makes the bounced shot the shield bearer's. That's why it then homed on its own shooter
  and could hurt them, just like a shot the Q shield sends back.
- **Done (D137):** the mod remembers every shot's shooter and puts it straight back when anything but the Q shield
  changes it. A game shield still bounces shots off (that is the spells' own behaviour), but a bounced shot stays its
  shooter's: homing shots keep chasing the shield's bearer, and the shot can't hurt the player who fired it. The Q
  shield is unchanged: straight back, and the shot becomes yours. Same in fights, sparring and the waiting room.
- **Re-test:** T52.

Item CR-103 is a new perk (2026-12-07). **Done in 0.3.29-dev, untested:** T51.

### CR-103 · Custom perk: Acid Reflux - throw up acid every 10 s (2026-12-07)
- **Type:** feature · **What you asked:** "every 10 seconds you throw up a stream acid for 3 seconds (throwing up is a
  thing that already happens in this game so utilize that feature but change the liquid to be acid".
- **Your answers:**
  - a stream starts every 10 s, counted from FIGHT! (3 s of acid, 7 s rest);
  - it goes where you aim;
  - the perk holder is immune to acid;
  - a strong jet (about 5 drops a frame);
  - you keep full control (move and shoot);
  - it also runs inside the grace bubble, but not while you are a creature, and not in the waiting room.
- **How the game's own throwing up was used:** in Noita you throw up when you have food poisoning. The engine then makes
  you vomit at random moments: a "vomit" liquid from your mouth, with its own retching sound. Its timing can't be set,
  and its liquid can't be changed for just one player (changing the game's vomit file would turn every vomit in the game
  into acid). So the perk does the same on a clock: the game's retching sound, and acid poured from your mouth.
- **Done (D136):**
  - every 10 s after FIGHT!, 3 s of acid from your mouth in the direction you aim, about 60 px before it falls. It is
    real acid: it hurts others and eats through most ground;
  - you take no damage from any acid while you have the perk (the arenas' acid orbs included);
  - every player sees the stream and can be hurt by it;
  - host settings (Mod Settings > Custom perks, or right-click the perk in the pool editor): how often, how long, how
    much. The dev panel can grant it and shows when the next stream comes.
- **Re-test:** T51.

Item CR-102 (2026-12-07). **Done in 0.3.28-dev, untested:** T48 steps 1 and 8.

### CR-102 · Bug: the Duck you! damage setting didn't really weaken the ducks (2026-12-07)
- **Type:** bug · **What you reported:** "make sure that the duck damage actually is nerfed when the setting is changed,
  they were way stronger than I thought".
- **Cause:** a duck does three kinds of damage: 40 on the hit, **30 fire on the hit**, and a 60 burst. That is up to 130
  per duck and 390 for the flock (I had told you 100 per duck). The setting scaled the hit and the burst but missed the
  fire, so at 50 % a duck still did 20 + 30 + 30 = 80.
- **Done:**
  - the setting now scales all three parts (and any other damage type a duck could carry);
  - it goes down to 10 %;
  - the dev panel's Duck you! line shows this fight's duck damage % and the last flock's real numbers ("each duck 20
    hit + 15 fire + 30 burst (50%)"), and the log has them for every flock.
- **Remember:** like every custom-perk setting it is the host's, and it applies from the next fight (CR-099). A change
  made during a fight leaves that fight's ducks as they were.
- **Re-test:** T48 steps 1 and 8.

Item CR-101 (2026-12-07). **Done in 0.3.27-dev; the default key Q since 0.3.28-dev, untested:** T20 steps 1-3, T50.

### CR-101 · The shield on Q, right click throws again, a key of your own choice (2026-12-07)
- **Type:** change · **What you asked:** "revert the key bindings for shielding to allow you to right click again to
  throw items and potions, rebind the shield to E by default but allow players to rebind the key for using the
  shield within the mod settings".
- **Done (D135):**
  - The shield is on **Q** by default (0.3.28, you: "Ok make it Q instead"; it was E in 0.3.27). Right click throws
    flasks and wands again in fights (throwing was only off
    because the shield was on the right mouse button).
  - Each player picks their own key: Mod Settings > Shield (block) > *Shield key*. Click to go through the list,
    right click to go back. The choices are E, Q, R, F, G, T, Z, X, C, V, Left Shift, Left Ctrl, Left Alt, Space, Caps
    Lock, the middle mouse button, mouse buttons 4 and 5, and the right mouse button. Throwing is off in fights only
    with the right mouse button.
  - Everyone whose setting was the right mouse button (the old default) or E (0.3.27's) is moved to Q once. Any other
    key a player picked stays.
  - The shield tile under the hotbar shows the key.
- **Re-test:** T20 steps 1-3, T50.

Item CR-100 came from the test of 0.3.25 (2026-12-07). **Done in 0.3.26-dev, untested:** T43 step 3, T49.

### CR-100 · Bug: Monstrous Return alone still didn't bring you back (2026-12-07)
- **Type:** bug · **What you reported:** "If the monstrous return is the only perk I have then it is still not
  triggering on death ... look at my last log and fix it".
- **The log:** `logger.txt` held only the game's three start-up lines, although Noita ran for 25 minutes. The mod's
  log lines (`print`) only ever reach `noita_dev.exe`'s console - the release game writes them nowhere. So no log has
  ever told us why Monstrous Return fails.
- **What we know:** Try in the waiting room works; the comeback in a fight does not. They differed in three ways: the
  comeback started on the very frame of a killing blow (the body at 1 HP, in its dying state, still being hit), it used
  a different effect file (an endless polymorph instead of Try's 10 s one), and it came out of the death check rather
  than a button.
- **Done (D134):** the comeback now runs like Try:
  - the body is healed and takes no damage while it turns;
  - the polymorph is loaded 2 frames after the blow, from the same file as Try. It is kept topped up, so the creature
    still lasts until it dies;
  - if the game drops it, it is loaded again (up to 3 times);
  - every step is on screen. A failure says what the body looked like (HP, polymorph effects, protections), and so does
    every reason for no comeback.
- **Also done:** the dev panel's Info tab has a **Recent log** button: the mod's last log lines in this game, so a
  screenshot of it is the log from now on (also for guests).
- **Re-test:** T43 step 3, T49.

Items CR-096 to CR-099 came from the test of 0.3.24 (2026-12-07). **Done in 0.3.25-dev, untested:** T43 step 3,
T47 (steps 2 and 6), T48. (That session's `logger.txt` was overwritten again - copy it into `debugging\` before starting
Noita again.)

### CR-096 · Bug: with Divine Intervention and Monstrous Return the bomb came first (2026-12-07)
- **Type:** bug · **What you reported:** "if a player has divine intervention and monstrous return then the first death
  was still the holy bomb and the second death wasn't even triggering a monster ... you come back as the monster first,
  then if you die as a monster you drop the holy bomb".
- **Cause (found in the code; the session's log was gone):** the order was already "creature first". But Monstrous
  Return's creature takes a frame or two to replace your body. A shotgun's later pellets (or a burn tick at 1 HP) hit
  the body in between, and the mod took that as a second death. It ended the new creature at once (or eliminated you
  before it appeared). That elimination dropped the holy bomb, and Monstrous Return counted as used, so the next death
  had no monster either. Without Divine Intervention it would just have looked like "no comeback".
- **Done (D132):** blows on your body while Monstrous Return turns you (until the creature's first frame) are ignored
  and logged (`Monstrous Return: a blow on your body while you turned - ignored`). The creature has 1 s to appear (was
  0.5 s). Blows on the creature itself count as before, so the bomb drops when the creature dies.
- **Re-test:** T43 step 3, T47 step 6.

### CR-097 · The holy bomb's fuse: 2 seconds (2026-12-07)
- **Type:** change · **What you asked:** "the detonation time on the holy bomb should be upped to 2 seconds".
- **Done:** 2 s, and it is a host setting too (Mod Settings > Custom perks > *Divine Intervention: fuse*, or the perk's
  settings window). The fight waits 2 s longer for it.
- **Re-test:** T47 step 2.

### CR-098 · Custom perk: "Duck you!" - an enemy's hit sends a Flock of Ducks at the nearest enemy (2026-12-07)
- **Type:** feature · **What you asked:** "upon taking damage, cast a "Flock of Ducks" spell towards the nearest enemy.
  The ducks should home in on enemies but otherwise should behave as normal. The perk should have a cooldown of 7
  seconds (editable in the custom perk settings area)".
- **Your answers:**
  - hits from enemies set it off (another player or their creature, a creature, a sparring enemy). Your own spells,
    fire and poison ticks, falls and the arena's turrets and saws don't;
  - the nearest living opponent at any distance in the arena. With nobody left, no ducks, and the cooldown isn't used;
  - the spell's three ducks at the spell's damage (40 on the hit, 30 fire and a 60 burst each - 0.3.28: the fire was
    missing from this note and from the damage setting). The host can scale it;
  - the Homing spell's homing;
  - it also works while you are a creature.
- **Done (D133):** the game's own Flock of Ducks (three of its ducks: they wobble, bounce, burst and splatter as
  usual), each with the Homing spell's homing and spark trail, aimed at the nearest enemy. Hits during the 7 s
  cooldown are not saved up. Every player sees the ducks. Settings: cooldown and duck damage. The dev panel can grant
  it.
- **Re-test:** T48.

### CR-099 · Question: do changes to the perk settings apply at once, and for everyone? (2026-12-07)
- **Type:** question · **What you asked:** "tell me if editing perks mid game in this settings menu actaully changes the
  values immediately and for other players?"
- **Answer:** the custom-perk settings (Mod Settings > Custom perks, or right-click a modded perk in the pool editor) are
  the HOST's. They are read in the host's game at the start of every fight and sent to everyone with it. A change by the
  host applies to every player from the next fight. A change made during a fight does nothing until the next one, and
  a guest's own values never count (their settings window shows the host's numbers, view only). The same goes for
  Monstrous Return's creature pool.
- **Your answer:** "Next fight is fine" - kept as it is.

Item CR-095 is a new perk (2026-12-07). **Done in 0.3.24-dev, untested:** T47.

### CR-095 · Custom perk: Divine Intervention - a holy bomb where you fall; a kill brings you back (2026-12-07)
- **Type:** feature · **What you asked:** "Make a custom perk that releases a holy bomb on death, the holy bomb should
  detonate after 1 second and (granted there are more than 1 players left) if the holy bomb kills anyone, you respawn
  into the arena fight with 50% health ... this should work in the single player testing as well as with other
  players". Name: "Divine Intervention".
- **Your answers:**
  - when only one opponent is left: the fight's end waits for the bomb;
  - the real holy bomb (200 damage, 180 px, a crater);
  - you come back where you fell;
  - once per fight;
  - with Monstrous Return the creature comes first, and the bomb drops when it dies;
  - a blow that turns the victim into their own Monstrous Return creature counts as a kill;
  - the bomb stays where you fell (it doesn't drop or roll).
- **Done (D131):**
  - When you are eliminated in a live fight, the game's holy bomb hangs where you fell. A ring of sparks shows how far
    it reaches, and it goes off after 1 s.
  - If it kills a player (in solo test fights: a sparring enemy), you come back at that spot with 50% of your max
    health and the 3 s grace bubble. The kill counts as yours in the kill feed.
  - The fight doesn't end while the bomb is undecided, so it also works in a 1-on-1. If the bomb takes your last
    opponent, you win the fight.
  - Host settings: Mod Settings > Custom perks, or right-click the perk in the pool editor (bomb damage, blast radius,
    health on return). The dev panel has a *Divine Intervention* button to grant it.
- **Re-test:** T47.

Items CR-090 to CR-094 came from the solo test of 0.3.22 (2026-12-07). **Done in 0.3.23-dev, untested:** T43 steps
2-4, T46. (That session's `logger.txt` was overwritten again - copy it into `debugging\` before starting Noita again.)

### CR-090 · Bug: after trying a creature you couldn't move (2026-12-07)
- **Type:** bug · **What you reported:** "After trying out the enemy in the lobby then transforming back, you're unable
  to move afterward".
- **Cause:** the pool editor freezes you while it is open (no walking, no inventory). Try turned you into the creature
  with the editor still open, so the game stored your frozen body away. Closing the editor then unfroze the creature,
  not you, and your body came back frozen.
- **Done:** Try closes the editor first. As a safety net, whenever you get your body back outside a fight with no
  panel open, the mod unfreezes it.
- **Re-test:** T43 step 2.

### CR-091 · Bug: Monstrous Return still didn't bring you back (2026-12-07)
- **Type:** bug · **What you reported:** "After dying in a test match I still did not come back as the polymorphed
  enemy I just died. Not sure if this perk isn't working because I am fighting the test shotgunners".
- **Cause (found in the code; the session's log was gone):** in a fight you carry the mod's polymorph protection (it
  stops polymorph spells on players). The comeback removed it, but Noita only removes things at the end of the
  frame, and the polymorph came first, so the game refused it. The shotgunners had nothing to do with it; any death
  would have failed the same way.
- **Done:** the protection is now removed at once. Anything still protecting is logged. A perk you drafted that
  protects from polymorph is your own pick, so it stays, and the screen says that's why. Every reason the comeback
  doesn't happen is logged (`Monstrous Return: no comeback - ...`).
- **Re-test:** T43 steps 3-4.

### CR-092 · Bug: polymorphed players moved wrong, and flyers couldn't fly (2026-12-07)
- **Type:** bug · **What you reported:** "if a creature should be able to fly then when a player is polymorphed into
  that creature they should also be able to fly, fix this check code to make sure this won't be bugged again"
  (answer: "Flyers couldn't fly, Too slow or too fast").
- **Cause:** a creature keeps the movement values made for its AI. A wizard walks at 18 px/s (you: 154) with gravity
  600 (you: 350); a robot turns on the spot. The "does it fly" check also read the wrong flag (the path-finding one,
  which is off for every wizard).
- **Done (D129):**
  - Every polymorph (Try, Monstrous Return, Flooding Grounds) gives the creature your own movement, with your speed
    and flight upgrades.
  - A creature that flies (its AI says so: wizards, thundermages, ghosts, skulls, drones, jetpack robots) flies
    freely, with no flight meter.
  - Any other creature gets your normal levitation (3 s plus upgrades; the answer "Normal 3 s levitation").
  - The creature window's cards say *flies* or *walks*.
  - The catalog tool now stops if any of 17 well-known creatures comes out wrong.
  - The log says `polymorph: you are X - flies (its AI): run 154, ...`.
- **Re-test:** T43 step 2, T46 step 5.

### CR-093 · Feature: 3 s grace at the start of a fight (2026-12-07)
- **Type:** feature · **What you asked:** "upon spawning into an arena there should be a 3 second grace period before
  you are able to take damage (A shield should be active surrounding the player while loading and until the grace
  period is up)" (answer: "Move and shoot; shooting ends it").
- **Done (D130):**
  - A shield bubble (the block's look) surrounds you from the fight start (the trip in, the loading, the countdown)
    until 3 s after FIGHT!.
  - In those 3 s you take no damage, and you can move and shoot. Your first shot ends the grace; blocking doesn't.
  - The others see the bubble on you.
  - The host sets the time in Mod Settings > Match & fights > *Grace after FIGHT!* (0 = off).
- **Re-test:** T46 steps 1-3.

### CR-094 · Feature: 3 s grace after Monstrous Return (2026-12-07)
- **Type:** feature · **What you asked:** "when you come back as an enemy you should have a 3 second grace period as
  well so other players cant instantly kill you when you come back".
- **Done (D130):** the same bubble and 3 s of no damage around the creature, from the moment it appears. Shooting ends
  it early.
- **Re-test:** T46 step 4.

Item CR-089 came from the first solo test of 0.3.21 (2026-12-07). **Done in 0.3.22-dev, untested:** T43 steps 2-4.
(The session's `logger.txt` was gone again - Noita had been started once more since; copy it into `debugging\` right
after testing.)

### CR-089 · Bug: Try made a sheep, and Monstrous Return didn't bring you back (2026-12-07)
- **Type:** bug · **What you reported:** "clicking 'Try' on any enemy is only making me a sheep instead of the chosen
  enemy fix this. Also after dying I didn't not come back as a monster, I know I am single player testing but this
  feature should still work here".
- **Cause (one bug for both):** the game turns the player into the polymorph effect's creature the moment the effect is
  loaded. The mod loaded one shared effect file and set the creature on it a moment later - too late, so every polymorph
  used the file's default creature, a sheep. The comeback went through the same code: you became a sheep, which died at
  once of the same damage. Single player wasn't the problem.
- **Done (D128):** one effect file per creature with the creature written in it (as Entangled Worlds does it), made by
  the catalog tool: the Try version lasts the game's polymorph time (10 s), the comeback's until the creature dies. And
  a safety net: if the comeback creature hasn't appeared half a second later, the elimination goes ahead (it used to
  leave you alive at 1 HP). The dev panel's Player tab line says *comeback ready / used this fight*.
- **Re-test:** T43 steps 2-4.

Items CR-085 to CR-088 came right after the 0.3.20 build (2026-12-07), with your answers from the question round.
**Done in 0.3.21-dev, nothing tested in game yet:** T42 (rewritten), T43 step 2, T45 (solo), M23 (updated).

### CR-085 · The creatures in Monstrous Return's window were tiny (2026-12-07)
- **Type:** UI · **What you reported:** "the images of the enemies in the monstrous return perk edit window are small and
  hard to see, so make those larger" (screenshot noita_dev_BmudhboVMH).
- **Cause:** the window scaled each creature to the size of its whole sprite sheet (all its animations), so a creature
  came out a few pixels big, stuck in a corner.
- **Done (D124):** each creature is drawn from a small sprite file of its own (the game's picture by path, its
  standing animation only) at a whole-number scale that fills its box - 2x for most - standing on a common floor line.
  Bigger cards, a bigger window (up to 27 creatures a page, 2 pages). Also fixed from your screenshot: the perk tab's
  own text (Modded perks, the counts, the buttons) showed through the window - it is drawn in front of everything now.
- **Re-test:** T43 step 2.

### CR-086 · Items as a column of the spell draft, not a round of their own (2026-12-07)
- **Type:** feature · **What you asked:** "I don't want a seperate item category in the draft rounds, I want it to be
  another column in the spell select portion of the draft phase, not its own round." Your answer: an item counts as one
  of your picks.
- **Done (D125):** the separate item pick is gone. The spell draft's last column, **Items**, offers 2 items (as many as a
  spell column) from the host's item pool; taking one uses one of your picks (2, or 3 in your first draft). Still two
  drafted items at most: confirming more shows all of them - the two you hold and the new ones - and you click the ones
  that go (Back returns to the cards; at the deadline the oldest go). Items can't be frozen. Host setting *Items in
  the spell draft* (it was *Item pick*).
- **Re-test:** T42.

### CR-087 · The three picks one after another, without waiting for the others (2026-12-07)
- **Type:** feature · **What you asked:** "change the drafting to have all 3 selection rounds happen in sequence instead
  of having to wait for all players to be done with a section of the draft before being able to start the next section.
  Players were starting to edit their wands while waiting for a player to be done with a section only to drop a spell in
  the middle of editing when the next poriton of the draft was finally able to trigger." Your answer: each pick keeps its
  own timer.
- **Done (D126):** everyone goes spell draft → perk → upgrade straight through, each pick on its own timer (45 / 25 / 25
  s, starting when you reach it). There is no gap between them, so no editing in between. When all three are done
  **your test window starts at once**: you can move, edit and test, and click Ready. The shared countdown (60 s) starts
  when the last player is done; the next fight comes when everyone is Ready or it runs out. The summary under the
  panels shows everyone's picks so far ("(done)" when finished). The host's Skip ends the whole draft (random picks for
  what is left) or the test window.
- **Re-test:** T45 steps 1-4, M23 step 1.

### CR-088 · A warning before the test window ends (2026-12-07)
- **Type:** feature · **What you asked:** "make some sort of sound que indicating when the wand editing in the lobby is
  about to end so players don't accidentally drop their spells". Your answer: a chime at 10 s, ticks for the last 5.
- **Done (D127):** 10 s before the next fight a chime (the game's Spell Refresher chime); for each of the last 5 seconds a
  tick (the game's own countdown tick) and a big 5-4-3-2-1 in the upper middle of the screen under "Wand editing ends -
  the next fight starts". When everyone clicks Ready the window ends at once, without it.
- **Re-test:** T45 step 5.

Items CR-070 to CR-084 came after the playtest of 2026-12-06 evening (you and Brian, 0.3.18-dev), with your answers
from the question round of 2026-12-07. **All done in 0.3.20-dev, nothing tested in game yet:** T40-T44 (solo), M23
(multiplayer). The session's `logger.txt` was gone: Noita rewrites it at every start, and noita_dev had been started
again at 23:28 (Brian's copy has his side, if he hasn't restarted). The proxy's own log showed nothing from the mod.
Already done before this round: "Non-hosts should not be allowed to have the developer mod options" (CR-061, 0.3.17 -
your answer: an old note) and wand editing at all times (CR-069, 0.3.19).

### CR-070 · Bug: the camera flickered after dying as a polymorphed creature (2026-12-07)
- **Type:** bug · **What you reported:** "If you were polymorphed and died then the camera will flickier like crazy".
- **Cause (from the code; there was no log):** dying as a creature also runs Entangled Worlds' own polymorph-death code,
  which frees the camera and takes it back one frame later - after the spectator view had freed it. From then on the
  game's player camera pulled the view to the spectator gallery every frame while ours set it on the fighter we
  watch: two places, alternating.
- **Done (D114):** while spectating, the free camera is claimed again every frame. A second player body left behind by
  that path would also make the camera jump: it is logged (`spectating: N player bodies ...`) so a log shows it.
- **Re-test:** T40 step 7.

### CR-071 · The orbs behind the open inventory (2026-12-07)
- **Type:** UI · **What you asked:** "Move where the orb menu shows when a player is tabbed into their wands it is
  blocked by the bigger want UI, move the rounds won over to the right" (screenshot noita_B3sR2Qdl7g).
- **Done (D115):** with the inventory open the scoreboard sits at the bottom right - right of the open wand panels
  (a 16-slot wand reaches about a third of the screen) and left of the perk names the game lists down the right edge.
- **Re-test:** T40 step 5.

### CR-072 · The fight timer behind the open inventory (2026-12-07)
- **Type:** UI · **What you asked:** "move the fight timer over to the side when a player is tabben as well as that UI
  is also getting covered".
- **Done (D115):** with the inventory open the fight line (and the countdown / spectating line) is at the top right,
  under the game's health, levitation and gold.
- **Re-test:** T40 step 5.

### CR-073 · Question: "My friend was unable to deal damage to me with this wand" (2026-12-07)
- **Type:** question · Screenshot friendswand: Add Expiration Trigger, Energy Shield, Reduce Recharge Time, Rotating
  Homing, Piercing Shot, Damage Field, (empty), Pollen.
- **Answer: the wand, not the mod.** Its only spell that fires a projectile is **Pollen** (5 damage a hit), and
  **Piercing Shot takes 15 projectile damage off** whatever it modifies - each pollen hit did 0 or less (in Noita,
  negative projectile damage heals the target). Only **Damage Field** could hurt you, a little, when a pollen drifted
  within 16 px. Nothing changed; if you'd rather keep Piercing Shot out of drafts, switch it off in the pool editor.

### CR-074 · Small water pools in more maps, without regenerating them (2026-12-07)
- **Type:** arena · **What you asked:** "Add pools of water to more maps (do this retroactively without regenerating any
  of the maps if possible, some small pools to be able to put out fires would be nicer for players)".
- **Done (D123):** the maps themselves are untouched. A new tool (`tools/arena/add_pools.py`) finds flat stretches of
  floor with open air above, away from spawn points and the maps' hazards, and writes small water basins (26 px wide,
  6 deep) as separate pieces the game stamps over the map - right after it and with every clean-up stamp. **15 maps got
  2-3 pools each** (Acid Orchard, Bouncing Saw Prism, Frozen Hollow, Healing Nexus, Lava Lanterns, Fungal Caverns,
  The Work, Hiisi Base, Temple of the Art, The Vault, Mossy Grotto, Old Mine, Overgrown Ruins, Sky Isles, The Warden's
  Bowl - Frozen Hollow one). Not: maps with plenty of water already (Drowned Colosseum, Coal Pits, Underground Jungle,
  Snowy Depths, Worldroot), Flooding Grounds (it floods), the Mines (no floor flat enough), the wild arenas (the game's
  own terrain).
- **Re-test:** T44.

### CR-075 · A water flask and a random flask every fight (2026-12-07)
- **Type:** feature · **What you asked:** "The player should get a potion of water and a second random potion using the
  list that you can have at the start of any noita game (or maybe any potion?) (you always get your water potion and a
  new random potion)". Your answers: every fight start; Noita's starting-flask list.
- **Done (D119):** at every fight start your item slots become your kit: a full water flask, a full flask rolled from
  the game's own starting-flask list (mostly water, mud, swamp water, salt water, snow; sometimes blood, acid, the
  polymorph liquids, berserkium, pheromone or hastium; rarely slime or powder - the game's own odds), and your drafted
  items (CR-076). Anything else in the item slots goes (a used flask, a stone thrown away last fight); wands and spells
  are never touched. The match start no longer gives an empty flask. Host setting *Match & fights → Flasks each fight*:
  water + random / water only / none.
- **Re-test:** T42 steps 1-2.

### CR-076 · An item pick in the draft (2026-12-07)
- **Type:** feature · **What you asked:** "An Item section to the draft round (you get items back at the start of each
  round) (same as the other draft categories create a UI section where the items can be toggled and have game
  breaking/useless items off by default)". Your answers: back at every fight start; a third item - pick which one to
  drop.
- **Done (D120):** the draft has a fourth pick after the upgrade: **Pick an item** (1 of 3, +1 for round losers). The
  item is in your inventory at once (try it in the test window) and comes back, full, at every fight start. Two
  drafted items at most (the two flasks take the other item slots): with both taken, the pick shows your two - click
  the one that goes (at the deadline the oldest goes). The pool editor has an **Items** tab. In the pool by default:
  Brimstone, Thunderstone, Waterstone and 15 flasks (acid, lava, toxic sludge, oil, whiskey, slime, freezing liquid,
  teleportatium, unstable teleportatium, hastium, levitatium, berserkium, concentrated mana, flummoxium, diminution).
  Out by default: the useless or untested ones (other stones, runestones, the chaos die, healthium, the polymorph
  liquids, pheromone, water...). Banned: ambrosia, invisibility, worm pheromone. Rules: `tools/data/item_rules.json`.
  Host setting *Item pick* switches it off.
- **Re-test:** T42 steps 3-7.

### CR-077 · Only the host changes the draft pools (2026-12-07)
- **Type:** multiplayer · **What you asked:** "Only host can change what perks spells etc area able to show in the draft
  (if possible)".
- **Done (D121):** a guest's pool editor shows **the host's pools**, view only (the host's game sends them every 10 s
  and after each change); a click says only the host changes them, and the All in / All out / Reset buttons are gone.
  The custom perks' settings windows are view-only for guests too (Try still works - it only changes yourself).
- **Re-test:** M23 step 2.

### CR-078 · The host's wand-editing switch in the dev panel (2026-12-07)
- **Type:** feature · **What you asked:** "Wand editing should be enabled at all times, the hosts option in the dev menu
  should turn it on/off for everyone if possible".
- **Done (D116):** on at all times since 0.3.19; the dev panel's Player tab has **Wand editing anywhere: ON/OFF** again -
  the host's switch, for everyone: it sets the Mod Setting and every game follows within 2 s (also mid-fight; it used to
  wait for the next fight).
- **Re-test:** T40 step 3, M23 step 3.

### CR-079 · Dev panel: no big All sight button, lined up under the shield tile (2026-12-07)
- **Type:** UI · **What you asked:** "(Screenshot: noita_QcUtSwlPSn) remove the large button for "all sight: on" it
  makes the dev menu much larger than it needs to be, also align the Kilpakentta dev menu vertically next to the shield
  UI element so it looks cleaner". Your answer: right under the shield tile.
- **Done (D116):** the title row is just the fold button and the title; All sight is a switch in the Info tab (next to
  Time of day). The panel's left edge lines up with the shield tile's, a few px under it.
- **Re-test:** T40 steps 1-2.

### CR-080 · Waiting room panel: trimmed on the left, can be folded (2026-12-07)
- **Type:** UI · **What you asked:** "(Screenshot: noita_fT8guXjTRp) Trim the left side of the main UI element in the
  middle of the screen that shows up in the lobby since it is sitting behind an inventory slot and allow it to be
  minimized similar to the dev menu (as of right now it annoyingly covers too much screen right now)".
- **Done (D117):** narrower (288 instead of 310), starting right of the hotbar's last slot - and right of the dev panel
  when that is open. A **-** on its title row folds it to that row (title, timer, and the Ready button). While the
  inventory is open it folds by itself and moves under the inventory's spell row.
- **Re-test:** T40 step 4.

### CR-081 · Shield up time 0.5 s, and where to change these numbers (2026-12-07)
- **Type:** balance · **What you asked:** "Lower the base shield uptime back down to 0.5 seconds (Tell me where I can
  manually adjust these values so I don't have to prompt you)".
- **Done (D118):** 0.5 s (your saved 750 ms was moved to 500 once). **Where:** Mod Settings → Noita Kilpakenttä →
  **Shield (block)**: *Shield up time* (ms), *Shield cooldown* (s), and new: *Duration upgrade* (+600 ms per pick),
  *Cooldown upgrade (first)* (750 ms), *Later cooldown upgrades* (67 % of the one before), *Shortest gap* (500 ms).
  They are the host's and apply from the next match (test fights: the next fight). The draft's offer texts follow them.
- **Re-test:** T41.

### CR-082 · Custom perk: Monstrous Return - come back as a strong creature (2026-12-07)
- **Type:** feature · **What you asked:** "A perk that allows a player to come back chaotic polymorphed as a possibly
  enemy that exists in the chaotic polymorph pool but only one of the stronger possible enemies (right-clicking in the
  perk pool menu should allow you to toggle on and off the mobs in the chaotic polymorph enemy pool & allow the option to
  transform into them to be able to preview them in the lobby (make this intuitive to use and selecting the enemy you
  want to test should wear off after the normal polymorph amount of time))". Your answer: the creature until it dies.
- **Done (D122):** once per fight, a blow that would eliminate you turns you into a random creature from the host's pool
  instead - the game's own polymorph, with the creature's own HP and attacks, no time limit. When the creature dies you
  are out (the kill goes to whoever killed it). The pool: 43 of the game's creatures, the 23 strongest in by default
  (master wizards, Suur-Ukko, Stendari, the robots, the storm wraith ...); never the bosses or what the game itself
  never polymorphs into. **Pool editor → Perks → right click Monstrous Return:** cards with each creature moving, its
  name and HP; click = in / out; **Try** = become it for 10 s (the game's polymorph time) right there in the waiting
  room. Rules: `tools/data/creature_rules.json`.
- **Re-test:** T43 steps 1-4, M23 step 4.

### CR-083 · Custom perk: Child of the Deep - fast in water, tentacles, no drowning (2026-12-07)
- **Type:** feature · **What you asked:** "When submerged in water gain significant movement speed and nearby enemies
  get attacked with the tentacle attacked, you also can't drown in water (This should replace the existing breathless
  perk and that perk should be disabled by default)".
- **Done (D122):** never drowns; in water (any water: fresh, salt, swamp) about twice as fast (lower drag plus a push in
  the direction you hold); in water during a fight, the game's Tentacles-perk tentacle lashes at every enemy within
  90 px, each every 1.2 s. **Breathless is out of the perk pool by default.** Right click in the pool editor: speed,
  reach, how often, damage (also Mod Settings → Custom perks).
- **Re-test:** T43 steps 5-6, M23 step 5.

### CR-084 · Custom perk: Mending Sigil - stand still to heal (2026-12-07)
- **Type:** feature · **What you asked:** "While holding still and not moving gain a basic shield and start an 8s
  countdown, when this countdown completes you heal to full health (there should be a bright sigil that slowly gets
  drawn outwardly (completing and being fully drawn at the 8s mark) (like they do visually) but the sigil should be much
  of a larger radius than the base sigil size so other players are able to see when you're doing this". Your answer:
  moving or casting resets it, repeatable; hits don't.
- **Done (D122):** stand still a moment and the Shield perk's shield rises around you while a big golden sigil (radius
  100 px - the game's own small one is 60) is drawn outward ring by ring, in the style of the game's puzzle sigils; when
  it is complete (8 s) you heal to full and it starts over. Every player sees it on you. Right click in the pool editor:
  the time (also Mod Settings → Custom perks).
- **Re-test:** T43 steps 7-8, M23 step 6.

The three custom perks have their own **Modded perks** row under the game's perks in the pool editor (your mock-up
noita_dev_xEatP40RWQ); a small "i" mark means right click opens its settings.

Item CR-069 came right after the 0.3.18 build (2026-12-06). **Done in 0.3.19-dev, untested:** T39 (solo), M8
(multiplayer).

### CR-069 · Every player can edit their wands at any time (2026-12-06)
- **Type:** gameplay · **What you asked:** "make it so that all players can edit their wands all of the time".
- **Done (D113):** every player has the game's "edit wands everywhere" effect (the one the Tinker with Wands
  Everywhere perk gives) all the time - in the waiting room, during fights, while spectating. Before, only the waiting
  room gave it. Closing the inventory sends your wands to the other players at once, so a wand changed mid-fight
  fires the new way on every screen. The host's Mod Setting **Match & fights → Wand editing** can switch back to
  *Only in the waiting room*. The dev panel's "Wand editing anywhere" switch is gone (the Player tab shows a line
  instead), and the Tinker perk stays out of the pool (it would do nothing now).
- **Re-test:** T39, M8.

Items CR-062 to CR-068 came after the playtest of 2026-12-06 (four players, 0.3.17-dev, 66 fights; the log showed
no errors from the mod: the Continue choice, the 3-spell first draft, refills and stacking upgrades all ran). **All
done in 0.3.18-dev, nothing tested in game yet:** T37 + T38 (solo), M22 (multiplayer).

### CR-062 · Arena music: a folder for songs, a shuffled song each fight, a volume slider, zips without music (2026-12-06)
- **Type:** feature · **What you asked:** "make a good folder for me to put custom music that I want to play during the
  arena fights(packaged into the mod build), also create code for this mod that will randomly shuffle play from any of
  the added songs in the playlist at the same volume as the game, provide a slider within the mod settings to allow
  players to be able to turn the music down or off (and other features that make sense to have as audio settings for
  the mod). Also create an argument to pass to the mod build script that allows me to build a mod zip without the
  music." Your answers: a new song each fight, everyone hears the same song, FMOD Studio only (per-song trims).
- **Done (D106):**
  - **The folder:** `music/` (README inside; songs stay out of git). `song_settings.txt` next to them: a volume change
    in dB, a title, or `off` per song.
  - **The build:** `tools/audio/build_music.py` turns the songs into an FMOD bank in the mod (`files/audio/`). Noita
    plays only FMOD banks built with **FMOD Studio 2.01.05** - install that once (free, fmod.com account). `--check`
    lists the songs without FMOD. It uses Nolla's own template project, so the songs play on the game's music bus at
    the game's music level and follow Noita's Music volume.
  - **In game:** each fight's song is picked by the host's game (each song once before any repeats) and sent with the
    fight start, so everyone hears the same one. It starts at FIGHT!, fades out when the fight ends; a long fight goes
    on to the next song. Noita's own music fades out meanwhile.
  - **Audio settings (each player's own):** Music volume 0-100 % (0 = off, works at once), Noita's own music in
    fights (off while a song plays / keep it), show the song title ("Now playing: ..."), and a fallback playback
    through Noita's music system (restart; game volume only) in case the normal way stays silent.
  - **Zips:** `package_mod.ps1 -NoMusic` → `...-nomusic.zip`; a player on it hears no music, nothing else changes.
- **Re-test:** T38, M22. Not tested at all yet - the build needs FMOD Studio on your PC first; I checked the
  generated FMOD project's structure, not a real build.

### CR-063 · Shield: 0.75 s up, 3 s cooldown, +0.6 s per Duration pick, cooldown picks that weaken (2026-12-06)
- **Type:** balance · **What you asked:** "Raise the shield duration buff to be .6 seconds and lower the base shield
  cooldown by 1.5 seconds. Raise the base shield duration to 0.75 seconds from 0.3." and, asked about stacking: "I
  want the cooldown for the shield to actually be 3 seconds and the cooldown lowering upgrades presented when drafting
  should get weaker with each cooldown upgrade the player already has from previous rounds of drafting".
- **Done (D107):** base 0.75 s up / 3 s cooldown (your saved settings were set to these once). Duration picks +0.6 s.
  Cooldown picks: 0.75 s, then 2/3 of the previous one (0.50, 0.33 ...); the offer's title says the real amount. The
  shield always drops for at least 0.5 s between blocks: cooldown picks stop there (3.00 → 2.25 → 1.75 → 1.42 → 1.25
  s), Duration picks lengthen the cooldown past that point instead of making the shield permanent (4 Duration picks
  would have done that), and a cooldown pick worth less than 0.1 s is no longer offered. Change the 0.5 s gap if you
  want more or less.
- **Re-test:** T37 step 6.

### CR-064 · Homing Shots out of the default perk pool (2026-12-06)
- **Type:** balance · **What you asked:** "Turn off the perk that gives all your casts homing (by default but can still
  be toggled on in the UI settings)".
- **Done (D108):** *Homing Shots* (`PROJECTILE_HOMING`) is out by default like Glass Cannon; the pool editor's Perks
  tab switches it on. (*Boomerang Spells*, which homes your shots back to you, is unchanged.)
- **Re-test:** T37 step 7.

### CR-065 · Fight wins per orb from the waiting room (2026-12-06)
- **Type:** feature / UI · **What you asked:** "Add a UI element to allow you to change the amount of rounds that you
  have to play before drafting again (and adjusting the UI accordingly)". Your answer: fight wins per orb, the host's
  -/+.
- **Done (D109):** the waiting room panel has **Fight wins per orb [-] N [+]** (1-6) for the host; the others see the
  host's number. Between rounds it applies at once, otherwise from the next round; it is saved as the Mod Setting. The
  orbs split into N pieces everywhere - the top rows, the orb board and the orbs over the statues (pictures for up to
  6 pieces now).
- **Re-test:** T37 step 4, M22 step 2.

### CR-066 · The orbs only at a fight's start, and on Tab (2026-12-06)
- **Type:** UI · **What you asked:** "Make it so the rounds won UI element only shows briefly at the start of a round
  before going way, and also show it when hitting tab".
- **Done (D110):** the orb rows show during the countdown and ~3 s after FIGHT!, then fade. Tab - Noita's inventory
  key, so also whenever the inventory is open - shows a framed scoreboard at the bottom centre, where the open
  inventory leaves room.
- **Re-test:** T37 step 5.

### CR-067 · Clean panels for the dev panel and the waiting room; no overlapping UI (2026-12-06)
- **Type:** UI · **What you asked:** "Infact take some time to make sure UI pieces aren't overlapping and improve the
  readability of the noita_kilpakentta mod menu that I utilize." Your answer: "The dev panel & the waiting room UI
  needs to be cleaned up so it looks better like an actually additional to the game rather than hokey text. Create
  clean UI menu elements to clean the visual aspect up for both of these areas".
- **Done (D111, D110):** a small UI kit in the game's own style (its nine-piece frames and tabs): framed panels, real
  buttons that turn gold under the mouse (with a click sound), steppers, switches. The dev panel and the waiting room
  are rebuilt with it. Overlaps fixed: the game's big "Fight N" / "FIGHT!" banners sat on the orb rows (now our own
  FIGHT! under them), the "Eliminated - spectating" line sat on the first orb row, the kill feed ran under Noita's
  perk icons, and the folded dev panel's hint line ran into the orbs (folded it is only its title row now).
- **Re-test:** T37 steps 2, 3, 5. A screenshot of anything still overlapping helps most.

### CR-068 · Developer tools off by default (2026-12-06)
- **Type:** setup · **What you asked:** "Turn the mod tool off by default since clients don't really need it but I as
  the testing host will."
- **Done (D112):** it was already off by default - your friends had it on because the README told them to. This
  update switches it off once for everyone (switch yours back on), the README now says to leave it off, and the line
  on spawning no longer suggests turning it on.
- **Re-test:** T37 step 1, M22 step 1.

Items CR-049 to CR-061 came after the playtest of 2026-12-05 (three players, 0.3.16-dev), plus two things Claude
found in that session's log. **All done in 0.3.17-dev, nothing tested in game yet:** T35 + T36 (solo), M20 + M21
(multiplayer).

### CR-061 · Only the host has the developer tools (2026-12-06)
- **Type:** multiplayer / anti-cheat · **What you asked:** "Non-hosts should not be allowed to have the developer mod
  options in the noita_kilpakentta, and if it is impossible to hide that menu for them they should at least not be
  allowed to have those buttons do anything, (a friend gave himself 25 instances of glass cannon) there should be an
  elegant solution to this". (The log shows it: Kirby's Glass Cannons came from the dev panel's *S6: perk
  GLASS_CANNON* button.)
- **Done (one rule, D105):** in another player's game you are a guest, and the developer side is the host's.
  - **Dev panel:** a guest's is "Kilpakentta info" - the Info lines only, read-only (no tabs, no tools, no All sight).
    Every dev tool also refuses on its own for a guest.
  - **Mod Settings:** hidden, not just disabled - in a running game a guest's menu shows only their own settings
    (shield key, Developer tools = the Info view, log level, PvP takeover, on-screen errors) under a note that the rest
    is the host's. The main menu still shows everything (they may host next time).
  - **The looks are the host's:** All sight, Arena brightness, Time of day and Clear sky follow the host's game (a guest
    can't light up the arenas for themselves), and so do the arena lamps. A guest whose game started with another
    *Arena lighting* ("Fully bright" removes all darkness) is on the host's checklist and can't play until they match it.
  - Solo and the host: everything as before. The test shortcuts were host-only already.
- **Re-test:** M21.

### CR-049 · Flooding Grounds back to the previous version (2026-12-06)
- **Type:** arena · **What you asked:** "Liked that previous version of the flooding grounds let me know if you can
  roll that back". Your answer: the 0.3.15 one (the hand-made mineshaft built right before the tile tool).
- **Done:** Flooding Grounds is 0.3.15 again (D94): your CR-047 changes (narrow pipes, the bigger gap, the Mines back
  wall) and the hand-made mineshaft galleries with lofts, chimneys and the oil tank. The 0.3.16 mine (the game's own
  Mines generation) is kept in `arenas_src/archive/flooding_grounds_0.3.16_wang/` (sketch, spec, built folder, preview)
  - the tile tool stays for other maps.
- **Re-test:** T35 (it describes this version again).

### CR-050 · Glass Cannon out of the default perk pool (2026-12-06)
- **Type:** balance · **What you asked:** "Remove glass cannon from the perk draft pool by default (still able to be
  turned on from the UI for editing the pool)".
- **Done:** Glass Cannon starts out of the perk pool (new "off by default" status in `tools/data/perk_rules.json`);
  switch it on in the pool editor's **Perks** tab (CR-054).
- **Re-test:** T36 steps 2 and 4.

### CR-051 · Limited-use spells refill in the waiting room (2026-12-06)
- **Type:** feature · **What you asked:** "Make it so that limited use spells refresh everytime you visit the lobby
  between rounds".
- **Done:** they refill on the way back to the waiting room after a round (and still at every fight start, as
  before). The refill is now the game's own (the Spell Refresher's), so Unlimited Spells' endless cards stay endless -
  ours used to put them back to 3 uses at every fight start (D103).
- **Re-test:** T36 step 8.

### CR-052 · Three spells in the first draft (2026-12-06)
- **Type:** feature · **What you asked:** "The first round of drafting should allow for 3 spells to be picked".
- **Done:** a player's first draft of a match takes 3 spells (also a late joiner's first); later drafts 2, round losers
  +1 as before. Mod Settings → Match & fights → *Spells picked in the first draft* (D104).
- **Re-test:** T36 step 3.

### CR-053 · The spread upgrade out of the pool (2026-12-06)
- **Type:** balance · **What you asked:** "Remove the spread reduction option from the upgrade pool".
- **Done:** "-4 spread" is out by default; it stays switchable in the **Upgrades** tab of the pool editor.
- **Re-test:** T36 step 2.

### CR-054 · Pool editor for perks and upgrades (2026-12-06)
- **Type:** UI · **What you asked:** "Add UI for adjusting the draft pool for perk AND upgrades (wand and player)
  similar to the existing pool for adjusting spells."
- **Done:** the waiting room's **[Draft pools]** button (dev panel and Mod Settings shortcut too) opens the editor with
  three tabs: **Spells** (as before), **Perks** (every perk in the same spell-book grid; click = in / out; banned ones
  marked) and **Upgrades** (the wand and the player upgrades as two lists). Saved at once; picks use the host's pools
  (D99). The perk pick now also follows the game's stacking rules: a perk you have that doesn't stack isn't offered
  again.
- **Re-test:** T36 step 2.

### CR-055 · Player upgrades: health, speed, levitation, shield (2026-12-06)
- **Type:** feature · **What you asked:** "Add the following additional options for the upgrade phase of the drafting
  (in addition to the wand upgrades) (these should stack as well make sure they do): health (75 per upgrade), movement
  speed, fly speed, flight capacity, lower shield cooldown (by .75 seconds), raise shield duration (by .3 seconds)".
  Sizes (your answer "Medium"): movement +15 %, levitation speed +20 %, levitation time +1 s per pick.
- **Done:** the upgrade pick ("Pick an upgrade") offers them next to the wand upgrades; each tile says whether it
  changes "all your wands" or "you", and the tooltip shows the real numbers (e.g. *Max HP 175 -> 250*). They stack and
  last the whole match; a new game clears them. The shield cooldown never drops below its up time + 1 s (no endless
  shield). (D98)
- **Re-test:** T36 steps 4-6, M20 step 4.

### CR-056 · Bug: the Extra Health perk lasted one fight (2026-12-06)
- **Type:** bug · **What you reported:** "A friend had an increase health perk that he chose during the draft and it
  only lasted for one round, that should persist for the whole game".
- **Cause:** every fight start set max HP back to the starting HP (100), wiping the perk's ×1.5.
- **Done:** max HP is set when a match starts; fights only heal you to full. Perks and Health upgrades stay for the
  whole match (D97).
- **Re-test:** T36 step 7.

### CR-057 · Bug: Personal Fireball Thrower kept going in only one game (2026-12-06)
- **Type:** bug / multiplayer · **What you reported:** "A friend had hit me with a spell that gave me personal
  fireball thrower, in subsequent rounds this spell wasn't visible to me but on his client I was still throwing
  fireballs and was able to set him on fire this sync issue should be corrected".
- **Cause:** the spell puts a fireball-throwing effect (83 s) on whatever it hits. In his game his shot hit
  Entangled Worlds' copy of you; EW never syncs or cleans such effects on its copies, so that copy kept throwing
  fireballs in his game only - they burned him, while you had nothing.
- **Done:** each player's own game now decides which of these effects he has, and every game mirrors exactly that on
  its copy of him (D101). A hit that only happened on the shooter's screen is undone at once; a real one shows the
  thrower on everyone's screen. Same for Personal Lightning Caster, Tentacler and Gravity Field.
- **Re-test:** M20 step 2.

### CR-058 · Question: hits on my screen that do no damage (2026-12-06)
- **Type:** question / multiplayer · **What you asked:** "There is still a decent amount of desync where a friend sees
  their spell hitting/damaging me but I don't actually take any damage look into seeing if this is something that is
  just inherent to EW".
- **Answer:** yes, it is how Entangled Worlds works: each player's own game decides whether he was hit (every shot is
  replayed there from where the shooter appears in it, about one ping late), and EW makes the other players' bodies
  on your screen immortal. A near-miss on one screen can be a hit on the other, both ways.
- **Done (your answer "Hit markers"):** when your hit really counted in the other player's game, a yellow number with
  the damage rises over him on your screen. A hit you see without a number didn't count (D102).
- **Re-test:** M20 step 3.

### CR-059 · Match end: continue to more orbs, or a new game (2026-12-06)
- **Type:** feature · **What you asked:** "Upon the start of a new game (someone has won 3 games and filled the 3 orbs)
  there should be the option to continue the game to 5 games or to start a new game, this new game option should
  reset perks, health, wands, spells etc. But only if a new game is chosen and not the option to extend the game for a
  few more orbs". Your answer: the host picks; Continue adds 2 orbs (and can again).
- **Done:** after the final orb board the host sees **[Continue: first to 5 orbs]** and **[New game]** (two clicks);
  the others see that the host is choosing. Continue keeps everything and goes straight into the draft (everyone but
  the winner gets the loser bonus). New game takes everyone's perks and upgrades off, resets HP and gives the starting
  wands, then the opening draft. Every match start is such a new game now - the first one too (D100).
- **Re-test:** T36 step 9, M20 step 5.

### CR-060 · Found in the log: Unlimited Spells was shared with everyone (2026-12-06)
- **Type:** bug (found by Claude in the 2026-12-05 log) · Entangled Worlds treats a few perks as the whole world's
  (co-op): when Kirby picked Unlimited Spells, the host's game got it too (`spawn_perk UNLIMITED_SPELLS`), and the
  other players' games would have as well. In PvP a pick is the picker's own: that sharing is now off (D103). Also in
  the log, harmless: `Couldn't load entity: data/entities/projectiles/spear.xml` while players were polymorphed (a
  creature with no ranged attack of its own trying one - the game's own quirk).
- **Re-test:** M20 step 1.

### CR-048 · A tool that uses Noita's own generation, baked into maps; Flooding Grounds' mine made with it (2026-12-05)
- **Type:** tooling / arena · **What you asked:** whether I'd been using Noita's generation for the mine (no - my own
  rules imitating it), then: "create the tool to use the Nolla tile template and bake those samples into the maps.
  This will feel more authentic and could've easily been replicated from using the same algorithm and looking at the
  game anyways" (not publishing soon). Compare samples before picking a slice.
- **Done in 0.3.16-dev** (nothing tested in game yet - T35 solo, M19 step 6 with your friend):
  - **The tool** (D96): op `wang` lays out a biome's own wang tiles (the Mines, Coal Pits, Snowy Depths, the jungle,
    the Vault, ...) with Noita's algorithm - the herringbone Wang tiles the game uses, ported line for line - at the
    game's scale (one tile pixel = 10 world pixels), with the biome's random colours, ground and materials. It cuts the
    result to a shape, keeps doorways / shafts / solid blocks you ask for, drains pools that would pour out on load and
    makes sure every place a player fits joins the rest.
  - **Choosing:** `tools\arena\wang_samples.py <spec>` tries dozens of seeds and windows and puts the best on one
    sheet with their numbers (`arenas_src\samples\flooding_grounds_wang0.png`; finalists in the exact map look:
    `..._wang0_picked.png`). Tell me a number from a sheet to switch.
  - **Flooding Grounds' mine** is now real Mines generation (seed 28, window 57,31 - long timbered galleries with plank
    floors and posts, in the Mines' own earth with wet rock and coal), cut to your outline with its three doorways,
    the shafts and the hole in the middle. The tank now hangs from the roof on a column of earth (stone above and
    below, as drawn); the shafts lead into a chamber under it and out through the hole. Changed from the Mines' own
    contents: toxic sludge -> water, explosive powder -> coal (your "harmless" choice); oil pools that would have
    poured out at load are gone (the tank is the oil). No solid roots in the mine (they closed the 20 px galleries):
    hanging plants instead. Every open spot in the mine is reachable (the tools checked 542 points).
- **Re-test:** T35 (solo), M19 step 6.

### CR-047 · Flooding Grounds rework (narrow pipes, bigger gap, a Mines-like mine and back wall) + a 3-minute fight timer everywhere (2026-12-05)
- **Type:** arena / balance · **What you asked:** "The pipes can be wayyy narrower, still enough for a player to walk
  into and maybe a bit more so a polymorphed player can fit in there if they are larger." "The mineshaft area towards
  the top has a wood paned background which looks weird - is there any way to make it look more like the mineshaft
  level?" "The timeout until the zone starts closing at the end of a match should be upped to 3 minutes instead of 2
  (and this change should be globally)." "The mineshaft should have more of a mineshaft feel of generation (if needed
  you can change the layout of the tunnelways within the stone part of the map but at least keep the large tank of oil
  and the hole in the middle for the oil to flow down into the arena)." "Make the gap between the top of the pipes
  and the stone overhang a bit larger; the top side of the pipes can be brought down."
- **Done in 0.3.15-dev** (nothing tested in game yet - T35 solo, M19 step 6 with your friend):
  - **Pipes:** 34 px high inside at the wall end, 42 px at the mouth (was 111-119; a player is ~17 px tall, so a
    bigger creature fits too). The floor stays where it was (the stream still drains out of the mouth); the top came
    down 83 px, the walls are thinner (12 px), the flanges, bands, corbels and bell mouth scaled down to match.
  - **The gap:** the jungle bank sits on the lowered pipe tops, so it came down too (54 px at the side wall, 83 px at
    the mouth): 150 px of air under the mine's tips, 185-250 px further out (was about 70-130).
  - **The mine's inside, generated like the Mines** (D94): a map of 10 px cells - the scale of the game's own Mines
    tiles - turned into lumpy organic rock: galleries whose floors step and whose height wanders, a tall chamber, two
    lofts up under the roof reached by chimneys, a climb and a drop between the levels, small dead-end pockets, rock
    lumps on ceilings and floors, short stalactites, coal seams and soil. Kept: the stepped outline from your sketch
    with a doorway in each step's face, the oil tank in the middle, the shaft beside it, and the hole in the middle:
    the tank's oil runs down the shaft into a chamber under the tank and out through the gap between the tips. The
    tips now hang from the mass on rock pillars. Same layout every fight.
  - **The mine's back wall is the Mines' own** (D93): the dark cave wall with its scaffolding. The game won't let a
    background picture be clipped to an outline, and copying it into the mod would redistribute the game's files, so
    the mod paints it into the mine's back wall itself when Noita starts, read from your own game files. Dark wooden
    support frames stand in some passages in front of it (scenery - you pass in front of them). If the painting fails,
    a plain dark rock wall shows there instead (dev panel Info tab says which).
  - **Fight time limit 3 minutes on every map** (D95): the default is 180 s; your saved 120 moves to 180 once (a value
    you set yourself stays). The host's value counts for everyone, as before.
- **Re-test:** T35 (solo), M19 step 6 (multiplayer); T34 and M19 still stand for the flood, polymorph, tank and sea
  mines.

### CR-046 · Flooding Grounds: lush bottom, temple-brick pipes and platforms, a polymorphine flood, a mine with an oil tank, hanging sea mines (2026-12-05)
- **Type:** arena / feature · **What you asked:** a map from `drawn_arena_mockups/Flooding Grounds.png`, quite a bit
  larger than the drawing. The bottom (green) is a lush generated area; players spawn in the purple rectangles. The
  brown platforms and the two side "pipes" are temple stone, made ornate like the mountain shrines. ~10 s into the
  fight a polymorphine stream starts at the left and right edges inside the pipes and eventually floods the bottom.
  Above the pipes: a green growth layer covering them, and a cave/mineshaft outcropping hanging from the ceiling, its
  paths where you carved the grey, generated like Noita's Mines. In the middle of it (yellow) a very large tank, stone
  above and below, wooden columns on both sides that can be burned to free it so it flows down. The red circles: the
  Mines' hanging mines on chains - stepping stones up to the mine entrance at the overhang's lower tip and a hazard to
  blow up polymorphed players with. Must work in multiplayer.
- **Your answers (2026-12-05):**
  - **Flood:** *chaotic* polymorphine (a random creature from the game's **full** list, 10 s after the last touch).
    Polymorph immunity is lifted **on this map only**; polymorph spells stay banned. A creature that dies is
    eliminated (kill credit to whoever did it); when it wears off you are back with your HP and wands.
  - **Level:** it fills the lush bottom by ~60 s (the floor, the central mound and the lower platforms' feet), then
    stops. Hilltops, platforms, pipes, banks and the mine stay dry.
  - **Size:** 1.5× the drawing, ~1400×1000 (raises the 1300×740 cap).
  - **Tank:** oil every fight. Walls: normal wood (fire, blasts, digging); strong temple brick above and below.
  - **Sea mines:** 2 as drawn, one use only (every game hangs its own; the mod syncs the blasts).
  - **Pipes:** hollow corridors players can walk/fly through; the stream runs along the pipe floor.
  - **Look:** Underground Jungle bottom; ordinary (diggable) mine rock around the carved tunnels; harmless props only
    in the mine (crates, minecarts); the same layout every fight.
- **Done in 0.3.14-dev** (nothing tested in game yet - T34 solo, M19 with your friend):
  - **Flooding Grounds** (1400×1000, 1.5× your sketch, made exactly symmetric): a jungle floor with the 4 spawns
    where your purple rectangles are (two on the hilltops by the side walls, two on the floor by the central mound,
    each pair out of sight of the others at FIGHT!); the 5 platforms as ornate temple-brick cups (cornice, fluting, a
    pendant under each); the two pipes as hollow corridors of temple brick with flange rings, an inlay band with
    studs, a corbel table underneath and a flared bell mouth with keystones; a jungle bank over each pipe; the mine
    hanging from the ceiling in mine rock (coal seams, wet and hard patches, soil on the floors), your carved paths as
    three timbered tunnels and a shaft beside the tank, the entrance between its two lower tips; a planked back wall
    inside the mine, the game's jungle background everywhere else. The tools check that every spawn reaches every other
    one and the mine without digging.
  - **The flood:** chaotic polymorphine gushes from inside both pipes at the side walls from 10 s after FIGHT!, runs
    along the pipe floors (they slope to the mouths), pours over the upper platforms and fills the jungle bottom up to
    just over the central mound by ~70 s (the tools count the basin: ~65,000 px; each pipe pours ~10 px a frame for
    60 s), then stops. Every game pours the same; Entangled Worlds keeps the pixels in step.
  - **Polymorph on this map:** your permanent polymorph protection is lifted for its fights only (a drafted perk's
    protection stays; the spells stay banned). The game's own chaotic polymorph, the full creature list. While you're
    a creature it is "you": the zone hurts it, and a killing blow turns you back and eliminates you with the kill
    credit. At the fight's end you're turned back at once.
  - **The oil tank:** ~10,000 px of oil every fight, temple brick above and below, a wooden column on each side
    facing a shaft: burn or blast one and the oil pours down the shafts and out between the tips.
  - **The sea mines:** the game's own hanging mine on its own chain (3× sturdier, so you can stand on it), one under
    each tip; one use. Entangled Worlds doesn't sync these, so every game hangs its own and a blast in any game sets
    that mine off in every game.
  - Also: the arena size cap is now one fight spot (1984×1184); clean-ups no longer spill what they remove (a sea
    mine's burning liquid).
- **Re-test:** T34 (solo), M19 (multiplayer).

### CR-045 · Bouncing Saw Prism: a temple-brick map from my sketch with endlessly bouncing Giga discs; the Healing Nexus bolts the friend couldn't see (2026-12-05)
- **Type:** arena / feature / bug · **What you asked:** a map from `drawn_arena_mockups/Bouncing Saw Prism.png`, built
  of strong temple stone that black holes, the Luminous drill and whatever normally breaks temple stone can still
  break; spawns where the purple marks are; the gimmick: a Giga disc that lives the whole fight and bounces around the
  map forever at its normal speed, plus another one every 30 seconds - and it must work in multiplayer. Also: your
  friend couldn't see the Healing Nexus's healing bolts - will this map have the same problem?
- **Done in 0.3.13-dev:**
  - **Bouncing Saw Prism** (720×720): your sketch made exactly symmetric - a diamond hall, an inner box with open
    corners, a fin from each wall towards the box's corners, the prism in the middle, a spawn ledge in each tip
    (your purple marks). No spawn sees another at FIGHT!; every spawn reaches the others (checked by the tools).
  - **Temple brick:** the Holy Mountain's own brick (`templebrick_static`, durability 14). Black holes, white holes,
    the Luminous drill (digs up to 14), the Giga nuke and the holy giga bomb break it, as in the game. The disc and
    worm spells eat it too. Ordinary digging spells and explosions don't.
  - **The saws:** the game's own Giga disc, launched from your grey saw mark 1 s after FIGHT! and one more every
    30 s (at most 12). Each one: no lifetime, unlimited bounces with no speed lost, held at the Giga disc's own
    250 px/s, through players and enemies (it doesn't stop at the first one; its blade cuts every time it passes).
    Changed from the game's version: its boomerang flight back is removed, and it doesn't eat terrain (bouncing for
    minutes it would gnaw through the walls). The shield doesn't bounce it back (the shield still blocks its damage).
    **Damage is the game's:** a touch is about 60 HP and its blade ~15 HP per frame while it passes through you - one
    pass usually kills.
  - **Multiplayer:** every game runs its own discs; your game launches each one and reports where its discs are 6
    times a second; the other games put a disc back on your track only when it has drifted (>12 px) or a bounce went
    the other way, and create any disc they missed. Each player takes damage only from the discs in his own game, as
    with all damage under Entangled Worlds. The whole arena is kept streamed in during the fight, in every game.
  - **The Healing Nexus bolts:** each game only rained bolts once `DoesWorldExistAt` said the nozzle's area was ready,
    and that is false while any pixel scene there is still loading. The nozzle sits right on the seam between two
    462 px pieces of the arena, so a game needed a wide stretch around the font streamed in. It most likely lagged in
    your friend's game (the clean-up stamps keep re-stamping those pieces). Now each game rains whenever its own
    camera is close enough to see the stream, and an anchor keeps the nozzle's area streamed in anyway. The log says
    when a fountain starts raining, or why it hasn't. The saws don't wait on `DoesWorldExistAt` at all.
  - **Side fix:** the arena walls and the waiting room's stone (durability 120000) stopped every digger, but black
    holes ignore durability - they only skip materials tagged `[indestructible]`. Our three wall materials have the
    tag now. (The giga holes, worms and disc spells still eat anything; the borders are 176-288 px thick.)
- **Re-test:** TESTING.md **T33** (solo) and **M18** (with the friend). Restart Noita first (materials changed).

### CR-044 · Single-player test: explosions on loading in, sealed spawns, shotgunners one at a time; the Warden couldn't hurt the friend (2026-12-04)
- **Type:** bug (4 reports) · **What happened:** (1) bombs, explosives and mushrooms exploded as soon as a map loaded;
  (2) on a couple of maps a player spawned fully sealed off from the rest of the arena; (3) the shotgunners appeared 1
  (sometimes 2) at a time and another came only after a kill - still 3 kills to win, but not on their spawn points at
  the start; (4) from the multiplayer session: on The Warden's Bowl the friend couldn't be damaged by the missile
  tank. You plan more maps with NPC hazards.
- **Causes:**
  1. 0.3.10's **clean-up stamps** (the arena is stamped 3 more times after it loads, CR-041) paint every pixel again -
     over the props placed after the first one. The game's explosive props (propane and pressure tanks, TNT crates,
     barrels, sea mines, acid mushrooms) explode when their body is damaged like that. (Your `logger.txt`: a torch
     stand blown out of the world.)
  2. Maps with **automatic spawns** took any floor, and the cave noise leaves sealed bubbles with floors in them:
     Fungal Caverns, Snowy Depths and Mossy Grotto had spawns #2 and #4 in one. **Old Mine** was worse: its wooden
     posts ran floor to ceiling and its shaft platforms spanned the shafts, cutting the mine into closed rooms.
     Overgrown Ruins' top-corner spawns got out only through a squeeze. **Wild: Surface** had spawn pockets with no
     tunnels, so in a hillside they were buried.
  3. Noita only streams in the world around the camera. A shotgunner waits until its spawn point has loaded, so
     the far ones waited - until a kill freed a spot that had loaded.
  4. Entangled Worlds runs an enemy in **one** game only (the host's, here). The friend's game had a puppet copy that
     never fires; each rocket reached it as a separate copy, and only when several EW conditions lined up. EW even
     hands an enemy to another player when the host is 640 px away from it, and rebuilds it from the game's own
     file, without our setup. And a player only takes damage in his own game. So the rockets you saw hitting him
     were often not in his game at all.
- **Fixed in 0.3.12-dev:**
  - **Props go in after the clean-up stamps**, and clearing an area never sets anything off (things are removed with
    their explosions switched off).
  - **No sealed spawns:** a new hard rule in the arena tools - every spawn must reach every other one without digging
    (a player-sized box through air or liquids). `validate.py`, `generate.py` and `check_spawns.py` all check it; the
    spawn picker only uses the main open area. Fixed and regenerated: Fungal Caverns, Snowy Depths, Mossy Grotto
    (spawns #2/#4 moved), Overgrown Ruins (#2/#4 moved out of the alcoves), **Old Mine** (posts now hang from their
    beams, the shaft platforms are side ledges, hatches in the upper walkway - the whole mine is one open space now),
    Wild: Surface (a cave and tunnels join the pockets, like the other wild maps). All 25 maps pass.
  - **Every shotgunner at FIGHT!:** from the countdown on, each one's spawn point is kept streamed in by an invisible
    anchor (the trick Noita Arena uses).
  - **The Warden hits everyone:** every game now has its own copy of the turret; the host picks the target (the
    nearest player it can see) every 2 s and every game fires the same rocket - so each player can be hit in his own
    game. The tank no longer shows a laser sight before a shot (its own AI no longer fires). This is the pattern for
    every future NPC hazard (docs/ARENA_TOOLING.md §4.8, D85).
- **Re-test:** TESTING.md **T32** (solo) and **M17** (with the friend); T28 is updated.

### CR-043 · Upgrades on every wand, a third starting wand, 4 fight wins per orb in quarters (2026-12-04)
- **Type:** feature / balance / UI · **What you asked:** (1) a wand upgrade picked between rounds should apply to all
  wands; (2) a third starting wand with a very low mana recharge rate, a really big mana pool and lots of slots for
  big combos, that takes forever to recharge; (3) 4 fight wins before the next spell selection; (4) the orbs split into
  quarters as you win.
- **Done in 0.3.11-dev:**
  - **Wand upgrades go on every wand you carry** (they only went on the Caster). The pick panel says "(all your
    wands)" and every card's text says so too.
  - **The Reservoir**, the third starting wand (gold, ornate): empty, **16 slots**, **1500 mana** that refills at
    **20 per second** (75 s from empty), **2 s recharge**, 0.33 s cast delay. Mod Settings → **Wand 3 - Reservoir**
    tunes it. A match start now hands out Caster, Digger and Reservoir.
  - **Every wand starts each fight with full mana.** Without that the Reservoir would start a fight nearly empty
    after a big combo in the fight before.
  - **An orb is 4 fight wins** (Mod Settings → Match & fights → *Fight wins per orb*, was 2): the draft comes when
    someone wins their 4th fight of the round. Your saved 2 (the old default) is moved to 4 once; any other value
    stays.
  - **The orbs fill in quarters**: pie slices, clockwise from the bottom - bottom-left, top-left, top-right,
    bottom-right (with 2 wins per orb it is still the left half, then the right half). The same in the fight HUD, on
    the orb board and over the waiting-room statues.
- **Match length:** a duel is still first to **5 orbs**, which is now at least 20 fight wins (it was 10). If that is
  too long, lower Mod Settings → Match & fights → *Orbs to win (2 players)* (3 orbs = at least 12 wins).
- **Re-test:** TESTING.md **T31** (T16 and T26 are updated for quarters).

### CR-042 · The same maps every round; homing spells ignore players (2026-12-04)
- **Type:** bug (2 reports) · **What happened:** (1) between rounds the same maps came up each time instead of a
  shuffle; (2) homing spells didn't home to the other player - Accelerative homing should have killed the friend at
  once but neither homed to him nor hurt him.
- **Causes:** (1) not the shuffle - your log shows match 1 on 15 different arenas. Match 2 was started with *New match
  on this map* (Acid Orchard), which puts **every** fight of that match on that map (CR-031); and the Map picker for
  that shortcut also locked every *normal* match until set back to Random. (2) The game's homing only seeks entities
  tagged `homing_target` - monsters, never players. Entangled Worlds tags the other players' bodies only with its
  *home on players* lobby option, and never your own player - but each shot is replayed in every game and the victim's
  own game decides his damage: there the shot had nothing to home on and flew past him.
- **Fixed in 0.3.10-dev:**
  - The Map picker only feeds *Start a new match on this map*; **normal matches always shuffle**. A locked match says
    so on the countdown line ("map locked for this match").
  - **Every player is a homing target in every game** (your own player included - a shot never seeks the one who
    fired it). Homing spells now curve towards the other player on both screens and hit.
- **Re-test:** TESTING.md **M16** (+ T25 step 6).

### CR-041 · Second multiplayer session: immunity ignored, arenas overwritten by old terrain, slow loading (2026-12-03)
- **Type:** bug (3 reports) · **What happened:** (1) the friend had the Electricity perk but wasn't immune to
  electricity; (2) the arena loading delay still happened now and then; (3) an arena looked fresh for the first frames,
  then the wrecked terrain of an earlier fight snapped back over it. You asked for clean-up events on loading into an
  arena, or the reason Entangled Worlds overwrites the maps.
- **Causes:** (1) 0.3.9's lethal guard judged the **raw** hit, before the game applies immunities and resistances:
  electricity that would have done nothing to him still "killed" him. (3) **Entangled Worlds' world sync**: every game
  sends the chunks around its player, the EW app keeps the last copy of every chunk and writes it over everyone's world.
  An arena re-stamped where an earlier fight was got that fight's wreckage painted back over it - from EW's copy, or
  from a game that reported its saved (wrecked) chunks before its fresh stamp landed. (2) most likely the same: the
  ground under a spawn was overwritten, so the fight kept waiting for it.
- **Fixed in 0.3.10-dev:**
  - **A fresh spot every fight.** Arenas no longer rotate through four slots: every fight is stamped into a part of
    the empty world nobody has fought in yet (a grid of 140 spots, the sky ones first; the host remembers where it got to, also across
    restarts). There is no old copy of that place anywhere, so nothing old can be painted over it. (Mod Settings
    *Arena placement*: "Fresh spot each fight" - your saved "Rotate" is that now; "Re-stamp one spot" stays for tests.)
  - **Clean-up stamps on loading in** (your idea): once the arena has loaded, every game stamps its terrain again 3 times
    (every 1/3 s) before FIGHT! is allowed - anything written over it meanwhile is put right before anyone can move.
  - **The lethal guard now runs after the hit**, when the game has applied immunities, resistances and critical hits:
    an immune player is never eliminated by what can't hurt him (and critical hits are caught too now).
  - **The arena world is truly empty:** the game's fixed structures (pyramid treasure room, snow castle forge, spliced
    lava lake / tree / boss arena...) no longer appear floating in the void.
- **Re-test:** TESTING.md **M14, M15** (+ T7).

### CR-040 · First multiplayer session: two worlds, EW's ghost, players left behind (2026-12-03)
- **Type:** bug (9 reports) + design · **What happened:** (1) the friend spawned in the ceiling above the waiting room
  and dug through the wall; (2) he saw no Ready panel; (3) the host's start commands didn't move him; (4) normal terrain
  let him leave the waiting room, descend through normal biomes and take a portal into a normal Holy Mountain; (5, 8)
  Entangled Worlds' ghost took over his character, also when the arena fight started; (6) after he died and started a
  new world, every host command stopped working; (9) the world's normal generation had partly happened all session.
  You asked for one TRUE MAP everyone shares, and for the host's commands to be the truth and bring everyone along.
- **Causes found** (our code + EW's source): the two games ran **different worlds** - the friend most likely continued
  an older save, or our world check misread his run (it called any run "normal" whose player spawned after 10 s, which
  an EW client does); EW then synced terrain between two different worlds (1, 4, 9), his game built the waiting room
  somewhere else (1, 2), and the host's starts were refused with "players are in different worlds" (6). The **ghost** is
  EW's death handling when the lobby is not in EW's PvP mode (5, 8); while he was a ghost our code couldn't find his
  player (3).
- **Your choices:** arena world only · keep the four arena spots · block starts until the setup is right · a player who
  joins mid-match (or restarts) watches, then joins at the next round with the starting wands and no orbs.
- **Done in 0.3.9-dev:**
  - **One world.** The *World* setting is gone: every game with the mod is the arena world. A game that isn't (an old
    save) is checked on the ground (empty void under the waiting room = arena world) and never touched: no waiting
    room built into it, a big notice "quit and start a NEW GAME", and the host sees it in his list.
  - **Deaths never reach Entangled Worlds.** A killing blow leaves the player on 1 HP and the mod eliminates them
    itself (in a fight) or heals them (outside one) - no EW ghost in any EW game mode.
  - **The host is the truth.** Every 2 s the host says where everyone must be; any game that isn't there is brought:
    into the running fight (to watch, if it has no place in it or arrives after FIGHT!), or back into the waiting room.
    Every game reports itself every 2 s too (world, version, EW takeover, ghost).
  - **Setup checklist.** Until it's empty the host can't start anything; it lists exactly what to fix: EW game mode
    PvP, friendly fire, EW tether range 0, the PvP takeover, and every other player's game (no word from the mod,
    other version, old save, still checking, ghost). The waiting room shows the list; the Start buttons say why.
  - **Joining and leaving.** A latecomer watches fights from the gallery and joins at the next draft ("You join the
    match", starting wands, no orbs). A participant who leaves loses their place; if fewer than two players are left
    the match waits 60 s for someone to (re)join before the last one standing wins.
  - The EW PvP takeover now retries until it works (a game that learned about PvP mode late took none before).
- **Re-test:** TESTING.md **M9-M13** (and M1-M8 as before). First: everyone **New Game** from the EW app (never
  Continue), EW lobby **PvP + friendly fire**, EW Mod Settings **tether range 0**.

### CR-039 · The Healing Nexus: an arena from my sketch with a fountain of heal bolts (2026-12-03)
- **Type:** arena / feature · From `arenas_src/drawn_arena_mockups/Healing Nexus.png`, larger, mirrored, with the
  game's terrain look. Your choices: ~8 HP/s in the middle of the stream, steady until sudden death, overgrown
  sanctuary, solid stone font. **Done in 0.3.8-dev:**
  - **The Healing Nexus** (XL, 1272×720): a temple-brick font (unbreakable) hangs from the ceiling of a jungle cavern
    and rains healing bolts onto the mound at the centre. A shelf reaches in from each wall with a zig-zag tunnel near
    the wall between the upper and lower halves; spawns high on the wall ends of the shelves and low on the floor by
    the walls (as drawn). Added for play: a floating island in each upper cave, a rock on each shelf and a boulder on
    each floor slope for cover, two stepping ledges up to each tunnel's lower mouth, a small spring pool per side
    against fire. Checked: no spawn sees another; a player-sized box gets through each tunnel; the stream falls 123 px
    onto the mound.
  - New: **heal fountains** - op `fountain` in the tools; every player's game rains its own bolts and heals only its
    own player (nothing new to sync). Strength: Mod Settings → Match & fights → **Healing fountain** (HP/s in the
    middle of the stream, 0 = off). It sputters for 3 s before sudden death, then runs dry. The shield lets the bolts
    through. Dev panel → Arenas → *Stamp here* shows it flowing non-stop.
- **Re-test:** TESTING.md **T30**.

### CR-038 · Wands replaced by the starting ones going into fight 1, and when switching maps (2026-12-03)
- **Type:** bug · **What happened:** going from the opening spell select into the first arena, your wand was wiped
  and replaced with the starting wand; the same when you switched to another map with the test shortcut.
- **Causes found, fixed in 0.3.8-dev:**
  - *Switching maps* (Mod Settings → *Start a new match on this map*, dev panel → Arenas → *New match on this map*)
    starts a new match, and every match start handed out the starting loadout. **Now everyone keeps their wands and
    items there.** Only a real match start (*Start match* in the waiting room, *Start a match*) still replaces the
    inventory, before the opening draft (D40).
  - *Into fight 1:* the dev panel stayed open with all its buttons during fights, and a shot aimed at it presses the
    button under the cursor instead of firing (the same problem as CR-037). *New match on this map* (Arenas tab) and
    *Give loadout* (Player tab) sit right in the aiming area on the left: one stray shot restarts the match on fight 1
    with the starting wands, or swaps your wands. **Now the dev panel folds at the start of every fight** ([+] opens
    it for that fight; back in the waiting room it is as it was).
  - Safety nets: the starting loadout runs at most once per match, and whenever it replaces your inventory a line
    says so at the bottom left (*"Match start: your inventory was replaced with the starting wands"*; the dev panel's
    *Give loadout* says so too). If you ever see it when you didn't expect it, tell me what you clicked just before.
- **Re-test:** TESTING.md **T29** steps 4-7.

### CR-037 · The orb row and the closing zone blocked casting (2026-12-03)
- **Type:** bug · **What happened:** with the cursor over the orb row at the top (aiming upwards) the wand would not
  fire; the same in some areas of the screen while the zone was closing.
- **Cause:** in Noita every image or text a mod draws catches the mouse like a button, so a click on it never reaches
  the wand. The orb row is images, the zone's edge is four long image strips, and the HUD lines are text.
- **Fixed in 0.3.8-dev:** everything of ours that only shows something is now drawn "non-interactive"
  (`GUI_OPTION.NonInteractive`): the fight HUD (timer, sudden-death line, kill feed, the orb row, the zone edge), the
  shield tile, the statue and orb labels in the waiting room (the dummies' "shoot me" and damage numbers sat right
  where you aim), the waiting-room panel's text and the dev panel's text. Only real buttons still catch clicks. The
  fade and the orb board stay as they were: they never cover a live fight, and while the screen is black they keep
  clicks off the buttons hidden under them.
- **Re-test:** TESTING.md **T29** steps 1-3.

### CR-036 · A gimmick arena: a rocket turret in the middle, players on an arc around it (2026-12-03)
- **Type:** arena / feature · Your choices: IT-Tankki (the Hiisi rocket tank) pinned as a turret, immune all fight,
  long-range homing rockets every 2 s, blasts dig terrain as in the game. **Done in 0.3.7-dev:**
  - **The Warden's Bowl** (1120×640): a Hiisi quarry cavern; the Warden on an unbreakable plinth at the bottom centre;
    four spawns on an arc of ledges around it (two low, two high) with stepping ledges between, a split stalactite
    over the middle, a tunnel under the plinth, propane tanks on the floor. Every spawn is in the Warden's sight and
    range (step back on a high ledge to hide), but no spawn sees another at FIGHT!.
  - New: **arena turrets** - op `turret` in the tools; the host places the enemy when the fight goes live and removes
    it when the fight ends (Entangled Worlds syncs it); immune (the game's PROTECTION_ALL), pinned, and its rocket is
    the game's own one with a ~5 s flight (`files/entities/nk_turret_rocket.xml`, by reference).
- **Re-test:** TESTING.md **T28** (multiplayer: does everyone see the same rockets? - part of the M tests).

### CR-035 · Drowned Colosseum: the temple spawns were walled in by the pillars (2026-12-03)
- **Type:** arena · Two spawns (the temple tier, one per side) stood between pillars that ran from the floor to the
  roof beam - temple brick no starter wand can dig, so you were stuck. **Fixed:** a 30 px gap under all three pillars
  on each side (cut after the decoration pass, so no hanging root or moss grows into it); checked with a player-sized
  box sliding from each spawn to the tier's edge. The props also stay off the temple tier now (explosive crates on the
  second tier, oil barrels by the pool) so nothing stands in the way out.
- **Re-test:** TESTING.md **T27** step 1.

### CR-034 · Larger, grander arenas with terrain generation and useful hazards (2026-12-03)
- **Type:** arena · *"50% extra width and height ... pretty ... hazards to use to your advantage ... a grand
  feel"*. **Done in 0.3.6-dev** - a new size class **XL = 1272×720** (1.5 × L) and two maps:
  - **Drowned Colosseum** - an ancient colosseum in a vast cavern: stepped stands, ruined temple fronts, a great arch
    over the flooded pit with a spire. Hazard combos: oil chandeliers (oil floats on the pool) + lava braziers on the
    spire and the temple pediments to light it; explosive crates and oil barrels on the stands.
  - **Worldroot** - a colossal tree in a glowing mushroom cavern: three branch levels, a root tunnel, a hollow heart.
    Toxic-sludge fruit hangs under the branches; two lava embers in the heart can set the whole (wooden) tree on
    fire; spring pools in the corners put you out. Giant blue mushrooms and ledges are the side platforms.
  - Both mirrored, 4 spawns each, no spawn can see another at FIGHT!; all spawns and the 16 orbs checked in the
    stamped tiles. The four arena slots in the sky moved 2048 px apart so XL arenas never overlap.
  - The last test's `logger.txt` was clean (only the game's own harmless lines) - nothing to fix.
- **Re-test:** TESTING.md **T27**.

### CR-033 · A script that packages the mod for a friend, with instructions (2026-12-03)
- **Type:** feature / tooling · **Done:** `tools\setup\package_mod.ps1` (VS Code task *NK: package mod (zip)*) now
  builds `dist\noita_kilpakentta-<version>-<date-time>.zip` with the mod folder and `README_FIRST.txt` for your
  friend - what they need (Noita, the Entangled Worlds app in your version), where the mod goes, the first-time
  settings, how to join your session, what to send back, troubleshooting. Run it again after any change: it runs
  the checks, stamps the build (date + time) into the mod, and keeps only the newest zip. The game shows the build
  (*"Noita Kilpakentta 0.3.5-dev build 2026-12-03 15:22 active"*) and players compare it, so a friend on an older zip
  gets a version-mismatch warning. Edit the instructions in `tools\setup\friend_readme.txt`.
- **Use:** run it, restart your own Noita, send the zip.

### CR-032 · Orbs as the round circles, and smoother transitions between fights (2026-12-03)
- **Type:** feature / UI · Your choices (grilled 2026-12-03): the game's own flaming orbs, the flame outlines an orb
  until it is complete, pieces fill left half then right half (thirds with 3 fight wins per round), the orb board +
  fade between fights, small orbs at the top centre, your orbs blue and everyone else's red, real orbs over the
  statues in the waiting room, half orbs empty again when someone completes an orb (as in ROUNDS). **Done in
  0.3.5-dev:**
  - **HUD:** one row of small orbs per player under the fight timer (replaces the text scoreboard).
  - **Orb board** after every fight: the winner's new piece fades in; a completed orb flashes, its flame goes out and
    the game's orb sound and sparkle play; other players' lost halves go dark. A completed orb now shows for 5 s
    (*Orb complete pause*) before everyone goes to the waiting room - it used to send you there at once.
  - **Fades:** the screen fades to black just before every teleport (next arena, waiting room) and fades back in once
    the destination has loaded; FIGHT! waits until the countdown has been visible for a moment.
  - **Waiting room:** each player's orbs float over their statue as real orbs (the game's sprites and rising sparks).
  - The orbs are the game's own images, read from your game files; the dark/red discs on top are the mod's own art.
- **Re-test:** TESTING.md **T26**.

### CR-031 · Start a completely new match on a chosen map (testing) (2026-12-03)
- **Type:** feature · *"its a pain to switch maps for testing"*. **Done in 0.3.5-dev:** Mod settings → Test shortcuts
  → **Map** (click / right click to step, or pick from a list - replaces the old typed *Always use arena*) and
  **[Start a new match on this map]**: drops the running match without a result, resets scores and orbs, gives
  everyone the starting loadout and goes straight into fight 1 (no opening draft); every fight of that match is on
  that map (your choice). Also in the dev panel → Arenas → **New match on this map**.
- **Re-test:** TESTING.md **T25**.

### CR-030 · Lua error when the sparring enemies killed you (2026-12-03)
- **Type:** bug · `logger.txt`: *LUA ERROR in fight update: fight_client.lua:49: attempt to index local 'f' (a nil
  value)*. **Cause:** solo, the mod's messages are delivered at once - your death message ended the fight (and, at the
  end of a round, sent everyone to the waiting room) before the code that puts you in the spectator box ran, so it
  found no fight. **Fixed in 0.3.5-dev:** you enter the spectator box first, then the death is reported; and the end
  of a round no longer moves anyone synchronously (the orb board comes first, CR-032).
- **Re-test:** TESTING.md **T26** step 4.

### CR-029 · Lava version of the orb map: "Lava Lanterns" (2026-12-03)
- **Type:** arena · Your choice: a different, volcanic look. **Done in 0.3.4-dev:** `lava_lanterns` (896×480): a wide
  volcanic hall of lava-proof rock (dense rock and volcanic rock - none of it melts) with 10 lava orbs: lanterns hanging
  on hardened-steel chains over a stone arch, braziers on two basalt columns, lanterns under the floating slabs. A
  central obelisk on the arch breaks the long sightlines; a small water pool on each mesa turns lava into rock. Same
  shatter rule as the acid orbs (CR-028).
- **Re-test:** TESTING.md **T24** step 7.

### CR-028 · Open jungle map with breakable acid orbs: "Acid Orchard" (2026-12-03)
- **Type:** arena / feature · Your choices: designed jungle (not the game's wild generation), orbs shatter on any
  crack. **Done in 0.3.4-dev:**
  - `acid_orchard` (896×480, the widest the tools allow): a big open jungle hollow (58 % open air) under a canopy of
    roots and vines, floating islands, a central stalactite; spawns on the side terraces and the high islands (no
    spawn can see another at FIGHT!).
  - 10 acid orbs in precarious spots: hanging from the canopy on roots, on spires, under the high islands, half sunk
    into the cliffs - never above a spawn.
  - **Hazard orbs** (new): glass of a new brittle material (`nk_orb_glass`, vanilla's tank glass: acid can't corrode it
    and lava can't melt it, but any shot that touches terrain chips it). The mod watches every orb's glass ring: the
    first hole anywhere shatters the whole shell into falling glass and all the liquid pours out at once. Shots that
    never touch terrain (arrows, discs, rubber balls) bounce off. Every fight starts with whole orbs.
  - Tools: new arena op `orb` (ARENA_TOOLING.md §4.7); `validate.py` checks orbs (sealed, clear of spawns, not hanging
    over one, exposed enough to hit); `check_spawns.py` re-checks them in the stamped tiles: all 20 OK.
- **Re-test:** TESTING.md **T24**.

### CR-027 · One error in the 0.3.3 test's logger.txt (2026-12-03)
- **Type:** bug · `Lua (CallSpawnFunction) error at nk_void.lua: Couldn't find function: spawn_portal` - the portal
  marker in the vanilla Holy Mountain top piece the waiting room loads. Harmless (the marker did nothing) but noisy.
  **Fixed in 0.3.4-dev:** the arena world's biome script now answers every marker the engine can call (its whole marker
  table plus the temple pieces' own markers: 17 more no-op functions). The log had no other errors.
- **Re-test:** TESTING.md **T24** step 10.

### CR-026 · The 0.3.2 Mod Settings never loaded (found in logger.txt, 2026-12-03)
- **Type:** bug · `logger.txt`: *Error loading lua script mods/noita_kilpakentta/settings.lua ... unfinished string*.
  Three descriptions had a raw line break inside their quotes, so the game rejected the whole settings file: the new
  **Test shortcuts** and **Shield (block)** sections never showed (the mod ran on built-in defaults). **Fixed in
  0.3.3-dev**, and `check_lua.py` now catches this kind of error (its parser had accepted it).
- **Re-test:** TESTING.md **T22** step 3.

### CR-025 · Sparring enemies missing or outside the arena (2026-12-03)
- **Type:** bug · **Cause:** the arena streams in piece by piece (Noita keeps ~12 chunks loaded). An enemy whose spawn
  point had not loaded after 5 s was spawned anyway, into empty space, and fell out; and an enemy whose area streamed
  out came back later with a new id, so it was never cleaned up and could turn up in a later fight on the same sky
  slot. **Fixed in 0.3.3-dev:**
  - an enemy spawns only where the world has loaded **and** there is floor under the spot and room above it; a spot
    that stays unusable is swapped for another free spawn point - never the void;
  - every enemy keeps itself and its surroundings loaded for the fight, carries its fight number, and any sparring
    enemy from another fight or an old save is removed; one that leaves the arena is put back on its spawn point;
  - the fight counts real deaths, so a vanished enemy is respawned instead of giving you a free win;
  - players: FIGHT! only once the floor under your spawn exists (you are held there, at most 20 s, instead of falling);
  - new tool `tools/arena/check_spawns.py`: all 4 spawn points of all 14 designed arenas checked in the exact tiles
    the game stamps - inside the arena, room above, floor below: **0 problems** (wild arenas use the game's own
    generated ground and are skipped).
- **Re-test:** TESTING.md **T23**.

### CR-024 · Triggers, expiration triggers and multicasts hardly ever offered (2026-12-03)
- **Type:** balance / feature · They were buried in the 79-spell Damage and 152-spell Modifier columns. **Done in
  0.3.3-dev** (your choice): a sixth draft column **Combo** - every spell with a trigger, timer or expiration trigger,
  Add trigger / timer / expiration trigger, long-distance and teleporting casts, and all multicasts and formations
  (39 spells) - 2 offered every draft, so a draft now shows **12 spells**. It's a tab in the pool editor too.
- **Re-test:** TESTING.md **T17** step 1, **T21** step 8.

### CR-023 · A wand being edited in the waiting room was suddenly replaced ("an insignia lit up") (2026-12-03)
- **Type:** bug · **Cause:** while the inventory is open, its wand panels lie over the mod's waiting-room bar and the
  dev panel, and a click meant for a spell slot also pressed **Start match** (or the dev panel's Start match). A
  match start shows its big banner (the "insignia") and gives everyone the starting loadout - which replaced the wand.
  0.3.1 made it worse: the host no longer had to click Ready first. **Fixed in 0.3.3-dev:** no mod buttons while the
  inventory is open (waiting-room bar shows a note, dev panel folds), and **Start match** takes two clicks.
- **Re-test:** TESTING.md **T22**.

### CR-022 · The shield's HUD "messed up the hotbar" - wands not shown properly (2026-12-03)
- **Type:** bug · **Cause (most likely):** not the new tile itself but the right-click throw lock that came with it:
  it marked the hotbar's wands and flasks *permanently attached* during fights - the exact flag the game uses for
  always-cast spells, which it keeps out of the normal slots. **Fixed in 0.3.3-dev:** the flag is gone (and removed
  from wands saved with it); throwing is blocked by cancelling the throw instead. The indicator is now a plain dark
  tile (no hotbar slot art), still under the left end of the hotbar.
- **Re-test:** TESTING.md **T20** steps 1 and 3. If the tile still overlaps your hotbar, tell me where it sits.

### CR-021 · Shield (block / parry) with the Shield perk's look + cooldown display by the hotbar (2026-12-02)
- **Type:** feature · **Checked first:** the shield was **not** implemented (the design only listed a ROUNDS-style
  block as a later idea). **Done in 0.3.2-dev** (your grilling answers):
  - in fights, **right-click** raises the Shield perk's full-circle shield for **0.3 s**, then a **4 s** cooldown;
  - anything that reaches it - players' spells, the shotgunners' bullets, any projectile - flies **straight back**
    at whoever shot it and now counts as yours; your own shots pass through;
  - **no damage at all** while it's up;
  - **throwing is off in fights** (right-click is the shield there); in the waiting room right-click throws as usual;
  - a hotbar-style slot with the Shield perk icon under the hotbar shows ready (`RMB`), `UP`, `reflected!`, or the
    cooldown running down with seconds left;
  - Mod Settings → **Shield (block)**: on/off, your key (right mouse / Q / Left Shift), up time, cooldown.
  - Multiplayer: everyone's game raises your shield and reflects too (needed for the reflected shot to hurt the
    shooter in Entangled Worlds); tiny timing differences between players are possible.
- **Re-test:** TESTING.md **T20**.

### CR-020 · Spell-pool editor in the style of the spell book (2026-12-02)
- **Type:** feature · **Done in 0.3.2-dev:** every spell in the game in a grid built from the game's own spell-book
  art (Progress menu boxes, tabs, frame) with the spell icons; one tab per draft column (Damage, Digging, Modifiers,
  Support, World).
  - **Left click** = in / out of the draft pool; **right click** = a small menu to move the spell to another column.
  - Banned and excluded spells are there too: out of the pool to start with, marked with a warning icon, the tooltip
    says why (e.g. "floods the arena"); you can switch them on.
  - *All in*, *All out*, *Reset tab*, *Reset all*; a warning when a column has too few spells for the draft.
  - Opens from the waiting room (**[Spell pool]**), the dev panel (**Spell pool**) and Mod Settings → Test
    shortcuts → **Edit the draft spell pool**. Saved at once; drafts use the **host's** pool from the next draft on.
- **Re-test:** TESTING.md **T21**.

### CR-019 · 3 wins against the shotgunners and no spell select (2026-12-02)
- **Type:** bug / question · **Where:** solo, 0.3.0-dev
- **Answer:** the draft only happens in a **match**. The dev panel's *Start fight* buttons are **test fights**:
  endless practice where the wins just count up ("Wins: you 3") - no rounds, no drafts. In a match a round is 2
  fight wins, then the draft. (The release build doesn't write the mod's log lines, so this is from the code: the
  match path itself checks out.)
- **Changed in 0.3.1-dev so this can't happen by accident:**
  - the dev panel's Fight tab now starts with **Start match** (plus the new shortcuts, CR-018); test fights are
    labelled *"endless practice, no rounds or drafts"*;
  - the host no longer has to click Ready: alone, **[Start match]** is there right away;
  - a draft that arrives while you're still in an arena takes you to the waiting room first.
- **Re-test:** TESTING.md **T16**.

### CR-018 · Buttons to force the between-rounds stage and to win a round (2026-12-02)
- **Type:** feature · **Done in 0.3.1-dev:** Mod Settings → **Test shortcuts** (top of the list, in a run, host):
  **Go to the between-rounds stage now**, **Win the current round**, **Start a match**. The menu can't reach the
  running game directly, so a click queues the command and it runs as soon as you close the menu. The same three
  are in the dev panel's Fight tab (*Start match*, *Draft now*, *Win this round*), which act instantly. Both
  shortcuts start a match first when none is running; *Draft now* drops a running fight without a result and the
  match continues afterwards.
- **Re-test:** TESTING.md **T18**.

### CR-017 · Loading between fights and rounds takes 10-15 s (2026-12-02)
- **Type:** bug · **Cause:** before **FIGHT!** the game waited until the *whole* arena, including its thick border
  (up to 1424×832 px), was loaded. Noita only keeps about 12 chunks of 512 px loaded around the camera
  (`STREAMING_CHUNK_TARGET`), so while you stand at your spawn that never happens: every fight sat out the 15 s
  safety timeout. The waiting room had the same check (temple + border), plus a 15 s hold on every return.
- **Fixed in 0.3.1-dev:**
  - a fight starts when the countdown is over and the ground **around your own spawn** has loaded (normally well
    before the 3 s countdown ends); safety timeout 5 s instead of 15 s;
  - the waiting room releases you as soon as the room around your arrival spot exists (at most 5 s);
  - things that need ground under them now wait for their own spot instead: props and vines in the arenas, the
    sparring enemies (each spawns once its spawn point has loaded) and the waiting-room statues.
- **Re-test:** TESTING.md **T19**.

### CR-016 · Solo test fights: a shotgunner for every missing player (2026-12-02)
- **Type:** feature · **Done in 0.3.1-dev:** every spawn point no player uses gets a sparring enemy (default Hiisi
  shotgunner), so alone on a 4-spawn arena you face 3. Mod Settings → Solo sparring → *Sparring enemies (max)*
  (default 8) caps it; the old *How many* setting is gone. Solo matches always use them; test fights unless
  switched off.
- **Re-test:** TESTING.md **T16** step 4.

### CR-015 · Spell draft: 10 spells, 2 per category, with the spell-book icons (2026-12-02)
- **Type:** feature / UI · **Done in 0.3.1-dev** (the GAME_DESIGN.md §6.1 rules):
  - five columns - Damage, Digging, Modifiers, Support, World - with **2 spells each**; you pick **2** (round
    losers 3) and press **[Confirm]**;
  - each spell is drawn like a spell card in the inventory: the game's own card background for its type and its
    own icon (both loaded from your game files), with name, description and uses on hover;
  - right-click (or **F**) a spell you didn't pick to **freeze** it: it is guaranteed in your next draft, which
    then shows 2 fewer spells;
  - spells get stronger each draft (vanilla spawn tiers); rarer spells are rarer, as in the game;
  - perks and wand upgrades are icon tiles too (perk icons; the game's wand-stat icons);
  - new Mod Settings (Match & fights): *Spells offered per category*, *Spells picked per draft*, *Freezing*.
  - Found while doing it: in multiplayer the pick timers used the host's frame counter on every client, which
    could make other players auto-pick instantly. Fixed (each client converts to its own clock).
- **Re-test:** TESTING.md **T17**.

### CR-014 · Waiting room edges cut off, different coloured stone (2026-12-02)
- **Type:** UI / arena · **Done in 0.3.1-dev:** the waiting room is now the **whole** Holy Mountain shrine - the
  game's left, middle and right temple pieces side by side, exactly as the game places them - instead of only the
  middle piece. Everything around the room is temple brick: open edges, the strip under the halls and the **exit
  shaft on the right (blocked)** are filled with a new unbreakable copy of the game's temple brick
  (`nk_temple_wall`), and the outer border uses the same brick instead of dark rock. Both water tanks are complete
  and refill; the statues are spread along the hall. Every rebuild (each return between rounds) also clears the room
  itself - spills, rubble - and fixes an older save's leftover dark rock, so no New Game is needed.
  - Also silenced `Couldn't find function: spawn_all_perks` in `logger.txt` (a perk marker inside the temple image).
- **Re-test:** TESTING.md **T15**.

### CR-001 · Red error text fills the left side of the screen (2026-12-02, from the first test run)
- **Type:** bug / UI · **Where:** dev panel buttons · build 0.2.0-dev
- **What happened:** pressing dev panel buttons (e.g. *Start fight*) printed a red Lua error that covered the left
  side of the screen. `logger.txt`: `EntityGetFirstComponentIncludingDisabled ... param 3 wasn't a string` from
  `death.arm` ← `fight_client.on_fight_start` ← `start_fight`.
- **Fixed in 0.2.1-dev:**
  - Root cause: `player_util.comp()` passed a `nil` tag to the API (Noita rejects an explicit nil for optional
    string arguments). Every HP/levitation/lock helper went through it, so fight start aborted and the Player tab
    errored every frame.
  - New Mod Setting **Developer → On-screen error log** (restart): **Hidden** (default; magic numbers
    `DEBUG_LOG_NEVER_VISIBLE` + `DEBUG_LUA_DONT_REPEAT_ERRORS`), *Show each error once*, *Vanilla*.
  - The mod's hooks now run under an error guard: each distinct error is printed once with its traceback
    (console + `logger.txt`) and counted in a one-line *"Lua errors: N"* under the dev panel title.
  - Also fixed while checking the fight flow: the cleanup at **FIGHT!** deleted the arena lamps placed at fight start.
- **Re-test:** TESTING.md **T9**, then T4–T5 (fights never got past the start before).

### CR-002 · Always daytime so arenas are visible (2026-12-02)
- **Type:** feature · **Fixed in 0.2.1-dev:** Mod Settings → Developer → **Time of day** (default *Always noon*;
  also morning / evening / night / vanilla cycle; applies immediately) and **Clear sky** (default on: no fog or cloud
  darkening). Info tab button cycles the time of day. Implementation: `files/scripts/world/environment.lua` freezes
  `WorldStateComponent.time` every frame on every client.
- **Re-test:** TESTING.md **T10**.

### CR-003 · Livelier, natural-looking arenas using Noita's own generation (2026-12-02)
- **Type:** arena / feature · **Done in 0.2.1-dev (two techniques, see DECISIONS D25–D26):**
  1. **Natural arena generator** (`tools/arena/natural.py`): flowing warped-noise rock, organic tunnels/caverns,
     natural ledges, stalactites/icicles, and a *naturalize* pass that paints the game's own vegetation materials -
     grass on top surfaces (over soil), moss, hanging roots, ceiling plants (the game grows hanging plants on them),
     tone patches and ore veins - plus procedural back walls, the game's rough material edges, and hanging vanilla
     vine entities. New maps: **mossy_grotto, overgrown_ruins, frozen_hollow, sky_isles, old_mine** (tag `natural`).
     The first 11 maps are now tagged `classic`.
  2. **Wild arenas** (experimental, tag `wild`): a frame (unbreakable border, spawn pods, spectator box, a carved
     central cave) stamped around terrain **the game generated itself** - real Mines, Coal Pits, Jungle, Snowy
     Depths, deep biomes or surface. Sites are found from the vanilla biome map at build time. Enemies and loot
     inside are removed; props, plants and structures stay. **wild_mines, wild_jungle, wild_frost, wild_depths,
     wild_surface.** Not in the random pool unless *Arena pool tags* contains `wild`; dev panel can frame the
     terrain around you anywhere.
- **Re-test:** TESTING.md **T11** (natural) and **T12** (wild). Previews: `arenas_src/previews/*.png` (textured now).

### CR-004 · Is there a log for the test? (2026-12-02)
- **Type:** question · **Answer (corrected in 0.2.2-dev):** the noita_dev.exe **console window** shows every
  `[noita_kilpakentta]` line. `C:\Program Files (x86)\Steam\steamapps\common\Noita\logger.txt` (latest run) only gets
  engine messages and Lua errors, not `print()` output. Since 0.2.2-dev each new error the mod catches in solo mode is
  also written to `logger.txt` once (`[noita_kilpakentta] LUA ERROR in …`).

### CR-005 · Natural arenas are very dark inside (2026-12-02, second test run)
- **Type:** bug · **Where:** T11 · build 0.2.1-dev
- **Cause:** the default lighting mode *No fog* switched the shader's fog-of-war block off, but that block's default
  value means "fully fogged", so every place without open sky (inside every arena, lamps included) was multiplied to
  near-black.
- **Fixed in 0.2.2-dev:**
  - the shader patch now marks everything as revealed (vanilla-like cave ambient, and the warm lamps actually shine);
  - new **Arena brightness** (Mod Settings → Developer, default 50 %, instant): a minimum light level everywhere,
    set every frame through a shader parameter;
  - lamps are now generated in open air for every arena (above each spawn, then spread out) instead of a fixed grid
    that often sat inside rock;
  - back walls of the natural arenas are lighter.
- **Re-test:** T13 steps 1 and 3, T8.

### CR-006 · "All sight" toggle (2026-12-02)
- **Type:** feature · **Done in 0.2.2-dev:** **All sight** = everything fully lit, instantly: a button next to the
  dev panel title (always visible, also mid-fight) and Mod Settings → Developer → *All sight*.
- **Re-test:** T13 step 2.

### CR-007 · Bigger border so the sky can't be seen around sky arenas (2026-12-02)
- **Type:** arena · **Done in 0.2.2-dev:** designed arenas get a frame of dark rock (512 px left and right, 256 px
  above and below), far enough that the camera never shows the sky past the border. It's drawn as background
  sprites: purely visual, no terrain, nothing to simulate or sync. Old back walls and frame sprites are removed before
  each re-stamp so they no longer pile up. Wild arenas are surrounded by real terrain and get no frame. The sky
  *inside* Sky Isles and Sky Bridges (their theme) is unchanged - say if you want back walls there too.
- **Re-test:** T13 steps 1 and 4.

### CR-009 · More natural arenas: one per Noita layer, with that layer's background and hazards (2026-12-02)
- **Type:** arena · **Done in 0.2.3-dev:** nine new maps (tag `layer`):
  `layer_mines`, `layer_coal_pits`, `layer_snowy_depths`, `layer_hiisi_base`, `layer_jungle`, `layer_vault`,
  `layer_temple`, `layer_hell` and the side biome `layer_fungal`.
  - **Backgrounds:** the game's own background of each layer (`data/weather_gfx/background_*.png`), tiled behind the
    arena at runtime and loaded from your game files by path, so nothing is copied into the mod. The older natural
    maps now use them too (Mossy Grotto and Old Mine: Mines; Overgrown Ruins: Temple; Frozen Hollow: Snowy Depths).
  - **Hazards faithful to each layer,** taken from the vanilla terrain templates and spawn lists: oil and toxic
    sludge in the Mines, TNT seams and sea mines in the Coal Pits, toxic sludge and TNT in the Hiisi Base, toxic
    sludge in the Vault, lava in the Temple and Hell, acid gas and acid mushrooms in the Fungal Caverns.
  - Acid never forms pools in the real game; it comes in tanks (Vault) and fungi/gas (fungal biomes), so that's how
    it appears here.
  - "Poison" isn't a terrain material in Noita; its terrain form is toxic sludge, used where the game has it.
  - **Props** (explosive boxes, propane and pressure tanks, oil/toxic barrels, sea mines, torch stands, acid
    mushrooms) are spawned by the host only, and Entangled Worlds syncs exactly those files to the other players.
  - New generator ops: `flood` (natural pools, optionally frozen over), `beams` (mine supports), `room` (built
    rooms with doors), `bushes`, `props`.
- **Re-test:** TESTING.md **T14**.

### CR-010 · Solid big borders instead of a rock background (2026-12-02)
- **Type:** arena · **Done in 0.2.3-dev:** the 0.2.2 rock *background* frame is gone. Every arena (designed and
  wild) is now wrapped in a **solid unbreakable wall**: 288 px left/right, 176 px above/below, of `nk_arena_wall_dark`.
  It's part of the stamped pieces, so it blocks digging, explosions, Long-Distance Cast and teleport tricks, and it's
  thick enough that the camera never shows past it. Eliminated players wait in a sealed room carved into the top
  wall. The damage zone and sudden death use the playable inside, not the wall.
- **Re-test:** TESTING.md **T13** steps 1 and 4.

### CR-013 · Phases 3-5: matches, starting loadout, progression between rounds (2026-12-02)
- **Type:** feature · **Done in 0.3.0-dev:**
  - **Matches (Phase 3):** click Ready in the waiting room; the host's **Start match** works once everyone is
    ready. Fights give points (a round = 2 fight wins); rounds win the match (5 in a duel or solo, 3 with 3-4
    players). Between fights you go straight to the next arena; after a round, back to the waiting room. A
    scoreboard shows during fights; the waiting room shows standings after the match (Ready + Start = rematch).
    Solo matches are against the sparring enemies.
  - **Loadout (Phase 4):** at match start the inventory is wiped, then everyone gets the two preset wands (one
    random starter spell, the same for all), an empty flask and full HP.
  - **Progression (Phase 5):** before fight 1 and after every round, in the waiting room:
    - pick a spell, a perk and a wand upgrade from panels (you're frozen while a panel is open);
    - then a test window that ends when everyone is Ready (at most 60 s).
    - Until Phases 6-8 the offers are basic: random allowed spells (better tiers each phase), random allowed perks,
      and 7 simple wand-stat cards for the Caster wand. Round losers see one extra offer.
- **Re-test:** TESTING.md **T16** and **T17**.

### CR-012 · Phase 2b: empty arena world + Holy Mountain waiting room (2026-12-02)
- **Type:** feature · **Done in 0.2.4-dev:** Mod Settings → **World** = Arena world (default; restart + New Game)
  gives an empty world: the waiting room at the start, the arenas in the void, and 7 zones of real biomes for the
  wild arenas. The waiting room is the game's own Holy Mountain (loaded from your game files), sealed in rock.
  Inside it nobody can be hurt, wands can be edited anywhere, there is one damage statue per player (rising damage
  numbers, last hit / DPS / total), and the hall pool always refills with water. Players with a different World
  setting are reported, and fights won't start until it matches.
- **Re-test:** TESTING.md **T15**.

### CR-011 · Remove all non-generated arenas (2026-12-02)
- **Type:** arena · **Done in 0.2.3-dev:** the 11 first-generation blocky "classic" maps (`proving_grounds`,
  `twin_spires`, `crumbling_caverns`, `pillar_garden`, `sky_bridges`, `mole_warren`, `hollow_heart`, `magma_works`,
  `acid_baths`, `twin_keeps`, `timber_town`) and the hand-drawn test map `my_arena` are out of the game. Nothing was
  deleted: specs, the hand drawing and the built folders are in `arenas_src/archive/` with restore steps in its
  README. The game now has 19 arenas: 9 layer maps, 5 other natural maps (Mossy Grotto, Old Mine, Overgrown Ruins,
  Frozen Hollow, Sky Isles) and 5 wild arenas (only when the pool tag is `wild`). The hand-drawing tools stay.
- **Re-test:** T0 step 2 shows `Arenas: 19`; random fights only use natural maps.

### CR-008 · Read the log of the second test (2026-12-02)
- **Type:** question · **Findings:**
  - no Lua errors;
  - three engine warnings `GridWorldThreadImpl::IMPL_AddUpdateAABB() - trying to add a huge area. Might cause
    crashes`: one per arena stamp (the whole 848×480 scene at once). **Fixed:** arenas are now stamped in pieces of at
    most 512 px, like the game's own large scenes;
  - the dev build's profiler (`profiler_data.txt`) shows the mod costs ~0.08 ms per frame on average (one 79 ms spike,
    likely an arena stamp) - not a lag source;
  - the profiler also shows the game's player-death hook ran once, i.e. a real death happened in that run. Solo runs
    only intercepted deaths during fights; **fixed:** death interception is now on for the whole solo run.
- **Re-test:** T13 step 4 (no new "huge area" lines), T5 step 3.
