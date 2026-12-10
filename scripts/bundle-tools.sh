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
bash "$(dirname "$0")/jvm-heap.sh" --self-test
cp "$(dirname "$0")/jvm-heap.sh" "$ROOT/lib/jvm-heap.sh"
mkdir -p "$ROOT/lib/selective-analysis"
# The optional accelerator must not block a release when a bundled
# Apktool fork changes its private Java ABI. Pipeline checks availability
# and falls back to the full decoder.
rm -f "$ROOT/bin/selective-analysis"
if "$ROOT/jdk/bin/javac" -cp "$ROOT/lib/apktool.jar" -d "$ROOT/lib/selective-analysis" "$(dirname "$0")/SelectiveAnalysis.java"; then
cat > "$ROOT/bin/selective-analysis" <<'EOF'
#!/bin/bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"
unset JAVA_TOOL_OPTIONS JDK_JAVA_OPTIONS _JAVA_OPTIONS
source "$here/../lib/jvm-heap.sh"
memory="$(/usr/sbin/sysctl -n hw.memsize 2>/dev/null || echo 8589934592)"
if [[ ! "$memory" =~ ^[0-9]+$ ]]; then memory=8589934592; fi
available="$(LC_ALL=C /usr/bin/vm_stat 2>/dev/null | vkpatch_vm_available_mib)" || available=0
heap="$(vkpatch_heap_mib "$((memory / 1048576))" "$available")m"
exec "$here/../jdk/bin/java" -Djava.awt.headless=true "-Xmx$heap" -cp "$here/../lib/selective-analysis:$here/../lib/apktool.jar" SelectiveAnalysis "$@"
EOF
chmod 755 "$ROOT/bin/selective-analysis"
else
  rm -rf "$ROOT/lib/selective-analysis"
  echo "WARNING: selective-analysis Java ABI unavailable; full Apktool fallback enabled." >&2
fi
cat > "$ROOT/bin/apktool" <<'EOF'
#!/bin/bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"
unset JAVA_TOOL_OPTIONS JDK_JAVA_OPTIONS _JAVA_OPTIONS
source "$here/../lib/jvm-heap.sh"
memory="$(/usr/sbin/sysctl -n hw.memsize 2>/dev/null || echo 8589934592)"
if [[ ! "$memory" =~ ^[0-9]+$ ]]; then memory=8589934592; fi
physical_mib=$((memory / 1048576))
available_mib="$(LC_ALL=C /usr/bin/vm_stat 2>/dev/null | vkpatch_vm_available_mib)" || available_mib=0
heap="$(vkpatch_heap_mib "$physical_mib" "$available_mib")m"
echo "Apktool: JVM heap limit $heap; physical ${physical_mib} MiB; estimated reclaimable ${available_mib} MiB (0 = unavailable)" >&2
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
  # Use a durable, content-addressed compiler path for the explicit permission
  # check and every later full build. Never remove quarantine or re-sign here.
  source="$here/aapt2-apktool"
  if ! /usr/bin/codesign --verify --strict --all-architectures "$source"; then
    echo 'AAPT2_SIGNATURE_INVALID: bundled compiler failed signature verification.' >&2
    exit 41
  fi
  digest="$(/usr/bin/shasum -a 256 "$source" | /usr/bin/awk '{print $1}')"
  [[ "$digest" =~ ^[0-9a-f]{64}$ ]] || exit 41
  umask 077
  support="$HOME/Library/Application Support"
  appdir="$support/VKPatchStudio"
  cache="$appdir/aapt2"
  work="$cache/$digest"
  private_dir() {
    local dir="$1" attrs
    if [[ -L "$dir" ]]; then return 1; fi
    if [[ ! -d "$dir" ]]; then /bin/mkdir -m 700 "$dir" || return 1; fi
    attrs="$(/usr/bin/stat -f '%u %Lp' "$dir")" || return 1
    [[ "$attrs" == "$(/usr/bin/id -u) 700" && ! -L "$dir" ]]
  }
  if [[ ! -d "$support" || -L "$appdir" ]]; then
    echo 'AAPT2_STORAGE_ERROR: Application Support unavailable or unsafe.' >&2
    exit 43
  fi
  if [[ ! -d "$appdir" ]]; then /bin/mkdir -m 700 "$appdir"; fi
  if [[ ! -d "$appdir" || -L "$appdir" || "$(/usr/bin/stat -f '%u' "$appdir")" != "$(/usr/bin/id -u)" ]] ||
     ! private_dir "$cache" || ! private_dir "$work"; then
    echo 'AAPT2_STORAGE_ERROR: compiler storage is not a private owned directory.' >&2
    exit 43
  fi
  compiler="$work/aapt2"
  if [[ ! -e "$compiler" && ! -L "$compiler" ]]; then
    stage="$(/usr/bin/mktemp -d "$work/.stage.XXXXXXXX")"
    trap 'rm -rf "$stage"' EXIT
    /usr/bin/ditto "$source" "$stage/aapt2"
    /bin/chmod 700 "$stage/aapt2"
    # Publish without replacing a previously approved file. Preserve metadata.
    /bin/ln "$stage/aapt2" "$compiler" || {
      [[ -f "$compiler" && ! -L "$compiler" ]] || exit 43
    }
    /bin/rm -rf "$stage"
    trap - EXIT
  fi
  if [[ ! -f "$compiler" || -L "$compiler" || ! -x "$compiler" ||
        "$(/usr/bin/stat -f '%u %Lp %l' "$compiler")" != "$(/usr/bin/id -u) 700 1" ]] ||
     ! /usr/bin/cmp -s "$source" "$compiler" ||
     ! /usr/bin/codesign --verify --strict --all-architectures "$compiler"; then
    echo 'AAPT2_SIGNATURE_INVALID: stored compiler differs from the signed bundle or has unsafe attributes. Reinstall a verified DMG or ask the developer for help.' >&2
    exit 41
  fi
  echo "Apktool: using verified persistent AAPT2: $compiler" >&2
  echo "AAPT2 SHA-256: $digest" >&2
  if ! "$compiler" version; then
    echo 'AAPT2_LAUNCH_FAILED: signature and content verified, but macOS did not allow a successful launch. Check the exact system alert. This dev build is not notarized.' >&2
    exit 42
  fi
  echo 'AAPT2_LAUNCH_OK' >&2
  if [[ "$1" == --check-aapt2 ]]; then exit 0; fi
  "$here/../jdk/bin/java" -Djava.awt.headless=true "-Xmx$heap" "-Djava.io.tmpdir=${TMPDIR:-$(/usr/bin/getconf DARWIN_USER_TEMP_DIR)}" -jar "$here/../lib/apktool.jar" "$@" --aapt "$compiler"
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
