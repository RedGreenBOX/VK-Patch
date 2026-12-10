#!/usr/bin/env bash
# First-time setup only. Run locally, never in CI or with bash -x.
set -euo pipefail
set +x
umask 077
repo=RedGreenBOX/VK-Patch
for cmd in gh keytool openssl base64; do command -v "$cmd" >/dev/null || { echo "Missing: $cmd" >&2; exit 1; }; done
gh auth status
secret_names="$(gh secret list --repo "$repo" --json name --jq '.[].name')"
variable_names="$(gh variable list --repo "$repo" --json name --jq '.[].name')"
if printf '%s\n%s\n' "$secret_names" "$variable_names" | grep -Eq '^VKPATCH_ANDROID_(KEYSTORE_B64|STORE_PASSWORD|KEY_PASSWORD|KEY_ALIAS|CERT_SHA256|AUTO_PUBLISH)$'; then
  echo "Android signing configuration already exists. Refusing to overwrite it." >&2
  exit 1
fi
backup="$HOME/.vkpatch-android-release-key"
if [[ -e "$backup" || -L "$backup" ]]; then echo "Backup path already exists: $backup" >&2; exit 1; fi
echo "This creates a persistent Android studio signing key and configures $repo."
echo "Keep the local backup offline and do not share its contents."
read -r -p "Type CREATE to continue: " confirmation
[[ "$confirmation" == CREATE ]] || exit 1
mkdir -m 700 "$backup"
password="$(openssl rand -hex 32)"
printf '%s\n' "$password" > "$backup/password.txt"
export VKPATCH_SETUP_PASSWORD="$password"
trap 'unset VKPATCH_SETUP_PASSWORD password' EXIT
keytool -genkeypair -keystore "$backup/studio.p12" -storetype PKCS12 \
  -storepass:env VKPATCH_SETUP_PASSWORD -keypass:env VKPATCH_SETUP_PASSWORD \
  -alias vkpatch-studio -keyalg RSA -keysize 3072 -validity 10000 -dname "CN=VK Patch Studio Android Development"
keytool -exportcert -keystore "$backup/studio.p12" -storepass:env VKPATCH_SETUP_PASSWORD \
  -alias vkpatch-studio -file "$backup/certificate.der"
fingerprint="$(openssl dgst -sha256 -r "$backup/certificate.der" | awk '{print $1}')"
[[ "$fingerprint" =~ ^[0-9a-f]{64}$ ]]
printf '%s\n' "$fingerprint" > "$backup/certificate.sha256"
echo "Local backup saved at $backup. Do not delete it if configuration fails."
base64 < "$backup/studio.p12" | tr -d '\r\n' | gh secret set VKPATCH_ANDROID_KEYSTORE_B64 --repo "$repo"
printf '%s' "$password" | gh secret set VKPATCH_ANDROID_STORE_PASSWORD --repo "$repo"
printf '%s' "$password" | gh secret set VKPATCH_ANDROID_KEY_PASSWORD --repo "$repo"
gh variable set VKPATCH_ANDROID_KEY_ALIAS --repo "$repo" --body vkpatch-studio
gh variable set VKPATCH_ANDROID_CERT_SHA256 --repo "$repo" --body "$fingerprint"
gh variable set VKPATCH_ANDROID_AUTO_PUBLISH --repo "$repo" --body true
echo "Configured. Certificate SHA-256: $fingerprint"
echo "To build and publish immediately:"
echo "gh workflow run android-dev.yml --repo $repo --ref main -f publish=true"
