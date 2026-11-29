#!/bin/bash
set -euo pipefail
APP="$1"
BIN="$APP/Contents/Resources/Toolchain/bin"
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Library/Android/sdk}}"
PLATFORM="$SDK/platforms/android-36/android.jar"
test -f "$PLATFORM"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home"
mkdir -p "$HOME" "$T/framework"
cat > "$T/AndroidManifest.xml" <<'EOF'
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="com.example.vkpatchsmoke"><uses-sdk android:minSdkVersion="28" android:targetSdkVersion="36"/><application android:label="Smoke"/></manifest>
EOF
"$BIN/aapt2" link -I "$PLATFORM" --manifest "$T/AndroidManifest.xml" -o "$T/input.apk"
"$BIN/apktool" d -p "$T/framework" -o "$T/decoded" "$T/input.apk"
"$BIN/apktool" b -p "$T/framework" -o "$T/rebuilt.apk" "$T/decoded"
"$BIN/zipalign" -P 16 -f 4 "$T/rebuilt.apk" "$T/aligned.apk"
"$BIN/keytool" -genkeypair -keystore "$T/smoke.p12" -storetype PKCS12 -storepass android -keypass android -alias smoke -keyalg RSA -keysize 2048 -validity 1 -dname CN=Smoke
"$BIN/apksigner" sign --ks "$T/smoke.p12" --ks-key-alias smoke --ks-pass pass:android --key-pass pass:android --out "$T/signed.apk" "$T/aligned.apk"
"$BIN/apksigner" verify --verbose "$T/signed.apk"
"$BIN/zipalign" -c -P 16 4 "$T/signed.apk"
echo 'Offline APK toolchain smoke test passed.'
