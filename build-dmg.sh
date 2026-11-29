#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] || { echo 'Требуется macOS ARM64' >&2; exit 1; }
bash build-app.sh
APP="$PWD/dist/VK Patch Studio.app"
[[ "$(lipo -archs "$APP/Contents/MacOS/VKPatchStudio")" == arm64 ]]
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
ditto "$APP" "$STAGING/VK Patch Studio.app"
ln -s /Applications "$STAGING/Applications"
DMG="$PWD/dist/VK-Patch-dev-arm64.dmg"
rm -f "$DMG"
hdiutil create -volname "VK Patch Studio" -srcfolder "$STAGING" -format UDZO -ov "$DMG"
hdiutil verify "$DMG"
test -s "$DMG"
echo "Собрано: $DMG"
