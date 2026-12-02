#!/usr/bin/env bash
# Build the existing Swift core, JNI and their ARM64 runtime dependencies.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${ANDROID_NDK_HOME:?Set ANDROID_NDK_HOME to the matching Android NDK}"
sdk_root="${SWIFT_ANDROID_SDK_ROOT:-$HOME/.config/swiftpm/swift-sdks/swift-6.4.3-RELEASE_android.artifactbundle/swift-android}"
test -d "$sdk_root"
sdk_setup="$(find "$sdk_root" -name setup-android-sdk.sh -print -quit)"
if [[ -n "$sdk_setup" ]]; then bash "$sdk_setup"; fi
PKG_CONFIG_LIBDIR=/nonexistent PKG_CONFIG_PATH= swift build --build-system native \
    --product VKPatchCoreABI --swift-sdk swift-6.4.3-RELEASE_android \
    --triple aarch64-unknown-linux-android28 -c release
# SwiftPM target-directory spelling can differ by build-system version.
core_dir="$(PKG_CONFIG_LIBDIR=/nonexistent PKG_CONFIG_PATH= swift build --build-system native \
    --product VKPatchCoreABI --swift-sdk swift-6.4.3-RELEASE_android \
    --triple aarch64-unknown-linux-android28 -c release --show-bin-path)"
core="$core_dir/libVKPatchCoreABI.so"
test -f "$core"
ndk="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/linux-x86_64"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
cp "$core" "$stage/"
"$ndk/bin/aarch64-linux-android28-clang" -shared -fPIC -O2 -Wall -Wextra \
    -Iinclude android/native/vkpatch_jni.c -L"$stage" -lVKPatchCoreABI \
    -Wl,--no-undefined -Wl,-z,max-page-size=16384 \
    -o "$stage/libvkpatch_jni.so"
python3 scripts/stage-android-libs.py "$stage" "$sdk_root" "$ndk"
dest=android/app/src/main/jniLibs/arm64-v8a
mkdir -p "$dest"
# Replace only generated libraries after a successful complete staging.
find "$dest" -maxdepth 1 -type f -name '*.so' -delete
cp "$stage/"*.so "$dest/"
