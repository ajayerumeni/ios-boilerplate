#!/usr/bin/env python3
"""Fail when a string catalog would ship a gap.

Translation is cheap now (Xcode generates it, and agents edit catalogs directly), so the
failure that remains is a key nobody finished: a language added to the project but missing
from a key, a translation still marked `new` or `needs_review`, or a key the code no longer
uses. Each of those ships silently: iOS falls back to the source language, or keeps dead
copy in the bundle.

Languages are read from the project's `knownRegions` as well as from the catalogs, so adding
a language in Xcode makes every untranslated key fail here at once rather than surfacing in
App Review screenshots.

Usage: scripts/check-strings.py [catalog.xcstrings ...]   (defaults to every catalog git tracks)
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DONE = "translated"


def project_regions() -> set[str]:
    regions: set[str] = set()
    for pbxproj in ROOT.glob("*.xcodeproj/project.pbxproj"):
        match = re.search(r"knownRegions = \((.*?)\);", pbxproj.read_text(), re.S)
        if match:
            regions |= {r.strip().strip('"') for r in match.group(1).split(",") if r.strip()}
    regions.discard("Base")
    return regions


def string_units(node: dict) -> list[dict]:
    """Every leaf `stringUnit` under a localization, including plural and device variations."""
    units = []
    if "stringUnit" in node:
        units.append(node["stringUnit"])
    for variants in node.get("variations", {}).values():
        for variant in variants.values():
            units.extend(string_units(variant))
    for substitution in node.get("substitutions", {}).values():
        units.extend(string_units(substitution))
    return units


def display(path: Path) -> str:
    return str(path.relative_to(ROOT)) if path.is_relative_to(ROOT) else str(path)


def check(catalog: Path, regions: set[str]) -> list[str]:
    data = json.loads(catalog.read_text())
    source = data["sourceLanguage"]
    strings: dict = data.get("strings", {})
    languages = set(regions)
    for entry in strings.values():
        languages |= set(entry.get("localizations", {}))
    targets = sorted(languages - {source})

    problems = []
    for key, entry in sorted(strings.items()):
        label = f"{display(catalog)}: {key!r}"
        state = entry.get("extractionState")
        if state == "stale":
            problems.append(f"{label} is no longer used in code; delete it")
            continue
        if entry.get("shouldTranslate") is False:
            continue
        localizations = entry.get("localizations", {})
        for language in targets:
            if language not in localizations:
                problems.append(f"{label} has no {language} translation")
                continue
            for unit in string_units(localizations[language]):
                if unit.get("state") != DONE:
                    problems.append(f"{label} [{language}] is {unit.get('state', 'unset')!r}, not {DONE!r}")
        for unit in string_units(localizations.get(source, {})):
            if unit.get("state") not in (None, DONE):
                problems.append(f"{label} [{source}] is {unit.get('state')!r}, not {DONE!r}")
    return problems


SKIPPED_DIRS = {".git", ".claude", "node_modules", "ref", ".build", "DerivedData"}


def tracked_catalogs() -> list[Path]:
    """The catalogs git knows or would add, so worktrees, build output and vendored checkouts
    stay out. Untracked files count: right after a rename the catalog is not yet added."""
    try:
        listed = subprocess.run(
            ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "*.xcstrings"],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=True,
        ).stdout
        return sorted(ROOT / name for name in listed.split("\0") if name and (ROOT / name).is_file())
    except (OSError, subprocess.CalledProcessError):
        found = []
        for folder, dirs, files in os.walk(ROOT):
            dirs[:] = [d for d in dirs if d not in SKIPPED_DIRS]
            found += [Path(folder) / f for f in files if f.endswith(".xcstrings")]
        return sorted(found)


def main() -> int:
    catalogs = [Path(arg).resolve() for arg in sys.argv[1:]] or tracked_catalogs()
    if not catalogs:
        print("error: no string catalog found; nothing was checked.", file=sys.stderr)
        return 1
    regions = project_regions()
    problems = [problem for catalog in catalogs for problem in check(catalog, regions)]
    for problem in problems:
        print(f"error: {problem}", file=sys.stderr)
    if problems:
        print(f"{len(problems)} string catalog problem(s).", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
