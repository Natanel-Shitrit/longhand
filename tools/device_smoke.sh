#!/usr/bin/env bash
# Automated on-device install, launch, screenshot capture, UI hierarchy dump & crash check for Longhand.
# Usage:
#   ANDROID_ADB_SERVER_PORT=15037 tools/device_smoke.sh [--user 10] [--apk path/to/app.apk] [--out /tmp/longhand-smoke]
set -euo pipefail

ADB="${ADB:-/home/agent/Android/Sdk/platform-tools/adb}"
USER_ID="10"
APK="app/build/outputs/apk/release/app-release.apk"
OUT_DIR="/tmp/longhand-smoke"
PKG="io.github.christiantwu.longhand"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --user) USER_ID="$2"; shift 2 ;;
    --apk) APK="$2"; shift 2 ;;
    --out) OUT_DIR="$2"; shift 2 ;;
    *) echo "Unknown arg: $1" >&2; exit 2 ;;
  esac
done

mkdir -p "$OUT_DIR"

if ! "$ADB" devices | awk 'NR>1 && $2=="device" {found=1} END {exit !found}'; then
  echo "No ADB device connected (ANDROID_ADB_SERVER_PORT=${ANDROID_ADB_SERVER_PORT:-5037})." >&2
  exit 1
fi

echo "==> Installing $APK for user $USER_ID..."
"$ADB" install -r --user "$USER_ID" "$APK"

echo "==> Clearing crash logcat & launching $PKG..."
"$ADB" logcat -b crash -c || true
"$ADB" shell am force-stop --user "$USER_ID" "$PKG"
"$ADB" shell am start --user "$USER_ID" -n "$PKG/.ui.MainActivity"
sleep 3

echo "==> Capturing screenshot & UI hierarchy..."
"$ADB" exec-out screencap -p > "$OUT_DIR/screen_launch.png"
"$ADB" shell uiautomator dump /sdcard/longhand_ui.xml >/dev/null 2>&1 || true
"$ADB" exec-out cat /sdcard/longhand_ui.xml > "$OUT_DIR/ui_launch.xml" 2>/dev/null || true
"$ADB" shell rm -f /sdcard/longhand_ui.xml >/dev/null 2>&1 || true

echo "==> Checking crash buffer..."
CRASHES="$("$ADB" logcat -d -b crash | grep -A 30 "$PKG" || true)"
if [[ -n "$CRASHES" ]]; then
  echo "CRASH DETECTED:" >&2
  echo "$CRASHES" >&2
  exit 1
fi

echo "==> OK! Artifacts written to $OUT_DIR:"
ls -lh "$OUT_DIR"
