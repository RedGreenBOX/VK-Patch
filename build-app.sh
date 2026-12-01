#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ $(uname -s) != Darwin ]]; then echo 'Для сборки .app необходима macOS.' >&2; exit 1; fi
BUILD_NUMBER="${GITHUB_RUN_NUMBER:-3}"
[[ "$BUILD_NUMBER" =~ ^[0-9]+$ ]] || exit 1
time swift build --disable-build-manifest-caching -c release --product VKPatchStudio
BIN="$(swift build -c release --show-bin-path)/VKPatchStudio"
# Optional private staging directory supplied by build-dmg.sh.
# Standalone builds continue to produce dist/VK Patch Studio.app.
OUTPUT_DIR="${1:-$PWD/dist}"
mkdir -p "$OUTPUT_DIR"
APP="$OUTPUT_DIR/VK Patch Studio.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/VKPatchStudio"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>VKPatchStudio</string>
<key>CFBundleIdentifier</key><string>local.vkpatchstudio</string>
<key>CFBundleName</key><string>VK Patch Studio</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.134.0</string>
<key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
plutil -lint "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
ICON_TMP="$(mktemp -d)"
trap 'rm -rf "$ICON_TMP"' EXIT
swift scripts/render-icon.swift "$ICON_TMP/AppIcon.iconset"
iconutil -c icns "$ICON_TMP/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
test -s "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICON_TMP"
trap - EXIT
bash scripts/bundle-tools.sh "$APP"
codesign --force --sign - "$APP"
codesign --verify --strict --verbose=2 "$APP"
for tool in aapt2-apktool aapt2 zipalign; do
  codesign --verify --strict --all-architectures "$APP/Contents/Resources/Toolchain/bin/$tool"
done
bash scripts/smoke-tools.sh "$APP"
echo "Собрано: $APP"
