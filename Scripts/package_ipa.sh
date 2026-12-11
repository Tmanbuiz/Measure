#!/bin/bash
# Wrap an unsigned .app into an .ipa that AltStore, SideStore or Sideloadly can sign and install.
# Usage: Scripts/package_ipa.sh path/to/WianTribeMeasure.app build/WianTribeMeasure.ipa
set -euo pipefail
app="$1"
ipa="$2"
work="$(mktemp -d)"
mkdir -p "$work/Payload"
cp -R "$app" "$work/Payload/"
mkdir -p "$(dirname "$ipa")"
ipa="$(cd "$(dirname "$ipa")" && pwd)/$(basename "$ipa")"
rm -f "$ipa"
(cd "$work" && zip -qry "$ipa" Payload)
rm -rf "$work"
ls -l "$ipa"
shasum -a 256 "$ipa"
