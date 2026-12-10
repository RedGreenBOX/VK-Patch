#!/bin/bash
set -euo pipefail
APP="$1"
BIN="$APP/Contents/Resources/Toolchain/bin"
bash "$(dirname "$0")/check-oracle-jdk.sh" "$APP/Contents/Resources/Toolchain/jdk"
"$BIN/java-check"
for tool in aapt2-apktool aapt2 zipalign; do
  /usr/bin/codesign --verify --strict --all-architectures "$BIN/$tool"
done
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Library/Android/sdk}}"
source "$(dirname "$0")/android-versions.sh"
PLATFORM="$SDK/platforms/android-$ANDROID_PLATFORM_VERSION/android.jar"
actual="$(sed -n 's/^Pkg\.Revision[[:space:]]*=[[:space:]]*//p' "$APP/Contents/Resources/Toolchain/licenses/android-build-tools.properties" | tr -d '\r[:blank:]')"
[[ "$actual" == "$ANDROID_BUILD_TOOLS_VERSION" ]]
test -f "$PLATFORM"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home"
mkdir -p "$HOME/Library/Application Support" "$T/framework" "$T/selective-test"
if [[ -x "$BIN/selective-analysis" ]]; then
  "$BIN/selective-analysis" --self-test "$T/selective-test" | tee "$T/selective.log"
  grep -Fq SELECTIVE_ANALYSIS_SELF_TEST_OK "$T/selective.log"
else
  echo "Selective Java helper unavailable; testing full decoder fallback."
fi
"$BIN/apktool" --check-aapt2 2>&1 | tee "$T/aapt-first.log"
"$BIN/apktool" --check-aapt2 2>&1 | tee "$T/aapt-second.log"
grep -Fq 'AAPT2_LAUNCH_OK' "$T/aapt-first.log"
grep -Fq 'AAPT2_LAUNCH_OK' "$T/aapt-second.log"
test "$(grep -F 'using verified persistent AAPT2:' "$T/aapt-first.log")" = "$(grep -F 'using verified persistent AAPT2:' "$T/aapt-second.log")"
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
before="$(shasum -a 256 "$BIN/aapt2-apktool")"
"$BIN/apktool" b -p "$T/framework" -o "$T/rebuilt.apk" "$T/decoded" 2>&1 | tee "$T/rebuild.log"
grep -Fq 'AAPT2_LAUNCH_OK' "$T/rebuild.log"
test "$(grep -F 'using verified persistent AAPT2:' "$T/aapt-first.log")" = "$(grep -F 'using verified persistent AAPT2:' "$T/rebuild.log")"
test "$before" = "$(shasum -a 256 "$BIN/aapt2-apktool")"
# Verify resource-preserving decode/build keeps compiled contents byte-identical.
"$BIN/apktool" d --no-res -p "$T/framework" -o "$T/raw" "$T/input.apk"
"$BIN/apktool" --raw-build -p "$T/framework" -o "$T/raw-rebuilt.apk" "$T/raw" 2>&1 | tee "$T/raw-build.log"
grep -Fq 'raw resource build, no AAPT2' "$T/raw-build.log"
if grep -Eq 'Building resources with|using verified persistent AAPT2' "$T/raw-build.log"; then exit 1; fi
for entry in AndroidManifest.xml resources.arsc; do
  unzip -p "$T/input.apk" "$entry" > "$T/before.bin"
  unzip -p "$T/raw-rebuilt.apk" "$entry" > "$T/after.bin"
  cmp "$T/before.bin" "$T/after.bin"
done
# Regression fixture for the synthetic names that the stock SDK rejects.
mkdir -p "$T/synthetic/res/animator"
printf '%s\n' '<objectAnimator xmlns:android="http://schemas.android.com/apk/res/android" android:propertyName="alpha" android:valueFrom="0" android:valueTo="1" android:duration="100"/>' > "$T/synthetic/res/animator/"'$vkpatch_test__0.xml'
"$BIN/aapt2-apktool" compile --dir "$T/synthetic/res" --legacy -o "$T/synthetic.zip"
"$BIN/zipalign" -P 16 -f 4 "$T/rebuilt.apk" "$T/aligned.apk"
"$BIN/keytool" -genkeypair -keystore "$T/smoke.p12" -storetype PKCS12 -storepass android -keypass android -alias smoke -keyalg RSA -keysize 2048 -validity 1 -dname CN=Smoke
"$BIN/apksigner" sign --ks "$T/smoke.p12" --ks-key-alias smoke --ks-pass pass:android --key-pass pass:android --out "$T/signed.apk" "$T/aligned.apk"
"$BIN/apksigner" verify --verbose "$T/signed.apk"
"$BIN/zipalign" -c -P 16 4 "$T/signed.apk"
echo 'Offline APK toolchain smoke test passed.'
