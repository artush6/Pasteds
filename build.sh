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
  # Let the previous process exit before replacing its bundle.
  for attempt in {1..30}; do
    if ! pgrep -x Pastel >/dev/null; then break; fi
    sleep 0.1
  done
  if pgrep -x Pastel >/dev/null; then
    echo "Pastel is still closing. Please quit it and run the installer again." >&2
    exit 1
  fi
  rm -rf /Applications/Pastel.app
  cp -R "$APP" /Applications/
  # A fresh instance avoids Launch Services trying to reopen the exited PID.
  open -n /Applications/Pastel.app
  echo "Installed to /Applications and launched"
fi
