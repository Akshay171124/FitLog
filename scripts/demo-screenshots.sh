#!/usr/bin/env bash
# Takes the README screenshots from demo mode (a made-up person, Debug builds only) on a simulator of its own,
# "FitLog Demo", which it makes the first time. Saves light and dark screenshots to docs/screenshots/.
#
# It never touches any other simulator: every simctl command names the demo simulator's ID.
# It prints no bundle ID or team: the build log goes to build/demo-build.log, and launch output is discarded.
# The new screenshots replace the old ones only when all 12 were taken, and a failed run still puts the
# simulator back to light mode and its own status bar. A simulator it started, it shuts down again.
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
UDID=""
STYLED=no
STARTED=no
fail() { echo "$1" >&2; exit 1; }
cleanup() {
    if [ "$STYLED" = yes ]; then
        xcrun simctl ui "$UDID" appearance light > /dev/null 2>&1 || true
        xcrun simctl status_bar "$UDID" clear > /dev/null 2>&1 || true
    fi
    if [ "$STARTED" = yes ]; then
        xcrun simctl shutdown "$UDID" > /dev/null 2>&1 || true
    fi
    rm -rf "$TMP"
}
trap cleanup EXIT

# The project is made fresh each time, so it holds every file the build needs.
command -v xcodegen > /dev/null || fail "This needs XcodeGen: brew install xcodegen"
xcodegen generate --quiet

# A field of the first available simulator whose KEY is VALUE: device KEY VALUE FIELD.
device() {
    xcrun simctl list devices --json | python3 -I -c '
import json, sys
key, value, field = sys.argv[1:4]
for runtime in json.load(sys.stdin)["devices"].values():
    for d in runtime:
        if d.get(key) == value and d.get("isAvailable", True):
            print(d[field])
            sys.exit()
' "$1" "$2" "$3"
}

UDID=$(device name "$NAME" udid)
if [ -z "$UDID" ]; then
    RUNTIME=$(xcrun simctl list runtimes --json | python3 -I -c '
import json, sys
ios = [r for r in json.load(sys.stdin)["runtimes"] if r.get("platform") == "iOS" and r.get("isAvailable")]
ios.sort(key=lambda r: [int(p) for p in r["version"].split(".")])
print(ios[-1]["identifier"] if ios else "")
')
    [ -n "$RUNTIME" ] || { echo "No iOS simulator runtime is installed. Add one in Xcode, Settings, Components."; exit 1; }
    UDID=$(xcrun simctl create "$NAME" "$DEVICE_TYPE" "$RUNTIME" 2> /dev/null) \
        || fail "Couldn't make the $NAME simulator. It needs Xcode's iPhone 18 Pro simulator."
    echo "Made the $NAME simulator."
fi

if [ "$(device udid "$UDID" state)" != "Booted" ]; then
    echo "Starting the $NAME simulator..."
    STARTED=yes
fi
xcrun simctl bootstatus "$UDID" -b > /dev/null || fail "Couldn't start the $NAME simulator."

echo "Building the app (log in $LOG)..."
if ! xcodebuild -project FitLog.xcodeproj -scheme FitLog -configuration Debug -destination "id=$UDID" \
        -derivedDataPath "$DERIVED" build -quiet > "$LOG" 2>&1; then
    echo "Build failed, see $LOG"
    exit 1
fi
APP="$DERIVED/Build/Products/Debug-iphonesimulator/FitLog.app"
BUNDLE=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")
xcrun simctl install "$UDID" "$APP" > /dev/null 2>&1 || fail "Couldn't install the app on the $NAME simulator."

# The first launch after an install is slow: launch once and wait, so the first screenshot isn't blank.
xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE" -FitLogDemo YES > /dev/null 2>&1 \
    || fail "Couldn't open the app on the $NAME simulator."
sleep 8
xcrun simctl terminate "$UDID" "$BUNDLE" > /dev/null 2>&1 || true

STYLED=yes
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
            xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE" -FitLogDemo YES "${ARGS[@]}" > /dev/null 2>&1 \
                || fail "Couldn't open the $SCREEN screen in $MODE mode."
            sleep $((WAIT * TRY))
            xcrun simctl io "$UDID" screenshot --type=png "$TMP/shot.png" > /dev/null 2>&1 \
                || fail "Couldn't take the $SCREEN screenshot in $MODE mode."
            xcrun simctl terminate "$UDID" "$BUNDLE" > /dev/null 2>&1 || true
            [ "$(stat -f %z "$TMP/shot.png")" -gt 100000 ] && break
            [ "$TRY" -eq 3 ] && fail "The $SCREEN screen stayed blank in $MODE mode. Try again."
        done
        sips --resampleWidth 600 "$TMP/shot.png" --out "$TMP/$SCREEN-$MODE.png" > /dev/null \
            || fail "Couldn't resize the $SCREEN screenshot in $MODE mode."
        echo "Took the $SCREEN screen in $MODE mode."
    done
done

for MODE in light dark; do
    for SCREEN in $SCREENS; do
        mv "$TMP/$SCREEN-$MODE.png" "$OUT/$SCREEN-$MODE.png"
    done
done
echo "Saved 12 screenshots to $OUT. Look at every one before committing them."
