#!/usr/bin/env python3
"""Checks that the system icons in the app exist on the oldest iOS it runs on.

An icon the system does not know leaves an empty place, and neither the build nor
a test says so: "hand.pinch" came with iOS 18, so on iOS 17 the card about
pinching had none. macOS lists every icon with the release it came with. Anywhere
else there is nothing to check against, and the script says so.

Usage: python3 scripts/check-symbols.py
"""
from __future__ import annotations

import plistlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
AVAILABILITY = Path("/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist")
#: Any literal that could be an icon's name. Names in conditions and tables count
#: too, and everything else that looks like one is not in Apple's list.
LITERAL = re.compile(r'"([a-z0-9]+(?:\.[a-z0-9]+)*)"')
#: Literals that can be nothing but an icon's name.
ICON = re.compile(r'\b(?:systemName|systemImage|symbol): *"([^"]+)"')


def release(text: str) -> tuple[int, ...]:
    return tuple(int(part) for part in text.split("."))


def main() -> int:
    if not AVAILABILITY.exists():
        print(f"Not checked: there is no {AVAILABILITY} here.")
        return 0
    known = plistlib.loads(AVAILABILITY.read_bytes())
    first_release = {year: systems["iOS"] for year, systems in known["year_to_release"].items() if "iOS" in systems}
    project = (ROOT / "Prism.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    oldest = min(re.findall(r'IPHONEOS_DEPLOYMENT_TARGET = "?([0-9.]+)', project), key=release)

    problems, icons = [], set()
    for path in sorted((ROOT / "Playit").rglob("*.swift")):
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            where = f"{path.relative_to(ROOT)}:{number}"
            for name in sorted(set(LITERAL.findall(line))):
                if name not in known["symbols"]:
                    continue
                icons.add(name)
                since = first_release.get(known["symbols"][name], "a later release")
                if not since[0].isdigit() or release(since) > release(oldest):
                    problems.append(f"{where}: {name} came with iOS {since}, and the app runs on iOS {oldest}")
            problems += [f"{where}: there is no icon named {name}"
                         for name in ICON.findall(line) if name not in known["symbols"]]
    for problem in problems:
        print(f"error: {problem}")
    print(f"{len(icons)} system icons checked against iOS {oldest}, {len(problems)} problems.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
