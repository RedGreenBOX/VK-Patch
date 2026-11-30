#!/bin/bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
source "$SCRIPT_DIR/android-versions.sh"
SDK="$(cd "${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Library/Android/sdk}}" && pwd -P)"
manager="$SDK/cmdline-tools/latest/bin/sdkmanager"
if [[ ! -x "$manager" ]]; then
  manager="$(command -v sdkmanager || true)"
fi
test -n "$manager" && test -x "$manager" || { echo "Android SDK Manager not found" >&2; exit 1; }
BT="$SDK/build-tools/$ANDROID_BUILD_TOOLS_VERSION"
PLATFORM="$SDK/platforms/android-$ANDROID_PLATFORM_VERSION"
if [[ ! -f "$BT/source.properties" || ! -x "$BT/aapt2" || ! -f "$PLATFORM/android.jar" ]]; then
  # The hosted runner already accepts Android SDK licenses. Do not silently
  # accept additional licenses on the user's local computer.
  "$manager" --sdk_root="$SDK" --channel=0 --install \
    "build-tools;$ANDROID_BUILD_TOOLS_VERSION" "platforms;android-$ANDROID_PLATFORM_VERSION"
fi
test -f "$BT/source.properties"
actual="$(sed -n 's/^Pkg\.Revision[[:space:]]*=[[:space:]]*//p' "$BT/source.properties" | tr -d '\r[:blank:]')"
[[ "$actual" == "$ANDROID_BUILD_TOOLS_VERSION" ]] || { echo "Unexpected Android Build Tools: $actual" >&2; exit 1; }
test -x "$BT/aapt2"
test -x "$BT/zipalign"
test -f "$BT/lib/apksigner.jar"
test -f "$PLATFORM/android.jar"
echo "Android Build Tools $actual, API $ANDROID_PLATFORM_VERSION"
