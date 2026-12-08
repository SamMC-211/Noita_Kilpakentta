"""Parse Noita's data/scripts/gun/gun_actions.lua into plain Python dicts (no Lua runtime needed).

Only the declarative header of each action (everything before `action = function`) is parsed:
id, name, description, sprite, type, spawn_level, spawn_probability, price, mana, max_uses,
never_unlimited, spawn_requires_flag, related_projectiles.
"""
from __future__ import annotations

import re
from pathlib import Path

ACTION_TYPES = {
    "ACTION_TYPE_PROJECTILE": 0,
    "ACTION_TYPE_STATIC_PROJECTILE": 1,
    "ACTION_TYPE_MODIFIER": 2,
    "ACTION_TYPE_DRAW_MANY": 3,
    "ACTION_TYPE_MATERIAL": 4,
    "ACTION_TYPE_OTHER": 5,
    "ACTION_TYPE_UTILITY": 6,
    "ACTION_TYPE_PASSIVE": 7,
}
TYPE_NAMES = {v: k.replace("ACTION_TYPE_", "").lower() for k, v in ACTION_TYPES.items()}

_BLOCK_COMMENT = re.compile(r"--\[(=*)\[.*?\]\1\]", re.S)
_LINE_COMMENT = re.compile(r"--[^\n]*")
_ID = re.compile(r'\bid\s*=\s*"([A-Za-z0-9_]+)"')


def _str_field(block: str, key: str) -> str | None:
    m = re.search(rf"\b{key}\s*=\s*\"([^\"]*)\"", block)
    return m.group(1) if m else None


def _num_field(block: str, key: str) -> float | None:
    m = re.search(rf"\b{key}\s*=\s*(-?[0-9.]+)", block)
    return float(m.group(1)) if m else None


def _floats(csv: str | None) -> list[float]:
    if not csv:
        return []
    out = []
    for part in csv.split(","):
        part = part.strip()
        if part:
            try:
                out.append(float(part))
            except ValueError:
                pass
    return out


def parse_gun_actions(path: Path) -> list[dict]:
    text = path.read_text(encoding="utf-8", errors="replace")
    text = _BLOCK_COMMENT.sub("", text)
    text = _LINE_COMMENT.sub("", text)
    matches = list(_ID.finditer(text))
    actions: list[dict] = []
    for i, m in enumerate(matches):
        end = matches[i + 1].start() if i + 1 < len(matches) else len(text)
        block = text[m.start():end]
        header = re.split(r"\baction\s*=\s*function", block, maxsplit=1)[0]
        type_m = re.search(r"\btype\s*=\s*(ACTION_TYPE_[A-Z_]+)", header)
        levels = [int(x) for x in _floats(_str_field(header, "spawn_level"))]
        probs = _floats(_str_field(header, "spawn_probability"))
        related = re.search(r"related_projectiles\s*=\s*\{([^}]*)\}", header)
        actions.append({
            "id": m.group(1),
            "name_key": (_str_field(header, "name") or "").lstrip("$"),
            "desc_key": (_str_field(header, "description") or "").lstrip("$"),
            "sprite": _str_field(header, "sprite"),
            "type": ACTION_TYPES.get(type_m.group(1), -1) if type_m else -1,
            "spawn_level": levels,
            "spawn_probability": probs,
            "price": _num_field(header, "price"),
            "mana": _num_field(header, "mana"),
            # trigger kinds the action adds to its projectile (hit_world | timer | death): the "Combo" column
            "triggers": sorted(set(re.findall(r"add_projectile_trigger_(\w+)", block))),
            "max_uses": _num_field(header, "max_uses"),
            "never_unlimited": bool(re.search(r"\bnever_unlimited\s*=\s*true", header)),
            "spawn_requires_flag": _str_field(header, "spawn_requires_flag"),
            "related_projectiles": re.findall(r'"([^"]+)"', related.group(1)) if related else [],
        })
    return actions
