#!/bin/sh
# Renders the app icon PNGs (default, dark and tinted) from the SVG sources in Design/
# into the asset catalog. Run it after changing an icon SVG, then commit the PNGs.
set -eu
cd "$(dirname "$0")/.."

if ! command -v rsvg-convert >/dev/null 2>&1; then
    echo "Needs rsvg-convert: brew install librsvg" >&2
    exit 1
fi

out=FitLog/Assets.xcassets/AppIcon.appiconset
for name in AppIcon AppIcon-dark AppIcon-tinted; do
    rsvg-convert -w 1024 -h 1024 "Design/$name.svg" -o "$out/$name.png"
done
echo "Rendered the app icon into $out"
