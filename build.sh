#!/bin/bash
# Builds build/Pastel.app.   ./build.sh install  → also copies it to /Applications and launches it.
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Pastel.app
[ -f Resources/AppIcon.icns ] || ./scripts/make_icon.sh
BUILD_CACHE=$(mktemp -d "${TMPDIR:-/tmp}/pastel-build.XXXXXX")
trap 'rm -rf "$BUILD_CACHE"' EXIT

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -swift-version 5 \
  -module-cache-path "$BUILD_CACHE/ModuleCache" \
  -target "$(uname -m)-apple-macos26.0" \
  Sources/*.swift \
  -o "$APP/Contents/MacOS/Pastel"

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Resources/MenuBarIcon.pdf "$APP/Contents/Resources/MenuBarIcon.pdf"
cp LICENSE "$APP/Contents/Resources/LICENSE"
codesign --force --sign - "$APP" >/dev/null 2>&1
echo "Built $APP"

if [ "${1:-}" = "install" ]; then
  pkill -x Pastel 2>/dev/null || true
  rm -rf /Applications/Pastel.app
  cp -R "$APP" /Applications/
  open /Applications/Pastel.app
  echo "Installed to /Applications and launched"
fi
