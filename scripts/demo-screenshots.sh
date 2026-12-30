#!/usr/bin/env bash
# Takes the README screenshots from demo mode (a made-up person, Debug builds only) on a simulator of its own,
# "FitLog Demo", which it makes the first time. Saves light and dark screenshots to docs/screenshots/.
#
# It never touches any other simulator: every simctl command names the demo simulator's ID.
# It prints no bundle ID or team: the build log goes to build/demo-build.log, and launch output is discarded.
#
# Needs Xcode and XcodeGen (brew install xcodegen). Run from anywhere: scripts/demo-screenshots.sh
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="FitLog Demo"
DEVICE_TYPE="com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro"
OUT="docs/screenshots"
DERIVED="build/demo"
LOG="build/demo-build.log"
SCREENS="food training body progress plan recipe"
mkdir -p build "$OUT"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

[ -d FitLog.xcodeproj ] || xcodegen generate --quiet

# The demo simulator's ID and state, found by name.
device() {
    xcrun simctl list devices --json | python3 -I -c '
import json, sys
name, field = sys.argv[1], sys.argv[2]
for runtime in json.load(sys.stdin)["devices"].values():
    for d in runtime:
        if d["name"] == name and d.get("isAvailable", True):
            print(d[field])
            sys.exit()
' "$NAME" "$1"
}

UDID=$(device udid)
if [ -z "$UDID" ]; then
    RUNTIME=$(xcrun simctl list runtimes --json | python3 -I -c '
import json, sys
ios = [r for r in json.load(sys.stdin)["runtimes"] if r.get("platform") == "iOS" and r.get("isAvailable")]
ios.sort(key=lambda r: [int(p) for p in r["version"].split(".")])
print(ios[-1]["identifier"] if ios else "")
')
    [ -n "$RUNTIME" ] || { echo "No iOS simulator runtime is installed. Add one in Xcode, Settings, Components."; exit 1; }
    UDID=$(xcrun simctl create "$NAME" "$DEVICE_TYPE" "$RUNTIME")
    echo "Made the $NAME simulator."
fi

if [ "$(device state)" != "Booted" ]; then
    echo "Starting the $NAME simulator..."
    xcrun simctl boot "$UDID"
fi
xcrun simctl bootstatus "$UDID" -b > /dev/null

echo "Building the app (log in $LOG)..."
if ! xcodebuild -project FitLog.xcodeproj -scheme FitLog -configuration Debug -destination "id=$UDID" \
        -derivedDataPath "$DERIVED" build -quiet > "$LOG" 2>&1; then
    echo "Build failed, see $LOG"
    exit 1
fi
APP="$DERIVED/Build/Products/Debug-iphonesimulator/FitLog.app"
BUNDLE=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")
xcrun simctl install "$UDID" "$APP" > /dev/null 2>&1

# The first launch after an install is slow: launch once and wait, so the first screenshot isn't blank.
xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE" -FitLogDemo YES > /dev/null 2>&1
sleep 8
xcrun simctl terminate "$UDID" "$BUNDLE" > /dev/null 2>&1 || true

xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 \
    --cellularBars 4 --wifiBars 3 --dataNetwork wifi

for MODE in light dark; do
    xcrun simctl ui "$UDID" appearance "$MODE"
    for SCREEN in $SCREENS; do
        case "$SCREEN" in
            plan|recipe) ARGS=(-FitLogDemoSheet "$SCREEN"); WAIT=6 ;;
            *) ARGS=(-FitLogDemoTab "$SCREEN"); WAIT=4 ;;
        esac
        # A screen still drawing gives a nearly empty image (about 25 KB against 200 KB or more): try again,
        # waiting longer each time.
        for TRY in 1 2 3; do
            xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE" -FitLogDemo YES "${ARGS[@]}" > /dev/null 2>&1
            sleep $((WAIT * TRY))
            xcrun simctl io "$UDID" screenshot --type=png "$TMP/shot.png" > /dev/null 2>&1
            xcrun simctl terminate "$UDID" "$BUNDLE" > /dev/null 2>&1 || true
            [ "$(stat -f %z "$TMP/shot.png")" -gt 100000 ] && break
            [ "$TRY" -eq 3 ] && { echo "The $SCREEN screen stayed blank in $MODE mode. Try again."; exit 1; }
        done
        sips --resampleWidth 600 "$TMP/shot.png" --out "$OUT/$SCREEN-$MODE.png" > /dev/null
        echo "Saved $OUT/$SCREEN-$MODE.png"
    done
done

xcrun simctl ui "$UDID" appearance light
xcrun simctl status_bar "$UDID" clear
echo "Done. Look at every screenshot before committing them."
