# Noita Kilpakenttä

A round-based PvP arena mode for Noita, built as an add-on to **Noita Entangled Worlds**. You draft spells, perks
and wand-stat cards between best-of-3 rounds. The structure is inspired by ROUNDS.

**Status:** research, design and project skeleton are done; gameplay is not implemented yet.

- **Start here:** [PROJECT_OVERVIEW.md](PROJECT_OVERVIEW.md)
- Rules: [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md)
- Build plan: [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md)
- Arenas: [docs/ARENA_TOOLING.md](docs/ARENA_TOOLING.md)

Quick check of your environment:

```powershell
powershell -ExecutionPolicy Bypass -File tools\setup\check_env.ps1
```

Requires the Steam version of Noita. Multiplayer needs Entangled Worlds ≥ 1.6.8 with unsafe mods allowed. The
project tools need Python 3.12 with the venv in `.venv`.
