#!/usr/bin/env python3
"""Checks Prism's string catalogs against the code.

* Every entry in Playit/Resources/Localizable.xcstrings and InfoPlist.xcstrings
  is translated into every language listed in Info.plist (CFBundleLocalizations),
  with the same format arguments as its key; plural forms and texts that differ
  by device include "other", and only the text for other devices says iPhone.
* Every Simplified Chinese string literal in the app's Swift code, the keys of
  Text("…"), Button("…"), tr("…") and the like, has an entry in
  Localizable.xcstrings. An interpolation in a literal matches any format
  specifier.
* With --stringsdata DIR (a DerivedData folder after an Xcode build), every key
  Xcode extracted from the code that contains Chinese text is in the catalog,
  with its exact format specifiers.
* With --app PATH (a built Prism.app), every language has its .lproj folder with
  the compiled tables, holding every key with the catalog's text.

Keys are the Simplified Chinese source text (the catalogs' source language).
Usage: python3 scripts/check-localizations.py [--stringsdata DERIVED_DATA] [--app PRISM_APP]
"""
from __future__ import annotations

import argparse
import json
import plistlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RESOURCES = ROOT / "Playit/Resources"
SOURCE_LANGUAGE = "zh-Hans"
CJK = re.compile(r"[㐀-鿿＀-￯　-〿]")
SPECIFIER = re.compile(r"%(?:(\d+)\$)?([+]?(?:lld|ld|d|@|lf|f))")
ANY_SPECIFIER = r"%(?:\d+\$)?[+]?(?:lld|ld|d|@|lf|f)"
PLURAL_CATEGORIES = {"zero", "one", "two", "few", "many", "other"}
DEVICES = {"ipad", "iphone", "other"}

problems: list[str] = []


def specifier_types(text: str) -> list[str] | None:
    """Argument types in order of argument number; None when positions are mixed or have gaps."""
    text = text.replace("%%", "")
    found = [(m.group(1), m.group(2)) for m in SPECIFIER.finditer(text)]
    if text.count("%") != len(found):
        return None
    if all(position is None for position, _ in found):
        return [kind for _, kind in found]
    if any(position is None for position, _ in found):
        return None
    ordered = sorted((int(position), kind) for position, kind in found)
    if [position for position, _ in ordered] != list(range(1, len(ordered) + 1)):
        return None
    return [kind for _, kind in ordered]


def check_unit(where: str, key: str, unit: dict, substituted: bool = False) -> None:
    string_unit = unit.get("stringUnit")
    variations = unit.get("variations")
    if variations:
        for kind, cases in variations.items():
            if "other" not in cases:
                problems.append(f"{where}: {kind} variation lacks “other”")
            for case, case_unit in cases.items():
                if kind == "plural" and case not in PLURAL_CATEGORIES:
                    problems.append(f"{where}: unknown plural category {case}")
                if kind == "device" and case not in DEVICES:
                    problems.append(f"{where}: unexpected device {case}")
                if case == "ipad" and "iPhone" in json.dumps(case_unit, ensure_ascii=False):
                    problems.append(f"{where}: the text for iPad says iPhone")
                check_unit(f"{where}[{case}]", key, case_unit, substituted)
        return
    if not string_unit:
        problems.append(f"{where}: no text")
        return
    if string_unit.get("state") != "translated":
        problems.append(f"{where}: state is {string_unit.get('state')!r}")
    value = string_unit.get("value", "")
    if substituted:
        return
    for name, substitution in unit.get("substitutions", {}).items():
        if f"%#@{name}@" not in value:
            problems.append(f"{where}: substitution {name} is not used")
        for kind, cases in substitution.get("variations", {}).items():
            if "other" not in cases:
                problems.append(f"{where}:{name}: {kind} variation lacks “other”")
            for case, case_unit in cases.items():
                text = case_unit.get("stringUnit", {}).get("value", "")
                if "%arg" not in text:
                    problems.append(f"{where}:{name}[{case}]: no %arg")
    if unit.get("substitutions"):
        wanted = len(specifier_types(key) or [])
        numbers = sorted(s.get("argNum", 0) for s in unit["substitutions"].values())
        if numbers != list(range(1, wanted + 1)):
            problems.append(f"{where}: substitutions cover arguments {numbers}, the key has {wanted}")
        return
    wanted, got = specifier_types(key), specifier_types(value)
    if got is None:
        problems.append(f"{where}: malformed format specifiers in {value!r}")
    elif got != wanted:
        problems.append(f"{where}: arguments {got} differ from the key's {wanted} in {value!r}")


