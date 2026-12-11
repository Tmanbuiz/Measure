#!/bin/bash
# Put the .ipa on the "Sideload build" release, replacing the previous build so the link stays the same.
# Usage: Scripts/publish_sideload.sh build/WianTribeMeasure.ipa path/to/WianTribeMeasure.app
# Needs GH_TOKEN with contents: write, and GITHUB_SHA / GITHUB_REPOSITORY from GitHub Actions.
set -euo pipefail
ipa="$1"
app="$2"
version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$app/Info.plist")
build=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$app/Info.plist")
gh release delete sideload --cleanup-tag --yes 2>/dev/null || true
gh release create sideload "$ipa" --target "$GITHUB_SHA" --prerelease \
  --title "Sideload build $version ($build)" \
  --notes "Unsigned build of commit ${GITHUB_SHA:0:7}. Install it with AltStore, SideStore or Sideloadly, which sign it with your Apple ID. See docs/SIDELOAD.md."
echo "::notice title=IPA ready::https://github.com/${GITHUB_REPOSITORY}/releases/download/sideload/WianTribeMeasure.ipa"
