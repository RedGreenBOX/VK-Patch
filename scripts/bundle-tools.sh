#!/bin/bash
set -euo pipefail
APP="$1"
ROOT="$APP/Contents/Resources/Toolchain"
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Library/Android/sdk}}"
BT="$SDK/build-tools/36.0.0"
: "${JAVA_HOME:?Set JAVA_HOME to an ARM64 Temurin JDK 21}"
test -x "$JAVA_HOME/bin/keytool"
test -x "$BT/zipalign"
test -x "$BT/aapt2"
test -f "$BT/lib/apksigner.jar"
test -f "$BT/NOTICE.txt"
mkdir -p "$ROOT/bin" "$ROOT/lib" "$ROOT/licenses"
ditto "$JAVA_HOME" "$ROOT/jdk"
cp "$BT/zipalign" "$BT/aapt2" "$ROOT/bin/"
cp "$BT/lib/apksigner.jar" "$ROOT/lib/"
cp "$BT/NOTICE.txt" "$ROOT/licenses/android-build-tools-NOTICE.txt"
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
curl -fL --retry 3 --connect-timeout 20 -o "$ROOT/licenses/apktool-LICENSE" 'https://raw.githubusercontent.com/iBotPeaches/Apktool/v3.0.3/LICENSE.md'
cat > "$ROOT/licenses/SOURCES.txt" <<'EOF'
Eclipse Temurin JDK 21: GPL-2.0 with Classpath Exception; see jdk/legal and jdk/release.
https://github.com/adoptium/temurin21-binaries/releases
https://github.com/adoptium/jdk21u
Apktool 3.0.3 (Apache 2.0): https://github.com/iBotPeaches/Apktool/tree/v3.0.3
AOSP zipalign/aapt2/apksigner (Apache 2.0 and included third-party notices):
https://android.googlesource.com/platform/build/+/refs/heads/main/tools/zipalign/
https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/tools/aapt2/
https://android.googlesource.com/platform/tools/apksig/
Only these open-source Build-Tools components are copied, not the SDK.
EOF
cat > "$ROOT/bin/apktool" <<'EOF'
#!/bin/bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"
unset JAVA_TOOL_OPTIONS JDK_JAVA_OPTIONS _JAVA_OPTIONS
if [[ "${1:-}" == b || "${1:-}" == build ]]; then
  # Apktool calls setExecutable on aapt2. App Translocation and mounted
  # DMGs are read-only; never ask it to mutate the signed app bundle.
  temp_root="$(cd "${TMPDIR:-$(/usr/bin/getconf DARWIN_USER_TEMP_DIR)}" && pwd -P)"
  work="$(mktemp -d "$temp_root/vkpatch-aapt.XXXXXXXX")"
  trap 'rm -rf "$work"' EXIT
  cp "$here/aapt2" "$work/aapt2"
  chmod 700 "$work/aapt2"
  echo "Apktool: using a private writable aapt2 copy" >&2
  "$here/../jdk/bin/java" -Xmx4g "-Djava.io.tmpdir=${TMPDIR:-$(/usr/bin/getconf DARWIN_USER_TEMP_DIR)}" -jar "$here/../lib/apktool.jar" "$@" --aapt "$work/aapt2"
  exit $?
fi
exec "$here/../jdk/bin/java" -Xmx4g "-Djava.io.tmpdir=${TMPDIR:-$(/usr/bin/getconf DARWIN_USER_TEMP_DIR)}" -jar "$here/../lib/apktool.jar" "$@"
EOF
cat > "$ROOT/bin/apksigner" <<'EOF'
#!/bin/bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"
unset JAVA_TOOL_OPTIONS JDK_JAVA_OPTIONS _JAVA_OPTIONS
exec "$here/../jdk/bin/java" -jar "$here/../lib/apksigner.jar" "$@"
EOF
cat > "$ROOT/bin/keytool" <<'EOF'
#!/bin/bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"
unset JAVA_TOOL_OPTIONS JDK_JAVA_OPTIONS _JAVA_OPTIONS
exec "$here/../jdk/bin/keytool" "$@"
EOF
chmod 755 "$ROOT/bin/"*
"$ROOT/bin/apktool" v
"$ROOT/bin/apksigner" version
"$ROOT/bin/aapt2" version
