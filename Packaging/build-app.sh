#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
BIN="$(swift build -c release --show-bin-path)"
APP="$PWD/dist/BioKeyStroke.app"
mkdir -p "$APP/Contents/MacOS"
cp Packaging/Info.plist "$APP/Contents/Info.plist"
cp "$BIN/BioKeyStroke" "$APP/Contents/MacOS/BioKeyStroke"
codesign --force --options runtime --sign "${SIGNING_IDENTITY:--}" "$APP"
codesign --verify --strict --verbose=2 "$APP"
echo "$APP"
