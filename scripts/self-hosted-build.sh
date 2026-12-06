#!/usr/bin/env bash
# Run only reviewed repository code under a dedicated non-root build account.
set -euo pipefail
umask 077
cd "$(dirname "${BASH_SOURCE[0]}")/.."
if (( EUID == 0 )); then echo "Do not run builds as root." >&2; exit 1; fi
mode="${1:-core}"
case "$mode" in core|android) ;; *) echo "Usage: bash scripts/self-hosted-build.sh [core|android]" >&2; exit 2;; esac
jobs="${VKPATCH_BUILD_JOBS:-4}"
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || { echo "Invalid VKPATCH_BUILD_JOBS" >&2; exit 2; }
for cmd in git swift python3 tee sha256sum; do command -v "$cmd" >/dev/null || { echo "Missing: $cmd" >&2; exit 1; }; done
output_root="${VKPATCH_RESULTS_DIR:-$HOME/vkpatch-results}"
mkdir -p "$output_root"
result="$(mktemp -d "$output_root/$(git rev-parse --short HEAD).XXXXXXXX")"
echo "Local results: $result"
exec > >(tee "$result/build.log") 2>&1
swift --version
git rev-parse HEAD > "$result/commit.txt"
python3 scripts/test_ci_swift_cache.py
python3 tools/test-max-android-check.py
python3 tools/test-gis-android-check.py
swift test --jobs "$jobs" --disable-build-manifest-caching
swift run --skip-build VKPatchAudit catalog > "$result/catalog.json"
if [[ "$mode" == android ]]; then
    for cmd in java gradle sdkmanager; do command -v "$cmd" >/dev/null || { echo "Missing: $cmd" >&2; exit 1; }; done
    : "${ANDROID_HOME:?Set ANDROID_HOME to the Android SDK}"
    : "${ANDROID_NDK_HOME:?Set ANDROID_NDK_HOME to NDK r30}"
    [[ -d "$ANDROID_HOME" && -f "$ANDROID_NDK_HOME/source.properties" ]]
    swift sdk list | grep -Fx 'swift-6.4.3-RELEASE_android'
    sdkmanager "platforms;android-36" "build-tools;36.0.0"
    gradle --no-daemon --max-workers "$jobs" -p android/tools-check test
    private_sdk="$(mktemp -d)"
    trap 'rm -rf "$private_sdk"' EXIT
    version="$(sed -n 's/^Pkg.Revision = //p' "$ANDROID_NDK_HOME/source.properties")"
    [[ -n "$version" ]]
    mkdir -p "$private_sdk/ndk"
    ln -s "$ANDROID_NDK_HOME" "$private_sdk/ndk/$version"
    ANDROID_HOME="$private_sdk" ANDROID_SDK_ROOT="$private_sdk" bash scripts/build-android-native.sh
    gradle --no-daemon --max-workers "$jobs" -p android :app:testDebugUnitTest :app:assembleDebug
    asset="$result/VK-Patch-dev-android-arm64.apk"
    cp android/app/build/outputs/apk/debug/app-debug.apk "$asset"
    python3 - "$asset" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    names = set(z.namelist())
    for lib in ("libVKPatchCoreABI.so", "libvkpatch_jni.so"):
        assert "lib/arm64-v8a/" + lib in names, lib
    assert not any(n.startswith(("lib/x86/", "lib/x86_64/", "lib/armeabi-v7a/")) for n in names)
    assert z.testzip() is None
PY
    (cd "$result" && sha256sum VK-Patch-dev-android-arm64.apk > SHA256SUMS)
fi
echo "SUCCESS: $mode; local results: $result"