def check_catalog(name: str, languages: list[str]) -> dict:
    catalog = json.loads((RESOURCES / name).read_text(encoding="utf-8"))
    if catalog.get("sourceLanguage") != SOURCE_LANGUAGE:
        problems.append(f"{name}: source language is {catalog.get('sourceLanguage')!r}, not {SOURCE_LANGUAGE}")
    for key, entry in catalog["strings"].items():
        if entry.get("shouldTranslate") is False:
            continue
        localizations = entry.get("localizations", {})
        for language in languages:
            if language == SOURCE_LANGUAGE and language not in localizations:
                continue  # the key itself is the source text
            if language not in localizations:
                problems.append(f"{name}: {key[:30]!r} has no {language} text")
                continue
            check_unit(f"{name}:{language}:{key[:30]!r}", key, localizations[language])
        extra = set(localizations) - set(languages)
        if extra:
            problems.append(f"{name}: {key[:30]!r} has languages Info.plist does not list: {sorted(extra)}")
    return catalog["strings"]


def swift_literals(text: str):
    """(offset, body) of each single-line string literal outside comments and
    multi-line strings, with nested interpolations kept in the body."""
    i, n = 0, len(text)
    while i < n:
        if text.startswith("//", i):
            end = text.find("\n", i)
            i = n if end < 0 else end
        elif text.startswith("/*", i):
            i = text.find("*/", i) + 2
        elif text.startswith('#"""', i):
            i = text.find('"""#', i + 4) + 4
        elif text.startswith('"""', i):
            i = text.find('"""', i + 3) + 3
        elif text[i] == '"':
            end = literal_end(text, i)
            yield i, text[i + 1:end]
            i = end + 1
        else:
            i += 1


def literal_end(text: str, start: int) -> int:
    i = start + 1
    while True:
        c = text[i]
        if c == "\\":
            if text[i + 1] == "(":
                i = interpolation_end(text, i + 2)
                continue
            i += 2
        elif c == '"':
            return i
        elif c == "\n":
            raise SystemExit(f"Unterminated string literal at offset {start}")
        else:
            i += 1


def interpolation_end(text: str, i: int) -> int:
    depth = 1
    while depth:
        c = text[i]
        if c == '"':
            i = literal_end(text, i) + 1
            continue
        depth += {"(": 1, ")": -1}.get(c, 0)
        i += 1
    return i


ESCAPES = {"n": "\n", "t": "\t", '"': '"', "\\": "\\", "'": "'", "0": "\0"}


def literal_pattern(body: str) -> tuple[str, bool]:
    """A regular expression for the catalog key a literal stands for, and
    whether the literal has interpolations."""
    parts, i, interpolated = [], 0, False
    while i < len(body):
        c = body[i]
        if c == "\\":
            following = body[i + 1]
            if following == "(":
                i = interpolation_end(body, i + 2)
                parts.append(ANY_SPECIFIER)
                interpolated = True
                continue
            if following == "u":
                end = body.index("}", i)
                parts.append(re.escape(chr(int(body[i + 3:end], 16))))
                i = end + 1
                continue
            parts.append(re.escape(ESCAPES.get(following, following)))
            i += 2
            continue
        parts.append(re.escape(c))
        i += 1
    return "".join(parts), interpolated


def is_excluded(relative: str, line: str) -> bool:
    if "MediaItem(relativePath:" in line or line.lstrip().startswith("#Preview("):
        return True  # preview-only sample data
    # The languages' own names, shown untranslated in the picker.
    return relative.endswith("App/AppLanguage.swift") and re.search(r'case \.\w+: return "', line) is not None


def check_code(keys: set[str]) -> set[str]:
    used: set[str] = set()
    for path in sorted((ROOT / "Playit").rglob("*.swift")):
        relative = path.relative_to(ROOT).as_posix()
        text = path.read_text(encoding="utf-8")
        lines = text.split("\n")
        for offset, body in swift_literals(text):
            if not CJK.search(body):
                continue
            number = text.count("\n", 0, offset) + 1
            if is_excluded(relative, lines[number - 1]):
                continue
            pattern, interpolated = literal_pattern(body)
            if interpolated:
                matches = {key for key in keys if re.fullmatch(pattern, key, re.S)}
            else:
                plain = decode_plain(body)
                matches = {plain} if plain in keys else set()
            if not matches:
                problems.append(f"{relative}:{number}: no catalog entry for “{body}”")
            used |= matches
    return used


def decode_plain(body: str) -> str:
    out, i = [], 0
    while i < len(body):
        c = body[i]
        if c == "\\":
            following = body[i + 1]
            if following == "u":
                end = body.index("}", i)
                out.append(chr(int(body[i + 3:end], 16)))
                i = end + 1
                continue
            out.append(ESCAPES.get(following, following))
            i += 2
            continue
        out.append(c)
        i += 1
    return "".join(out)


untranslated_extracted: set[str] = set()


