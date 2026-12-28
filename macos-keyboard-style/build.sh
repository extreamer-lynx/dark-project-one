#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

output="build/Dark Project RGB.app"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
app="$stage/Dark Project RGB.app"

mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/Info.plist"
xcrun clang -arch arm64 -arch x86_64 -mmacosx-version-min=12.0 \
    -fobjc-arc -O2 -Wall -Wextra -Wno-unused-parameter \
    -framework Cocoa -framework IOKit -framework QuartzCore -framework UniformTypeIdentifiers \
    Sources/main.m Sources/DarkProjectEffects.m Sources/DarkProjectUSB.m Sources/DarkProjectFirmware.m \
    Sources/DarkProjectProfileEditor.m \
    -o "$app/Contents/MacOS/DarkProjectRGB"
codesign --force --sign - "$app"
mkdir -p build
ditto "$app" "$output"
codesign --verify --strict "$output"
printf '%s\n' "$PWD/$output"
