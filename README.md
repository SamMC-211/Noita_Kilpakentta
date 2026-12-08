# Noita Kilpakenttä

## A Prenote
Admittedly this entire project is clankered slop but it is my clankered slop and I like it.

## Description
A round-based PvP arena mode for Noita, built as an add-on to **Noita Entangled Worlds**. You draft spells, perks
and upgrades between rounds (an orb of a few fight wins, 4 by default). The structure is inspired by ROUNDS.

**Status:** Phases 1–2 are implemented and waiting for in-game testing: solo test fights, arenas, sudden death
and the tuning UI. Start with [TESTING.md](TESTING.md) and report in [CHANGE_REQUESTS.md](CHANGE_REQUESTS.md).

- **Start here:** [PROJECT_OVERVIEW.md](PROJECT_OVERVIEW.md)
- Rules: [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md)
- Build plan: [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md)
- Arenas: [docs/ARENA_TOOLING.md](docs/ARENA_TOOLING.md)
- Arena music: put songs in [music/](music/README.txt) and build them into the mod with `tools\audio\build_music.py` (needs FMOD Studio 2.01.05)

Quick check of your environment:

```powershell
powershell -ExecutionPolicy Bypass -File tools\setup\check_env.ps1
```

Requires the Steam version of Noita. Multiplayer needs Entangled Worlds ≥ 1.6.8 with unsafe mods allowed. The
project tools need Python 3.12 with the venv in `.venv`.