def check_stringsdata(directory: Path, keys: set[str]) -> int:
    files = sorted(directory.rglob("*.stringsdata"))
    if not files:
        problems.append(f"No .stringsdata files under {directory}; is SWIFT_EMIT_LOC_STRINGS on?")
    extracted = 0
    for path in files:
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError) as error:
            problems.append(f"{path.name}: unreadable ({error})")
            continue
        source = data.get("source", path.name)
        for table, entries in data.get("tables", {}).items():
            for entry in entries:
                key = entry.get("key", "")
                if not CJK.search(key):
                    if table == "Localizable" and key not in keys:
                        untranslated_extracted.add(key)
                    continue
                extracted += 1
                if table != "Localizable":
                    problems.append(f"{source}: “{key}” is looked up in table {table}")
                elif key not in keys:
                    line = entry.get("location", {}).get("startingLine", "?")
                    problems.append(f"{source}:{line}: Xcode extracted “{key}”, which the catalog lacks")
    return extracted


def load_table(path: Path) -> dict | None:
    """A compiled .strings or .stringsdict file (binary or XML property list)."""
    try:
        with open(path, "rb") as file:
            return plistlib.load(file)
    except (OSError, ValueError, plistlib.InvalidFileException):
        return None


def check_app(app: Path, languages: list[str], strings: dict, info_strings: dict) -> int:
    checked = 0
    for language in languages:
        folder = app / f"{language}.lproj"
        if not folder.is_dir():
            problems.append(f"{app.name}: no {language}.lproj")
            continue
        table = load_table(folder / "Localizable.strings") or {}
        plurals = load_table(folder / "Localizable.stringsdict") or {}
        if not table:
            problems.append(f"{language}.lproj: Localizable.strings is missing or unreadable")
            continue
        for key, entry in strings.items():
            if entry.get("shouldTranslate") is False:
                continue
            unit = entry.get("localizations", {}).get(language)
            simple = unit is not None and "stringUnit" in unit and "substitutions" not in unit
            devices = (unit or {}).get("variations", {}).get("device")
            if devices:
                expected = {device: case["stringUnit"]["value"] for device, case in devices.items()}
                # Xcode 26.6 keeps the text for all other devices in the plain table.
                compiled = {"other": table.get(key), **plurals.get(key, {}).get("NSStringDeviceSpecificRuleType", {})}
                if compiled != expected:
                    problems.append(f"{language}.lproj: “{key[:30]}” by device is {compiled!r}, expected {expected!r}")
            elif simple:
                expected = unit["stringUnit"]["value"]
                if table.get(key) != expected:
                    problems.append(f"{language}.lproj: “{key[:30]}” is {table.get(key)!r}, expected {expected!r}")
            elif key not in plurals and key not in table:
                problems.append(f"{language}.lproj: “{key[:30]}” is in neither Localizable table")
            checked += 1
        info_table = load_table(folder / "InfoPlist.strings") or {}
        for key in info_strings:
            if key not in info_table:
                problems.append(f"{language}.lproj: InfoPlist.strings lacks “{key}”")
    return checked


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--stringsdata", type=Path, help="DerivedData folder of a finished Xcode build")
    parser.add_argument("--app", type=Path, help="a built Prism.app")
    arguments = parser.parse_args()

    with open(RESOURCES / "Info.plist", "rb") as file:
        info = plistlib.load(file)
    languages = info.get("CFBundleLocalizations", [])
    if SOURCE_LANGUAGE not in languages:
        problems.append(f"Info.plist CFBundleLocalizations lacks {SOURCE_LANGUAGE}")
    strings = check_catalog("Localizable.xcstrings", languages)
    info_strings = check_catalog("InfoPlist.xcstrings", languages)
    for key in ("NSLocalNetworkUsageDescription", "NSPhotoLibraryAddUsageDescription"):
        if key in info and key not in info_strings:
            problems.append(f"InfoPlist.xcstrings lacks {key}")

    keys = set(strings)
    used = check_code(keys)
    extracted = check_stringsdata(arguments.stringsdata, keys) if arguments.stringsdata else None
    bundled = check_app(arguments.app, languages, strings, info_strings) if arguments.app else None

    if problems:
        print("\n".join(problems))
        print(f"{len(problems)} localization problem(s).")
        return 1
    fixed = {key for key, entry in strings.items() if entry.get("shouldTranslate") is False}
    unused = sorted(keys - used - fixed)
    print(f"{len(strings) - len(fixed)} strings (and {len(fixed)} that stay as written) and "
          f"{len(info_strings)} Info.plist strings in {len(languages)} languages; "
          f"{len(used)} keys found in the code.")
    if extracted is not None:
        print(f"{extracted} Chinese keys extracted by Xcode are all in the catalog.")
        if untranslated_extracted:
            print("Other keys Xcode extracted, which it adds to the catalog when building in Xcode:",
                  json.dumps(sorted(untranslated_extracted), ensure_ascii=False))
    if bundled is not None:
        print(f"{bundled} compiled strings match the catalog in {arguments.app.name}.")
    if unused:
        print(f"Not found in the code (check before removing): {unused[:10]}{' …' if len(unused) > 10 else ''}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
