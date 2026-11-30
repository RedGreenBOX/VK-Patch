#!/bin/bash
set -euo pipefail
APP="$1"
ROOT="$APP/Contents/Resources/Toolchain"
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Library/Android/sdk}}"
source "$(dirname "$0")/android-versions.sh"
BT="$SDK/build-tools/$ANDROID_BUILD_TOOLS_VERSION"
test -f "$BT/source.properties"
actual="$(sed -n 's/^Pkg\.Revision[[:space:]]*=[[:space:]]*//p' "$BT/source.properties" | tr -d '\r[:blank:]')"
[[ "$actual" == "$ANDROID_BUILD_TOOLS_VERSION" ]] || { echo "Expected Android Build Tools $ANDROID_BUILD_TOOLS_VERSION; found $actual" >&2; exit 1; }
: "${JAVA_HOME:?Set JAVA_HOME to Oracle JDK 27.0.1.1 ARM64}"
bash "$(dirname "$0")/check-oracle-jdk.sh" "$JAVA_HOME"
test -x "$BT/zipalign"
test -x "$BT/aapt2"
test -f "$BT/lib/apksigner.jar"
test -f "$BT/NOTICE.txt"
mkdir -p "$ROOT/bin" "$ROOT/lib" "$ROOT/licenses"
ditto "$JAVA_HOME" "$ROOT/jdk"
bash "$(dirname "$0")/check-oracle-jdk.sh" "$ROOT/jdk"
cp "$BT/zipalign" "$BT/aapt2" "$ROOT/bin/"
cp "$BT/lib/apksigner.jar" "$ROOT/lib/"
cp "$BT/NOTICE.txt" "$ROOT/licenses/android-build-tools-NOTICE.txt"
cp "$BT/source.properties" "$ROOT/licenses/android-build-tools.properties"
for binary in "$ROOT/bin/zipalign" "$ROOT/bin/aapt2" "$ROOT/jdk/bin/java" "$ROOT/jdk/bin/keytool"; do
  lipo "$binary" -verify_arch arm64
done
APKTOOL_DIGEST=dbf930b076c6b9be08d57c449cacefc3bdd6b71ebd59b3066fc0e1f5b14f9423
CACHE="$HOME/.cache/vkpatch-tools"
mkdir -p "$CACHE"
JAR="$CACHE/apktool_3.0.3.jar"
if ! printf '%s  %s\n' "$APKTOOL_DIGEST" "$JAR" | shasum -a 256 -c - >/dev/null 2>&1; then
  TMP="$(mktemp "$CACHE/apktool.XXXXXXXX")"
  trap 'rm -f "$TMP"' EXIT
  curl -fL --retry 3 --connect-timeout 20 -o "$TMP" 'https://github.com/iBotPeaches/Apktool/releases/download/v3.0.3/apktool_3.0.3.jar'
  printf '%s  %s\n' "$APKTOOL_DIGEST" "$TMP" | shasum -a 256 -c -
  mv -f "$TMP" "$JAR"
  trap - EXIT
fi
cp "$JAR" "$ROOT/lib/apktool.jar"
printf '%s  %s\n' "$APKTOOL_DIGEST" "$ROOT/lib/apktool.jar" | shasum -a 256 -c -
# The official SDK aapt2 rejects synthetic resource names used in already
# compiled APKs. Use Apktool's own patched universal binary for reconstruction.
unzip -p "$ROOT/lib/apktool.jar" prebuilt/macosx/aapt2 > "$ROOT/bin/aapt2-apktool"
chmod 755 "$ROOT/bin/aapt2-apktool"
lipo "$ROOT/bin/aapt2-apktool" -verify_arch arm64
# Explicitly sign each native tool before sealing the parent app.
# Never alter Oracle's JDK or remove quarantine attributes.
for tool in aapt2-apktool aapt2 zipalign; do
  /usr/bin/codesign --force --sign - --identifier "local.vkpatchstudio.tool.$tool" "$ROOT/bin/$tool"
  /usr/bin/codesign --verify --strict --all-architectures --verbose=2 "$ROOT/bin/$tool"
done
"$ROOT/bin/aapt2-apktool" version
curl -fL --retry 3 --connect-timeout 20 -o "$ROOT/licenses/apktool-LICENSE" 'https://raw.githubusercontent.com/iBotPeaches/Apktool/v3.0.3/LICENSE.md'
cat > "$ROOT/licenses/SOURCES.txt" <<'EOF'
Oracle JDK 27.0.1.1 ARM64: Oracle No-Fee Terms and Conditions (NFTC).
Redistribution is permitted under NFTC without fees; the complete JDK Home and legal notices are retained.
https://www.oracle.com/downloads/licenses/no-fee-license.html
https://www.oracle.com/java/technologies/downloads/
https://www.oracle.com/java/technologies/javase/27all-relnotes.html
See jdk/legal and jdk/release. Do not remove or modify Oracle JDK files or notices.
Apktool 3.0.3 (Apache 2.0): https://github.com/iBotPeaches/Apktool/tree/v3.0.3
AOSP zipalign/aapt2/apksigner from Android SDK Build Tools 37.0.0 (Apache 2.0 and included third-party notices):
https://android.googlesource.com/platform/build/+/refs/heads/main/tools/zipalign/
https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/tools/aapt2/
https://android.googlesource.com/platform/tools/apksig/
The patched aapt2 used for Apktool reconstruction is extracted from the SHA-256 verified Apktool 3.0.3 jar (prebuilt/macosx/aapt2). The SDK aapt2 remains available for fixture generation and diagnostics.
https://github.com/iBotPeaches/Apktool/tree/v3.0.3
Only these open-source Build-Tools components are copied, not the SDK.
EOF
cat > "$ROOT/bin/apktool" <<'EOF'
#!/bin/bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"
unset JAVA_TOOL_OPTIONS JDK_JAVA_OPTIONS _JAVA_OPTIONS
memory="$(/usr/sbin/sysctl -n hw.memsize 2>/dev/null || echo 8589934592)"
if [[ ! "$memory" =~ ^[0-9]+$ ]]; then memory=8589934592; fi
heap=3g
if (( memory > 34359738368 )); then heap=8g
elif (( memory > 17179869184 )); then heap=6g
elif (( memory > 8589934592 )); then heap=4g
fi
echo "Apktool: JVM heap limit $heap" >&2
if [[ "${1:-}" == --raw-build ]]; then
  shift
  decoded="${@: -1}"
  [[ -f "$decoded/AndroidManifest.xml" ]] || exit 1
  magic="$(od -An -tx1 -N4 "$decoded/AndroidManifest.xml" | tr -d '[:space:]')"
  [[ "$magic" == 03000800 ]] || { echo 'ERROR: raw build requires binary AndroidManifest.xml' >&2; exit 1; }
  echo 'Apktool: raw resource build, no AAPT2' >&2
  exec "$here/../jdk/bin/java" -Djava.awt.headless=true "-Xmx$heap" "-Djava.io.tmpdir=${TMPDIR:-$(/usr/bin/getconf DARWIN_USER_TEMP_DIR)}" -jar "$here/../lib/apktool.jar" b "$@"
