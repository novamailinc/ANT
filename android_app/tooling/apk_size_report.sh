#!/usr/bin/env bash
# Report APK size, embedded library share, and delta against a baseline.
# Usage: apk_size_report.sh <apk> [baseline_bytes]
set -euo pipefail

APK="${1:?usage: apk_size_report.sh <apk> [baseline_bytes]}"
BASELINE="${2:-0}"

test -f "$APK" || { echo "APK not found: $APK" >&2; exit 1; }

total=$(stat -c%s "$APK")
mb=$(awk -v b="$total" 'BEGIN { printf "%.2f", b/1048576 }')
echo "APK: $APK"
echo "Total bytes: $total"
echo "Total MB: $mb"
echo "SHA256: $(sha256sum "$APK" | awk '{print $1}')"

if command -v unzip >/dev/null 2>&1; then
  echo "Largest native libraries:"
  unzip -l "$APK" | awk '$4 ~ /^lib\/.*\.so$/ {print $1, $4}' | sort -nr | head -n 10
  embedded=$(unzip -l "$APK" | awk '$4 ~ /libgojni\.so$/ {s+=$1} END {print s+0}')
  echo "Embedded node library bytes (libgojni.so): $embedded"
  if [ "$embedded" -eq 0 ]; then
    echo "WARNING: no embedded node library found in this APK" >&2
  fi
else
  echo "unzip missing, native library breakdown skipped" >&2
fi

if [ "$BASELINE" -gt 0 ]; then
  delta=$((total - BASELINE))
  echo "Baseline bytes: $BASELINE"
  echo "Delta bytes: $delta"
  limit=$((10 * 1048576))
  if [ "$delta" -gt "$limit" ]; then
    echo "FAIL: APK grew by more than 10 MB against baseline. Review before release." >&2
    exit 2
  fi
fi
