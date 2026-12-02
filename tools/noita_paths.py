"""Shared path helpers for the Noita Kilpakentta project tools.

Every tool imports this module to find the project folders and the Noita install.
Override the Noita location with the NOITA_DIR environment variable if auto-detection fails.
"""
from __future__ import annotations

import os
import re
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent
MOD_ID = "noita_kilpakentta"
MOD_DIR = PROJECT_ROOT / "mods" / MOD_ID
MOD_FILES = MOD_DIR / "files"
ARENAS_DIR = MOD_FILES / "arenas"
ARENAS_SRC = PROJECT_ROOT / "arenas_src"
VENDOR = PROJECT_ROOT / "vendor"
NOITA_DATA = VENDOR / "noita-data"          # extracted data.wak lives here (gitignored)
PALETTE_DIR = VENDOR / "palette"            # generated palettes (gitignored)
LUALS_DIR = VENDOR / "luals"                # generated LuaLS annotations (gitignored)
DOCS_GENERATED = PROJECT_ROOT / "docs" / "generated"

_DEFAULT_STEAM_DIRS = [
    Path(r"C:\Program Files (x86)\Steam"),
    Path(r"C:\Program Files\Steam"),
]


def _steam_library_dirs() -> list[Path]:
    """Return Steam library roots listed in libraryfolders.vdf (best effort)."""
    libs: list[Path] = []
    for steam in _DEFAULT_STEAM_DIRS:
        vdf = steam / "steamapps" / "libraryfolders.vdf"
        if vdf.is_file():
            for m in re.finditer(r'"path"\s+"([^"]+)"', vdf.read_text(encoding="utf-8", errors="replace")):
                libs.append(Path(m.group(1).replace("\\\\", "\\")))
        if steam.is_dir():
            libs.append(steam)
    # de-duplicate, keep order
    seen, out = set(), []
    for p in libs:
        key = str(p).lower()
        if key not in seen:
            seen.add(key)
            out.append(p)
    return out


def find_noita_dir() -> Path:
    """Locate the Noita install folder (the one containing noita.exe)."""
    env = os.environ.get("NOITA_DIR")
    if env:
        p = Path(env)
        if (p / "noita.exe").is_file():
            return p
        raise FileNotFoundError(f"NOITA_DIR={env!r} does not contain noita.exe")
    for lib in _steam_library_dirs():
        p = lib / "steamapps" / "common" / "Noita"
        if (p / "noita.exe").is_file():
            return p
    raise FileNotFoundError("Could not find the Noita install. Set the NOITA_DIR environment variable.")


def noita_data_root() -> Path:
    """Folder that contains the extracted 'data/' tree (vendor/noita-data)."""
    return NOITA_DATA


def require_extracted_data() -> Path:
    data = NOITA_DATA / "data"
    if not (data / "materials.xml").is_file():
        raise SystemExit(
            "Extracted game data not found. Run first:\n"
            "  .venv\\Scripts\\python tools\\wak\\wak_extract.py"
        )
    return data


def translations_csv() -> Path | None:
    """common.csv ships loose in the install (not inside data.wak)."""
    try:
        p = find_noita_dir() / "data" / "translations" / "common.csv"
        return p if p.is_file() else None
    except FileNotFoundError:
        return None


def load_english_strings() -> dict[str, str]:
    """Map translation keys (without '$') to English text, from common.csv."""
    import csv

    path = translations_csv()
    if path is None:
        return {}
    out: dict[str, str] = {}
    with path.open(encoding="utf-8", errors="replace", newline="") as f:
        reader = csv.reader(f)
        header = next(reader, [])
        try:
            en = header.index("en")
        except ValueError:
            en = 1
        for row in reader:
            if len(row) > en and row[0]:
                out[row[0]] = row[en]
    return out