fi
if [[ "${1:-}" == b || "${1:-}" == build || "${1:-}" == --check-aapt2 ]]; then
  # Apktool calls setExecutable on aapt2. App Translocation and mounted
  # DMGs are read-only; never ask it to mutate the signed app bundle.
  temp_root="$(cd "${TMPDIR:-$(/usr/bin/getconf DARWIN_USER_TEMP_DIR)}" && pwd -P)"
  work="$(mktemp -d "$temp_root/vkpatch-aapt.XXXXXXXX")"
  trap 'rm -rf "$work"' EXIT
  /usr/bin/codesign --verify --strict --all-architectures "$here/aapt2-apktool" || {
    echo 'ERROR: bundled AAPT2 signature is invalid; reinstall a verified DMG.' >&2
    exit 1
  }
  /usr/bin/ditto "$here/aapt2-apktool" "$work/aapt2"
  chmod 700 "$work/aapt2"
  /usr/bin/codesign --verify --strict --all-architectures "$work/aapt2" || {
    echo 'ERROR: temporary AAPT2 signature is invalid.' >&2
    exit 1
  }
  echo "Apktool: using a private writable aapt2 copy (signed Apktool patched compiler)" >&2
  if ! "$work/aapt2" version; then
    echo 'ERROR: AAPT2 could not start. Check macOS Privacy & Security and the exact system alert. This development build is not notarized.' >&2
    exit 1
  fi
  if [[ "$1" == --check-aapt2 ]]; then exit 0; fi
  "$here/../jdk/bin/java" -Djava.awt.headless=true "-Xmx$heap" "-Djava.io.tmpdir=${TMPDIR:-$(/usr/bin/getconf DARWIN_USER_TEMP_DIR)}" -jar "$here/../lib/apktool.jar" "$@" --aapt "$work/aapt2"
  exit $?
fi
exec "$here/../jdk/bin/java" -Djava.awt.headless=true "-Xmx$heap" "-Djava.io.tmpdir=${TMPDIR:-$(/usr/bin/getconf DARWIN_USER_TEMP_DIR)}" -jar "$here/../lib/apktool.jar" "$@"
EOF
cat > "$ROOT/bin/apksigner" <<'EOF'
#!/bin/bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"
unset JAVA_TOOL_OPTIONS JDK_JAVA_OPTIONS _JAVA_OPTIONS
exec "$here/../jdk/bin/java" -Djava.awt.headless=true -jar "$here/../lib/apksigner.jar" "$@"
EOF
cat > "$ROOT/bin/keytool" <<'EOF'
#!/bin/bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"
unset JAVA_TOOL_OPTIONS JDK_JAVA_OPTIONS _JAVA_OPTIONS
exec "$here/../jdk/bin/keytool" -J-Djava.awt.headless=true "$@"
EOF
cat > "$ROOT/bin/java-check" <<'EOF'
#!/bin/bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"
unset JAVA_TOOL_OPTIONS JDK_JAVA_OPTIONS _JAVA_OPTIONS
jdk="$here/../jdk"
if ! result="$("$jdk/bin/java" -Djava.awt.headless=true -XshowSettings:properties -version 2>&1)"; then
  printf '%s\n' "$result" >&2
  echo 'Bundled Oracle JVM could not start.' >&2
  exit 1
fi
for property in 'java.version = 27.0.1.1' 'java.vendor = Oracle Corporation' 'os.arch = aarch64' 'java.awt.headless = true'; do
  if ! printf '%s\n' "$result" | sed 's/^[[:space:]]*//' | grep -Fxq "$property"; then
    printf '%s\n' "$result" >&2
    printf 'Unexpected JVM property: expected %s\n' "$property" >&2
    exit 1
  fi
done
printf 'Oracle JDK 27.0.1.1 · ARM64 · headless\n'
/usr/bin/sw_vers
EOF
chmod 755 "$ROOT/bin/"*
"$ROOT/bin/java-check"
"$ROOT/bin/apktool" v
"$ROOT/bin/apksigner" version
"$ROOT/bin/aapt2" version
echo "Bundled Android Build Tools $actual"
