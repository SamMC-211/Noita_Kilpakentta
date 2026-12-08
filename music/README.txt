ARENA MUSIC - put your songs here
=================================

Every song in this folder becomes part of the mod's arena music. Each fight picks one at random (every song
plays once before any repeats), and everyone in the match hears the same song - the host's game picks it.
It starts at FIGHT! and fades out when the fight ends.

Formats: .ogg (Vorbis), .mp3, .wav, .flac, .aif/.aiff. Not .opus or .m4a - convert those first.
Only add music you are allowed to share: the songs go into every zip you hand out.


BUILDING THE MUSIC INTO THE MOD
-------------------------------
Noita plays sounds only from FMOD sound banks, so the songs are converted into one:

1. Once: install FMOD Studio 2.01.05 - exactly this version, it is the one Noita uses.
   fmod.com > Download > FMOD Studio > "Older versions" > 2.01.05 (Windows). Free; the download
   needs a free fmod.com account.
2. After adding, removing or renaming songs, run from the project folder:

      .venv\Scripts\python tools\audio\build_music.py

   It lists the songs it found, builds the bank and puts it into the mod
   (mods\noita_kilpakentta\files\audio\). Restart Noita to hear the new list.
   Just checking what it would build (no FMOD needed):
      .venv\Scripts\python tools\audio\build_music.py --check
3. Package as usual. To make a zip WITHOUT the music (smaller, or for people who shouldn't get the songs):

      powershell -ExecutionPolicy Bypass -File tools\setup\package_mod.ps1 -NoMusic

   A player on a zip without music just hears no music; everything else works the same.

Take the music out of the mod again:  .venv\Scripts\python tools\audio\build_music.py --clean


LOUDNESS
--------
The songs play through the game's own Music volume (Noita's Options), at the same level as the game's own
music events (-10 dB), and every player has their own "Music volume" slider in
Mod Settings > Noita Kilpakentta > Audio (0 = off).
If one song is much louder or quieter than the others, change it in song_settings.txt (next to this file):

      loud_song.mp3 = -4               4 dB quieter
      quiet_song.ogg = 3 | Night Run   3 dB louder, shown in game as "Night Run"
      not_this_one.wav = off           left out without deleting it

The title shown in game comes from the file name ("03 - My_Song.mp3" -> "My Song") unless you give one here.


Songs in this folder are not committed to git (see .gitignore) - keep your own copies.
