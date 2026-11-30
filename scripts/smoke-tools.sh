#!/bin/bash
set -euo pipefail
APP="$1"
BIN="$APP/Contents/Resources/Toolchain/bin"
bash "$(dirname "$0")/check-oracle-jdk.sh" "$APP/Contents/Resources/Toolchain/jdk"
"$BIN/java-check"
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Library/Android/sdk}}"
source "$(dirname "$0")/android-versions.sh"
PLATFORM="$SDK/platforms/android-$ANDROID_PLATFORM_VERSION/android.jar"
grep -Eq '^Pkg\.Revision[[:space:]]*=[[:space:]]*37\.0\.0[[:space:]]*
test -f "$PLATFORM"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home"
mkdir -p "$HOME" "$T/framework"
cat > "$T/AndroidManifest.xml" <<'EOF'
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="com.example.vkpatchsmoke"><uses-sdk android:minSdkVersion="28" android:targetSdkVersion="37"/><application android:label="Smoke"/></manifest>
EOF
mkdir -p "$T/res/values"
printf '%s\n' '<resources><string name="app_name">Smoke</string></resources>' > "$T/res/values/strings.xml"
# A resource-less APK triggers Apktool's shared-library resource detection.
sed -i '' 's/android:label="Smoke"/android:label="@string\/app_name"/' "$T/AndroidManifest.xml"
"$BIN/aapt2" compile --dir "$T/res" -o "$T/resources.zip"
"$BIN/aapt2" link -I "$PLATFORM" --manifest "$T/AndroidManifest.xml" -o "$T/input.apk" "$T/resources.zip"
"$BIN/apktool" d -p "$T/framework" -o "$T/decoded" "$T/input.apk"
# Verify rebuild uses a temporary executable, not the signed bundle.
before="$(shasum -a 256 "$BIN/aapt2")"
"$BIN/apktool" b -p "$T/framework" -o "$T/rebuilt.apk" "$T/decoded" 2>&1 | tee "$T/rebuild.log"
grep -Fq 'using a private writable aapt2 copy' "$T/rebuild.log"
test "$before" = "$(shasum -a 256 "$BIN/aapt2")"
"$BIN/zipalign" -P 16 -f 4 "$T/rebuilt.apk" "$T/aligned.apk"
"$BIN/keytool" -genkeypair -keystore "$T/smoke.p12" -storetype PKCS12 -storepass android -keypass android -alias smoke -keyalg RSA -keysize 2048 -validity 1 -dname CN=Smoke
"$BIN/apksigner" sign --ks "$T/smoke.p12" --ks-key-alias smoke --ks-pass pass:android --key-pass pass:android --out "$T/signed.apk" "$T/aligned.apk"
"$BIN/apksigner" verify --verbose "$T/signed.apk"
"$BIN/zipalign" -c -P 16 4 "$T/signed.apk"
echo 'Offline APK toolchain smoke test passed.'
 "$APP/Contents/Resources/Toolchain/licenses/android-build-tools.properties"
test -f "$PLATFORM"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home"
mkdir -p "$HOME" "$T/framework"
cat > "$T/AndroidManifest.xml" <<'EOF'
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="com.example.vkpatchsmoke"><uses-sdk android:minSdkVersion="28" android:targetSdkVersion="36"/><application android:label="Smoke"/></manifest>
EOF
mkdir -p "$T/res/values"
printf '%s\n' '<resources><string name="app_name">Smoke</string></resources>' > "$T/res/values/strings.xml"
# A resource-less APK triggers Apktool's shared-library resource detection.
sed -i '' 's/android:label="Smoke"/android:label="@string\/app_name"/' "$T/AndroidManifest.xml"
"$BIN/aapt2" compile --dir "$T/res" -o "$T/resources.zip"
"$BIN/aapt2" link -I "$PLATFORM" --manifest "$T/AndroidManifest.xml" -o "$T/input.apk" "$T/resources.zip"
"$BIN/apktool" d -p "$T/framework" -o "$T/decoded" "$T/input.apk"
# Verify rebuild uses a temporary executable, not the signed bundle.
before="$(shasum -a 256 "$BIN/aapt2")"
"$BIN/apktool" b -p "$T/framework" -o "$T/rebuilt.apk" "$T/decoded" 2>&1 | tee "$T/rebuild.log"
grep -Fq 'using a private writable aapt2 copy' "$T/rebuild.log"
test "$before" = "$(shasum -a 256 "$BIN/aapt2")"
"$BIN/zipalign" -P 16 -f 4 "$T/rebuilt.apk" "$T/aligned.apk"
"$BIN/keytool" -genkeypair -keystore "$T/smoke.p12" -storetype PKCS12 -storepass android -keypass android -alias smoke -keyalg RSA -keysize 2048 -validity 1 -dname CN=Smoke
"$BIN/apksigner" sign --ks "$T/smoke.p12" --ks-key-alias smoke --ks-pass pass:android --key-pass pass:android --out "$T/signed.apk" "$T/aligned.apk"
"$BIN/apksigner" verify --verbose "$T/signed.apk"
"$BIN/zipalign" -c -P 16 4 "$T/signed.apk"
echo 'Offline APK toolchain smoke test passed.'
