#!/usr/bin/env bash
# Sign only the studio's release APK. Never generate or replace a missing key.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${VKPATCH_ANDROID_KEYSTORE_B64:?Missing persistent keystore}"
: "${VKPATCH_ANDROID_STORE_PASSWORD:?Missing store password}"
: "${VKPATCH_ANDROID_KEY_PASSWORD:?Missing key password}"
: "${VKPATCH_ANDROID_KEY_ALIAS:?Missing key alias}"
: "${VKPATCH_ANDROID_CERT_SHA256:?Missing pinned certificate SHA-256}"
expected="$(printf '%s' "$VKPATCH_ANDROID_CERT_SHA256" | tr '[:upper:]' '[:lower:]')"
[[ "$expected" =~ ^[0-9a-f]{64}$ ]]
umask 077
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
printf '%s' "$VKPATCH_ANDROID_KEYSTORE_B64" | base64 --decode > "$stage/studio.p12"
unset VKPATCH_ANDROID_KEYSTORE_B64
tools="$ANDROID_HOME/build-tools/36.0.0"
input=android/app/build/outputs/apk/release/app-release-unsigned.apk
test -f "$input"
"$tools/zipalign" -P 16 -f 4 "$input" "$stage/aligned.apk"
"$tools/apksigner" sign --ks "$stage/studio.p12" --ks-type PKCS12 \
  --ks-key-alias "$VKPATCH_ANDROID_KEY_ALIAS" \
  --ks-pass env:VKPATCH_ANDROID_STORE_PASSWORD --key-pass env:VKPATCH_ANDROID_KEY_PASSWORD \
  --out "$stage/signed.apk" "$stage/aligned.apk"
unset VKPATCH_ANDROID_STORE_PASSWORD VKPATCH_ANDROID_KEY_PASSWORD
"$tools/zipalign" -c -P 16 4 "$stage/signed.apk"
"$tools/apksigner" verify --verbose --print-certs "$stage/signed.apk" > "$stage/verify.txt"
actual="$(sed -n 's/^Signer #1 certificate SHA-256 digest: \([0-9a-fA-F]*\)$/\1/p' "$stage/verify.txt" | tr '[:upper:]' '[:lower:]')"
[[ "$actual" == "$expected" ]]
grep -Fxq 'Number of signers: 1' "$stage/verify.txt"
mkdir -p artifacts
cp "$stage/signed.apk" artifacts/VK-Patch-dev-android-arm64.apk
echo "Verified persistent release certificate and APK alignment."
