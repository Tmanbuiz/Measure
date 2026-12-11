#!/usr/bin/env python3
"""List app text that has no French translation yet.

`xcodebuild -exportLocalizations` finds every string in the Swift code. This compares those strings with the
French files in Sources/App/Localization/fr.lproj and prints a warning for each one that is missing.
Usage: python3 Scripts/check_translations.py build/loc
"""
import pathlib
import plistlib
import re
import sys
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parents[1]
FRENCH = ROOT / "Sources/App/Localization/fr.lproj"
NS = {"x": "urn:oasis:names:tc:xliff:document:1.2"}


def strings_keys(path):
    """Keys of a .strings file, with escapes such as \\" turned back into the real characters."""
    if not path.exists():
        return set()
    text = path.read_text(encoding="utf-8")
    keys = re.findall(r'^"((?:[^"\\]|\\.)*)"\s*=', text, re.M)
    return {re.sub(r"\\(.)", lambda m: {"n": "\n", "t": "\t"}.get(m.group(1), m.group(1)), key) for key in keys}


translated = strings_keys(FRENCH / "Localizable.strings")
plurals = FRENCH / "Localizable.stringsdict"
if plurals.exists():
    translated |= set(plistlib.loads(plurals.read_bytes()))
info = strings_keys(FRENCH / "InfoPlist.strings")

folder = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "build/loc")
xliffs = list(folder.glob("*.xcloc/Localized Contents/*.xliff"))
if not xliffs:
    print("::warning title=Translations not checked::No export found in", folder)
    raise SystemExit(0)
seen = set()
missing = []
for xliff in xliffs:
    for file in ET.parse(xliff).getroot().findall("x:file", NS):
        original = file.get("original", "")
        for unit in file.iter(f"{{{NS['x']}}}trans-unit"):
            key = unit.get("id") or ""
            if key.startswith("/") or key in seen:
                continue  # "/…" ids are the parts of a plural rule
            seen.add(key)
            if "InfoPlist" in original:
                if key.startswith("CFBundle") and key != "CFBundleDisplayName":
                    continue
                if key not in info:
                    missing.append(key)
            elif key not in translated:
                missing.append(key)
print(f"{len(seen)} strings in the app, {len(missing)} without French")
for key in missing:
    print(f"::warning title=No French::{key}")
