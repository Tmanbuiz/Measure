#!/usr/bin/env python3
"""List app text that has no French translation yet.

Reads the French .xcloc made by `xcodebuild -exportLocalizations` (which finds every string in the Swift code)
and prints a warning for each one missing from Sources/App/Localization/fr.lproj.
Usage: python3 Scripts/check_translations.py build/loc
"""
import pathlib
import sys
import xml.etree.ElementTree as ET

NS = {"x": "urn:oasis:names:tc:xliff:document:1.2"}
folder = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "build/loc")
xliffs = list(folder.glob("fr.xcloc/Localized Contents/*.xliff"))
if not xliffs:
    print("::warning title=Translations not checked::No French export found in", folder)
    raise SystemExit(0)
missing = []
total = 0
for xliff in xliffs:
    for file in ET.parse(xliff).getroot().findall("x:file", NS):
        original = file.get("original", "")
        for unit in file.iter(f"{{{NS['x']}}}trans-unit"):
            total += 1
            target = unit.find("x:target", NS)
            if target is None or target.get("state") in ("new", "needs-translation") or not (target.text or "").strip():
                missing.append((original.split("/")[-1], unit.get("id")))
print(f"{total} strings exported, {len(missing)} without French")
for original, key in missing:
    print(f"::warning title=No French ({original})::{key}")
