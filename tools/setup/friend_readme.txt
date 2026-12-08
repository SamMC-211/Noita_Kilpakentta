NOITA KILPAKENTTÄ - test build
Version {{VERSION}}, build {{BUILD}}

Thanks for helping me test! This is a round-based PvP arena mod for Noita that runs on top of the
multiplayer mod Entangled Worlds. We fight in small arenas; between rounds everyone picks new
spells, a perk and a wand upgrade.


==================================================================================================
WHAT YOU NEED
==================================================================================================
1. Noita on Steam (the normal branch, up to date).

2. The Entangled Worlds app, version {{EW_VERSION}} (the same version as mine).
   Download it here: https://github.com/IntQuant/noita_entangled_worlds/releases
   Unzip it anywhere you like (lots of people use the Noita folder) and start noita_proxy.exe once.
   It finds Noita and installs its own mod ("Quant's Entangled worlds") into Noita by itself.

3. This zip.


==================================================================================================
INSTALL (OR UPDATE) THIS MOD
==================================================================================================
1. Close Noita.
2. Open Noita's folder: in Steam, right-click Noita > Manage > Browse local files.
3. Open the "mods" folder in there.
4. If there is already a folder called "noita_kilpakentta" (an older test build), DELETE it first.
5. Copy the folder "noita_kilpakentta" from this zip into "mods".

   Check: this file must exist:     mods\noita_kilpakentta\mod.xml
   Not one folder too deep:         mods\noita_kilpakentta\noita_kilpakentta\mod.xml   <- wrong

Your settings are kept when you update (Noita stores them, not this folder).


==================================================================================================
FIRST TIME ONLY: SETTINGS IN NOITA
==================================================================================================
1. Start Noita (from Steam is fine for this step).
2. Main menu > Mods:
   - Set "Unsafe mods" to Allowed. Entangled Worlds needs this because it comes with its own
     program code. This test mod itself is a normal, safe mod.
   - Enable "Quant's Entangled worlds" and "Noita Kilpakenttä (dev)".
3. Still in the Mods menu, open Mod settings > Noita Kilpakenttä:
   - Developer > "Take over EW PvP": leave it ON.
   - Developer > "Developer tools": leave it OFF - the panel is for the host's testing.
   - Audio > "Music volume": the arena music, your own volume (0 % = off).
4. Quit Noita.


==================================================================================================
PLAYING A TEST SESSION
==================================================================================================
1. Start the Entangled Worlds app and join my lobby (accept my Steam invite, or paste the lobby
   code I send you). I pick the game mode and the other lobby settings - you don't have to.
2. Start Noita FROM the Entangled Worlds app (not from Steam), and keep the app open while you
   play: that is how the two of them talk to each other.
3. Start a NEW GAME - never "Continue": an older save is a different world, and the mod then shows a big
   red notice in the middle of the screen instead of letting you play.
4. You arrive in a Holy Mountain room: that's the waiting room. I start the match from there and the game
   brings you along (into the arenas and back). If I tell you my screen says "Can't start yet", it lists
   exactly what is wrong.
5. When the game starts, check the message in the bottom left corner. It must say:

      Noita Kilpakentta {{VERSION}} build {{BUILD}} active ...

   If yours and mine differ, one of us has an old zip.

How it plays
- Each fight is in a small arena; the last one standing wins it.
- A few fight wins complete an orb (a round) - the host sets how many (4 by default: each win fills
  a quarter of it). Then everyone goes back to the waiting room and picks spells, a perk and an
  upgrade. First to 5 orbs wins the match (3 orbs with 3-4 players).
- The orbs show at the start of each fight; press Tab during a fight to see them again.
- You start with three wands: Caster, Digger and the Reservoir - empty, lots of slots and a huge
  mana pool for big combos, but its mana refills very slowly. Every fight starts with full mana.
- You can edit your wands at any time, also during a fight: open the inventory (Tab).
- Every fight you start with two full flasks: water, and a random one. The spell draft also has an
  Items column (stones, flasks): an item counts as one of your picks and comes back, full, at the
  start of every fight (two at most).
- The draft runs straight through on your own: spells, then a perk, then an upgrade. Then you can
  edit and test your wands until everyone is Ready - a chime and a 5-second countdown warn you
  before the next fight starts (finish dragging spells around before it).
- Q: a shield for 0.5 s (then 3 s until the next one). Shots that hit it fly back at whoever fired
  them. Shield upgrades make it last longer or come back sooner. Another key: Mod Settings >
  Shield (block) > Shield key. Right click throws flasks and wands as usual.
- For 3 s after FIGHT! you are in a bubble and take no damage - your first shot ends it.
- Six perks are the mod's own: Monstrous Return (die once per fight and come back as a strong
  creature, with 30 s to take a life; each kill adds 30 s), Child of the Deep (fast in water, tentacles), Mending Sigil (stand still to heal),
  Divine Intervention (a holy bomb goes off where you fall - if it kills someone, you come back),
  Duck you! (when an enemy hurts you, homing ducks fly at the nearest enemy), Acid Reflux (every
  10 s you throw up acid where you aim; acid can't hurt you).
- "Draft pools" in the waiting room shows what the picks can offer - the host decides it.
- Glass orbs of acid or lava in some arenas break when you shoot them.
- {{MUSIC}}


==================================================================================================
AFTER THE SESSION: PLEASE SEND ME THESE
==================================================================================================
From Noita's folder (the same folder as noita.exe):
   logger.txt    - errors from the game and the mods
   ew_log.txt    - Entangled Worlds' log
Plus a screenshot of anything that looked wrong (Windows: Win + Shift + S) and a line about what
you were doing when it happened.


==================================================================================================
TROUBLE?
==================================================================================================
- "Entangled Worlds mod is enabled, but it couldn't connect to proxy!"
     Start Noita from the Entangled Worlds app, and keep the app open while you play.
- The mod is not in the Mods list
     The folder is one level too deep, or not inside "mods" - see INSTALL above.
- "Kilpakentta version mismatch: ..."
     We have different builds. Get the newest zip from me (this one is {{ZIP}}).
- "This game is not the Kilpakentta arena world (an older save?)"
     You continued an old save. Quit to the main menu and start a NEW GAME.
- You join while we're in the middle of a match
     You watch the current fights from above the arena, then join at the next round with the starting wands.
- Back to normal Noita
     Disable "Noita Kilpakenttä (dev)" in the Mods menu (and Entangled Worlds too, for
     singleplayer), then start a new game.
