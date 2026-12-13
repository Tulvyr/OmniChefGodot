"""Export the RPG data written as Python literals in the OmniChef reference into data/rpg/*.json.

The Python project is only read, never changed. Run it with the reference project's Python:

    <MasterFileOmniChef>\\.venv\\Scripts\\python.exe -I tools\\export_rpg_data.py <MasterFileOmniChef> data\\rpg

For each module listed below it writes one JSON file. Its top-level keys are the module's
UPPER_CASE constants, under their Python names, so each value can be traced back to the source.
Left out:
- constants a module only imports from another module;
- constants built from rpg_tables.json, which is already copied to data/rpg/rpg_tables.json;
- constants that only name Python attributes.

Since step 1 the JSON is edited by hand (Leadership was added), so the files are now the source of
truth. This script won't overwrite an existing file unless you add --force; it stays as a record
of where each value came from.

JSON has no tuples, sets or non-string keys, so:
- tuples and frozensets become lists (sets sorted);
- int keys become strings ("1");
- tuple keys become "a-b", the same format as rpg_tables.json level bands;
- dataclasses become objects.
"""

from __future__ import annotations

import ast
import dataclasses
import importlib
import json
import sys
from enum import Enum
from pathlib import Path
from types import MappingProxyType
from typing import Any

# module -> output file name (without .json)
MODULES: dict[str, str] = {
    "constants": "constants",
    "items": "items",
    "enemies": "enemies",
    "creatures": "creatures",
    "class_passives": "class_passives",
    "gear_perks": "gear_perks",
    "consumables": "consumables",
    "loot": "loot",
    "progression": "progression",
    "character": "character",
    "battle": "battle",
    "battle_ai": "battle_ai",
    "regeneration": "regeneration",
}

# Private constants that are real game data rather than lookups.
PRIVATE_KEEP: set[str] = {"_TITLE_FOR_RANK", "_ENEMY_RANK_QUALITY_CHOICES"}
# Left out on purpose:
# - Python internals: TYPE_CHECKING, _LAST_STAND_ATTR, _REMAINDER_ATTR;
# - GEAR_PERKS: rebuilt from rpg_tables.json "gear_perks";
# - ENEMY_BEHAVIOURS: maps enemy types to AI functions, so it is code, not data.
SKIP: set[str] = {"TYPE_CHECKING", "_LAST_STAND_ATTR", "_REMAINDER_ATTR", "GEAR_PERKS", "ENEMY_BEHAVIOURS"}


def _is_const_name(name: str) -> bool:
    bare = name.lstrip("_")
    return bool(bare) and bare[0].isalpha() and bare.upper() == bare


def _uses_rpg_tables(node: ast.AST) -> bool:
    for sub in ast.walk(node):
        if isinstance(sub, ast.Name) and sub.id in ("rpg_table", "_RULES", "GEAR_PERKS"):
            return True
    return False


def defined_constants(source: Path) -> list[str]:
    """UPPER_CASE names assigned at module level in this file, in source order."""
    tree = ast.parse(source.read_text(encoding="utf-8"))
    names: list[str] = []
    for node in tree.body:
        targets: list[ast.expr] = []
        value: ast.AST | None = None
        if isinstance(node, ast.Assign):
            targets, value = node.targets, node.value
        elif isinstance(node, ast.AnnAssign) and node.value is not None:
            targets, value = [node.target], node.value
        for target in targets:
            if not isinstance(target, ast.Name) or not _is_const_name(target.id):
                continue
            name = target.id
            if name in SKIP or (name.startswith("_") and name not in PRIVATE_KEEP):
                continue
            if value is not None and _uses_rpg_tables(value):
                continue
            if name not in names:
                names.append(name)
    return names


def _key(key: Any) -> str:
    if isinstance(key, str):
        return key
    if isinstance(key, Enum):
        return str(key.value)
    if isinstance(key, tuple):
        return "-".join(_key(part) for part in key)
    if isinstance(key, (bool, int, float)):
        return json.dumps(key)
    raise TypeError(f"unsupported key {key!r}")


def to_json(value: Any) -> Any:
    if dataclasses.is_dataclass(value) and not isinstance(value, type):
        return {f.name: to_json(getattr(value, f.name)) for f in dataclasses.fields(value)}
    if isinstance(value, Enum):
        return to_json(value.value)
    if isinstance(value, (dict, MappingProxyType)) or hasattr(value, "items") and hasattr(value, "keys"):
        return {_key(k): to_json(v) for k, v in value.items()}
    if isinstance(value, (set, frozenset)):
        return sorted((to_json(v) for v in value), key=lambda v: json.dumps(v, sort_keys=True))
    if isinstance(value, (list, tuple)):
        return [to_json(v) for v in value]
    if value is None or isinstance(value, (bool, int, float, str)):
        return value
    raise TypeError(f"unsupported value {type(value).__name__}: {value!r}")


def main() -> int:
    args = [a for a in sys.argv[1:] if a != "--force"]
    force = "--force" in sys.argv[1:]
    if len(args) != 2:
        print(__doc__)
        return 2
    project, out_dir = Path(args[0]).resolve(), Path(args[1]).resolve()
    sys.path.insert(0, str(project))
    out_dir.mkdir(parents=True, exist_ok=True)
    for module_name, file_name in MODULES.items():
        module = importlib.import_module(f"omnichef.{module_name}")
        names = defined_constants(Path(module.__file__))
        data = {name: to_json(getattr(module, name)) for name in names}
        if not data:
            print(f"{module_name}: nothing to export")
            continue
        target = out_dir / f"{file_name}.json"
        if target.exists() and not force:
            print(f"{file_name}.json exists; skipped (use --force to overwrite hand edits)")
            continue
        text = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
        (out_dir / f"{file_name}.json").write_text(text, encoding="utf-8", newline="\n")
        print(f"{file_name}.json: {len(data)} constants")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
