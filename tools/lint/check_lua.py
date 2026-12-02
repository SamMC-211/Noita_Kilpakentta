"""Static checks for the mod's Lua files (no Lua runtime needed).

  1. Syntax: every .lua file under mods/noita_kilpakentta must parse (luaparser).
  2. Sandbox: the mod is a *safe* mod (request_no_api_restrictions="0") so `require`, `io.`, `os.`, `ffi`,
     `loadfile`, `package.` are not available - flag any use.
  3. Prefix hygiene (warnings): run flags / globals / tags written by the mod should start with "nk_".

Usage: .venv\\Scripts\\python tools\\lint\\check_lua.py [paths...]
Exit code 1 on syntax/sandbox errors. For full type checking open the project in VS Code with the Lua extension.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from noita_paths import MOD_DIR  # noqa: E402

try:
    from luaparser import ast  # type: ignore
except ImportError:  # pragma: no cover
    raise SystemExit("luaparser missing: .venv\\Scripts\\python -m pip install -r tools\\requirements.txt")

FORBIDDEN = [
    (re.compile(r"(?<![\w.])require\s*\("), "require() is unavailable in safe mods (use dofile_once)"),
    (re.compile(r"(?<![\w.])io\."), "io.* is unavailable in safe mods"),
    (re.compile(r"(?<![\w.])os\."), "os.* is unavailable in safe mods"),
    (re.compile(r"(?<![\w.])package\."), "package.* is unavailable in safe mods"),
    (re.compile(r"(?<![\w.])loadfile\s*\("), "loadfile is unavailable in safe mods"),
    (re.compile(r"\bffi\b"), "LuaJIT ffi is unavailable in safe mods"),
]
PREFIX_CALLS = re.compile(r"\b(GameAddFlagRun|GameRemoveFlagRun|GlobalsSetValue|AddFlagPersistent)\s*\(\s*\"([^\"]+)\"")
COMMENT = re.compile(r"--\[(=*)\[.*?\]\1\]|--[^\n]*", re.S)


def check(path: Path) -> tuple[list[str], list[str]]:
    errors, warnings = [], []
    src = path.read_text(encoding="utf-8")
    try:
        ast.parse(src)
    except Exception as e:  # luaparser raises various exception types
        errors.append(f"syntax: {str(e).splitlines()[0][:200]}")
    code = COMMENT.sub("", src)
    for rx, msg in FORBIDDEN:
        for m in rx.finditer(code):
            line = code.count("\n", 0, m.start()) + 1
            errors.append(f"line {line}: {msg}")
    for m in PREFIX_CALLS.finditer(code):
        if not m.group(2).startswith("nk_"):
            line = code.count("\n", 0, m.start()) + 1
            warnings.append(f"line {line}: {m.group(1)}(\"{m.group(2)}\") - prefix mod-owned keys with 'nk_'")
    return errors, warnings


def main() -> int:
    targets = [Path(p) for p in sys.argv[1:]] or [MOD_DIR]
    files = []
    for t in targets:
        files += sorted(t.rglob("*.lua")) if t.is_dir() else [t]
    bad = 0
    for f in files:
        errors, warnings = check(f)
        rel = f.relative_to(MOD_DIR.parent.parent) if f.is_relative_to(MOD_DIR.parent.parent) else f
        for e in errors:
            print(f"ERROR {rel}: {e}")
        for w in warnings:
            print(f"warn  {rel}: {w}")
        bad += bool(errors)
    print(f"{len(files)} Lua files checked, {bad} with errors")
    return 1 if bad else 0


if __name__ == "__main__":
    raise SystemExit(main())
