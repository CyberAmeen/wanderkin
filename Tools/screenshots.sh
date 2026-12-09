#!/bin/bash
# App Store screenshots from the simulator, using the demo game (DemoMode.swift). Needs a Mac with Xcode.
# Usage: Tools/screenshots.sh [path/to/Wanderkin.app] [outdir]
# The 6.9" iPhone size (1320x2868) is the one App Store Connect requires; other sizes scale from it.
set -euo pipefail
APP=${1:-build/Build/Products/Debug-iphonesimulator/Wanderkin.app}
OUT=${2:-screenshots}
BUNDLE=com.cyberameen.wanderkin
mkdir -p "$OUT"
DEVICE=$(xcrun simctl list devices available | grep -E "iPhone [0-9]+ Pro Max" | tail -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$DEVICE" ] || { echo "No Pro Max simulator found"; xcrun simctl list devices available; exit 1; }
echo "Using simulator $DEVICE"
xcrun simctl boot "$DEVICE" 2>/dev/null || true
xcrun simctl bootstatus "$DEVICE" -b
xcrun simctl status_bar "$DEVICE" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
xcrun simctl install "$DEVICE" "$APP"
xcrun simctl privacy "$DEVICE" grant motion "$BUNDLE" 2>/dev/null || true

shot() { # name, then launch arguments
  local name=$1; shift
  xcrun simctl terminate "$DEVICE" "$BUNDLE" 2>/dev/null || true
  xcrun simctl launch "$DEVICE" "$BUNDLE" -WKDemo 1 "$@" >/dev/null
  sleep 9   # fonts, art and the den scene settle
  xcrun simctl io "$DEVICE" screenshot "$OUT/$name.png"
  echo "  $name"
}
shot 01-home-day     -WKTab home  -WKNight 0
shot 02-den-day      -WKTab den   -WKNight 0
shot 03-den-night    -WKTab den   -WKNight 1 -WKFlags skyEvents
shot 04-book         -WKTab book  -WKNight 0
shot 05-trips        -WKTab trips -WKNight 0
shot 06-card         -WKTab home  -WKNight 1 -WKScreen card
shot 07-kinweb       -WKTab book  -WKNight 1 -WKFlags kinWeb -WKScreen kinweb
shot 08-home-night   -WKTab home  -WKNight 1 -WKFlags skyEvents,migration
echo "Saved to $OUT"
