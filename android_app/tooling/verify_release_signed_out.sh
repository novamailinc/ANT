#!/usr/bin/env bash
# Verify a GitHub release is truly public, with no token and no login.
# Usage: verify_release_signed_out.sh <owner/repo> <tag> <asset_name>
# Example: verify_release_signed_out.sh novamailinc/ANT v1.3.0 ANT-Android-v1.3.0-arm64.apk
set -euo pipefail

REPO="${1:?usage: verify_release_signed_out.sh <owner/repo> <tag> <asset_name>}"
TAG="${2:?missing tag}"
ASSET="${3:?missing asset name}"

# Deliberately no Authorization header anywhere in this script.
api="https://api.github.com/repos/${REPO}/releases/tags/${TAG}"
echo "Checking public release metadata: $api"
meta=$(curl -fsSL -H "Accept: application/vnd.github+json" "$api") || {
  echo "FAIL: release not visible signed out (404 or network error)" >&2
  exit 1
}

draft=$(printf '%s' "$meta" | grep -o '"draft": *[a-z]*' | head -n 1 | grep -o '[a-z]*$')
echo "Draft flag: $draft"
[ "$draft" = "false" ] || { echo "FAIL: release is still a draft" >&2; exit 1; }

url="https://github.com/${REPO}/releases/download/${TAG}/${ASSET}"
echo "Downloading asset signed out: $url"
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
code=$(curl -sSL -o "$tmp" -w '%{http_code}' "$url")
echo "HTTP status: $code"
[ "$code" = "200" ] || { echo "FAIL: asset download returned $code signed out" >&2; exit 1; }

# A login redirect returns HTML, not an APK. APK files are zip archives.
magic=$(head -c 2 "$tmp")
[ "$magic" = "PK" ] || { echo "FAIL: downloaded file is not an APK (likely a login page)" >&2; exit 1; }

echo "Downloaded bytes: $(stat -c%s "$tmp")"
echo "SHA256: $(sha256sum "$tmp" | awk '{print $1}')"
echo "Compare this hash against the published SHA256SUMS.txt before announcing."
echo "PASS: release and asset are public signed out."
