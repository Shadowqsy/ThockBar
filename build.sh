#!/usr/bin/env bash
# Builds ThockBar.app (ad-hoc signed) and installs it to /Applications.
# Usage: ./build.sh            build + install
#        ./build.sh --no-install
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/ThockBar"

APP=build/ThockBar.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ThockBar"
strip -x "$APP/Contents/MacOS/ThockBar"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/Packs "$APP/Contents/Resources/Packs"
cp LICENSE-SOUNDS.md "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Built $APP ($(du -sh "$APP" | cut -f1))"

if [[ "${1:-}" != "--no-install" ]]; then
  pkill -x ThockBar 2>/dev/null || true
  rm -rf /Applications/ThockBar.app
  cp -R "$APP" /Applications/
  echo "Installed to /Applications/ThockBar.app"
fi
