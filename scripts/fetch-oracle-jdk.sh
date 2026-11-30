#!/bin/bash
set -euo pipefail
# Download the official macOS ARM64 archive. Version is verified independently
# from the moving latest URL; a newer release must not silently change a build.
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
DEST="${1:?Usage: fetch-oracle-jdk.sh destination-directory}"
[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]]
mkdir -p "$DEST"
DEST="$(cd "$DEST" && pwd -P)"
test ! -e "$DEST/oracle-jdk.jdk"
WORK="$(mktemp -d "$DEST/.download.XXXXXXXX")"
trap 'rm -rf "$WORK"' EXIT
URL=https://download.oracle.com/java/27/latest/jdk-27_macos-aarch64_bin.tar.gz
CURL=(curl --fail --location --silent --show-error --retry 3 --connect-timeout 20 --proto '=https' --tlsv1.2)
DIGEST="$("${CURL[@]}" "$URL.sha256" | tr -d '[:space:]')"
[[ "$DIGEST" =~ ^[[:xdigit:]]{64}$ ]] || { echo "Invalid Oracle SHA-256" >&2; exit 1; }
"${CURL[@]}" -o "$WORK/jdk.tar.gz" "$URL"
printf '%s  %s\n' "$DIGEST" "$WORK/jdk.tar.gz" | shasum -a 256 -c - >&2
tar -xzf "$WORK/jdk.tar.gz" -C "$WORK"
shopt -s nullglob
homes=("$WORK"/jdk-*.jdk/Contents/Home)
[[ ${#homes[@]} -eq 1 ]]
bash "$SCRIPT_DIR/check-oracle-jdk.sh" "${homes[0]}"
mv "${homes[0]%/Contents/Home}" "$DEST/oracle-jdk.jdk"
printf '%s\n' "$DIGEST" > "$DEST/oracle-jdk.sha256"
printf '%s\n' "$DEST/oracle-jdk.jdk/Contents/Home"
