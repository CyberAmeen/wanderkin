#!/bin/bash
# App Store screenshots from the simulator, using the demo game (DemoMode.swift). Needs a Mac with Xcode.
# Usage: Tools/screenshots.sh [path/to/Wanderkin.app] [outdir]
# The 6.9" iPhone size (1320x2868) is the one App Store Connect requires; other sizes scale from it.
set -euo pipefail
APP=${1:-build/Build/Products/Debug-iphonesimulator/Wanderkin.app}
OUT=${2:-screenshots}
BUNDLE=com.cyberameen.wanderkin
mkdir -p "$OUT"
echo "starting $(date -u +%H:%M:%S)" >> "$OUT/log.txt"
DEVICE=$(xcrun simctl list devices available | grep -E "iPhone [0-9]+ Pro Max" | tail -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
[ -n "$DEVICE" ] || { echo "No Pro Max simulator found"; xcrun simctl list devices available; exit 1; }
echo "Using simulator $DEVICE"
xcrun simctl boot "$DEVICE" 2>/dev/null || true
echo "booting" >> "$OUT/log.txt"
xcrun simctl bootstatus "$DEVICE" -b
echo "booted" >> "$OUT/log.txt"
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
if [ "${3:-}" = "polish" ]; then
  # Look-and-feel check for the polish pass: half-size JPEGs of every screen the pass touches.
  WAIT=7
  # Nothing here may hang the run: every simulator call gets a time limit, and each shot leaves a note on the run.
  limit() { # seconds, then the command: killed hard if it overruns
    local secs=$1; shift
    "$@" &
    local pid=$!
    ( sleep "$secs"; kill "$pid" 2>/dev/null; sleep 5; kill -9 "$pid" 2>/dev/null ) &
    local dog=$!
    local rc=0
    wait "$pid" || rc=$?
    kill "$dog" 2>/dev/null || true
    return $rc
  }
  LOG="$OUT/log.txt"
  T0=$(date +%s)
  note() { echo "$(( $(date +%s) - T0 ))s $*" | tee -a "$LOG"; }
  note "simulator ready"
  # A freshly booted cloud simulator is busy with its own first-run work for a while: let it settle.
  sleep 75
  note "settled"
  pshot() { # name, seconds to wait, then launch arguments
    local name=$1 wait=$2; shift 2
    note "$name: starting"
    limit 30 xcrun simctl terminate "$DEVICE" "$BUNDLE" 2>/dev/null || note "$name: terminate said $?"
    limit 60 xcrun simctl launch "$DEVICE" "$BUNDLE" -WKDemo 1 "$@" >/dev/null 2>>"$LOG" || { note "$name: LAUNCH FAILED ($?)"; return 0; }
    note "$name: launched"
    sleep "$wait"
    if [ "${DIAG:-}" = "$name" ]; then
      # What the app and the machine are doing right now (main-thread stack, busiest processes).
      top -l 1 -o cpu -n 6 -stats pid,command,cpu,mem 2>/dev/null | tail -8 >> "$LOG" || true
      limit 60 sample Wanderkin 3 -file "$OUT/sample-full.txt" >/dev/null 2>&1 || note "$name: sample said $?"
      head -c 14000 "$OUT/sample-full.txt" > "$OUT/sample.txt" 2>/dev/null || true
      note "$name: sampled"
    fi
    limit 120 xcrun simctl io "$DEVICE" screenshot "$OUT/$name.png" >/dev/null 2>&1 || { note "$name: SCREENSHOT FAILED ($?)"; return 0; }
    sips -Z 1434 -s format jpeg -s formatOptions 80 "$OUT/$name.png" --out "$OUT/$name.jpg" >/dev/null
    rm "$OUT/$name.png"
    note "$name ok"
  }
  # The cloud simulator has no graphics chip and is slow to show a fresh launch, so waits are generous.
  pshot warmup            40 -WKTab home -WKNight 1
  pshot card-cloud        14 -WKTab home -WKNight 1 -WKScreen card -WKKin 3
  pshot card-mythic       14 -WKTab home -WKNight 1 -WKScreen card -WKKin 6
  pshot home-day          14 -WKTab home -WKNight 0
  DIAG=hatch-1-egg
  pshot hatch-1-egg       10 -WKTab home -WKNight 0 -WKScreen hatch
  pshot hatch-2-auto8      8 -WKTab home -WKNight 0 -WKScreen hatch -WKHatchAuto 1
  pshot hatch-3-auto10    10 -WKTab home -WKNight 0 -WKScreen hatch -WKHatchAuto 1
  pshot hatch-4-auto12    12 -WKTab home -WKNight 0 -WKScreen hatch -WKHatchAuto 1
  pshot hatch-5-reveal    20 -WKTab home -WKNight 0 -WKScreen hatch -WKHatchAuto 1
  pshot hatch-6-mythic10  10 -WKTab home -WKNight 1 -WKScreen hatch -WKHatchAuto 1 -WKKin 6
  pshot hatch-7-mythic    22 -WKTab home -WKNight 1 -WKScreen hatch -WKHatchAuto 1 -WKKin 6
  pshot hatch-8-rare      20 -WKTab home -WKNight 1 -WKScreen hatch -WKHatchAuto 1 -WKKin 5
  # Anything the app logged as a crash or hang while we were shooting.
  ls ~/Library/Logs/DiagnosticReports/ 2>/dev/null | grep -i wanderkin | tee -a "$LOG" || true
  echo "Saved to $OUT"
  exit 0
fi
shot 01-home-day     -WKTab home  -WKNight 0
shot 02-den-day      -WKTab den   -WKNight 0
shot 03-den-night    -WKTab den   -WKNight 1 -WKFlags skyEvents
shot 04-book         -WKTab book  -WKNight 0
shot 05-trips        -WKTab trips -WKNight 0
shot 06-card         -WKTab home  -WKNight 1 -WKScreen card
shot 07-kinweb       -WKTab book  -WKNight 1 -WKFlags kinWeb -WKScreen kinweb
shot 08-home-night   -WKTab home  -WKNight 1 -WKFlags skyEvents,migration
echo "Saved to $OUT"
