#!/bin/bash
# Builds build/Pasteds.app.   ./build.sh install  → also copies it to /Applications and launches it.
# ARCHS="arm64 x86_64" ./build.sh builds a universal app (scripts/release.sh does this).
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Pasteds.app
[ -f Resources/AppIcon.icns ] || ./scripts/make_icon.sh
BUILD_CACHE=$(mktemp -d "${TMPDIR:-/tmp}/pasteds-build.XXXXXX")
trap 'rm -rf "$BUILD_CACHE"' EXIT

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

ARCHS="${ARCHS:-$(uname -m)}"
SLICES=()
for arch in $ARCHS; do
  swiftc -O -swift-version 5 \
    -module-cache-path "$BUILD_CACHE/ModuleCache-$arch" \
    -target "$arch-apple-macos26.0" \
    $(find Sources -name '*.swift' | sort) \
    -o "$BUILD_CACHE/Pasteds-$arch"
  SLICES+=("$BUILD_CACHE/Pasteds-$arch")
done
lipo -create "${SLICES[@]}" -output "$APP/Contents/MacOS/Pasteds"

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Resources/MenuBarIcon.pdf "$APP/Contents/Resources/MenuBarIcon.pdf"
cp Resources/AppMark.png "$APP/Contents/Resources/AppMark.png"
cp LICENSE "$APP/Contents/Resources/LICENSE"
codesign --force --sign - "$APP" >/dev/null 2>&1
echo "Built $APP"

if [ "${1:-}" = "install" ]; then
  # Quit the running copy, including one installed under the app's former name, Pastel.
  pkill -x Pasteds 2>/dev/null || true
  pkill -x Pastel 2>/dev/null || true
  # Let the previous process exit before replacing its bundle.
  for attempt in {1..30}; do
    if ! pgrep -x Pasteds >/dev/null && ! pgrep -x Pastel >/dev/null; then break; fi
    sleep 0.1
  done
  if pgrep -x Pasteds >/dev/null; then
    echo "Pasteds is still closing. Please quit it and run the installer again." >&2
    exit 1
  fi
  rm -rf /Applications/Pasteds.app /Applications/Pastel.app
  cp -R "$APP" /Applications/
  # A fresh instance avoids Launch Services trying to reopen the exited PID.
  open -n /Applications/Pasteds.app
  echo "Installed to /Applications and launched"
fi
