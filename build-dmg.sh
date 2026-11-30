#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] || { echo 'Требуется macOS ARM64' >&2; exit 1; }
FORMAT="${VKPATCH_DMG_FORMAT:-ULFO}"
case "$FORMAT" in ULFO|UDZO) ;; *) echo "Unsupported DMG format: $FORMAT" >&2; exit 1 ;; esac
mkdir -p "$PWD/dist"
# Build directly into a private staging directory on the destination volume.
# Avoid copying the complete JDK and app a second time before compression.
STAGING="$(mktemp -d "$PWD/dist/.dmg-stage.XXXXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
time bash build-app.sh "$STAGING"
APP="$STAGING/VK Patch Studio.app"
[[ "$(lipo -archs "$APP/Contents/MacOS/VKPatchStudio")" == arm64 ]]
ln -s /Applications "$STAGING/Applications"
DMG="$PWD/dist/VK-Patch-dev-arm64.dmg"
# Keep the old image until the replacement passes verification.
IMAGE_DIR="$(mktemp -d "$PWD/dist/.dmg-image.XXXXXXXX")"
trap 'rm -rf "$STAGING" "$IMAGE_DIR"' EXIT
TEMP_DMG="$IMAGE_DIR/VK-Patch-dev-arm64.dmg"
echo "DMG format: $FORMAT"
time hdiutil create -volname "VK Patch Studio" -srcfolder "$STAGING" -format "$FORMAT" -ov "$TEMP_DMG"
time hdiutil verify "$TEMP_DMG"
test -s "$TEMP_DMG"
stat -f 'DMG bytes: %z' "$TEMP_DMG"
rm -rf "$PWD/dist/VK Patch Studio.app"
mv "$APP" "$PWD/dist/VK Patch Studio.app"
mv -f "$TEMP_DMG" "$DMG"
echo "Собрано: $DMG"
