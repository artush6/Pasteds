#!/bin/bash
# Builds a universal Pasteds.app and wraps it in a drag-to-install disk image: build/Pasteds.dmg.
#
#   ./scripts/release.sh            build the DMG
#   ./scripts/release.sh --publish  also tag v<version> and upload the DMG as the latest GitHub release
#
# Optional, for a download that opens without Gatekeeper's warning (needs a paid Apple Developer account):
#   PASTEL_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
#   PASTEL_NOTARY_PROFILE=<profile saved with `xcrun notarytool store-credentials`>
set -euo pipefail
cd "$(dirname "$0")/.."

PUBLISH=false
[ "${1:-}" = "--publish" ] && PUBLISH=true
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
APP=build/Pasteds.app
DMG=build/Pasteds.dmg
WORK=$(mktemp -d "${TMPDIR:-/tmp}/pasteds-release.XXXXXX")
MOUNT=""
cleanup() {
  [ -n "$MOUNT" ] && hdiutil detach "$MOUNT" -quiet -force 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT

if $PUBLISH; then
  command -v gh >/dev/null || { echo "Publishing needs the GitHub CLI (gh)." >&2; exit 1; }
  if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
    echo "Commit your changes first: the release is built from what is on main." >&2; exit 1
  fi
  git fetch --quiet origin main
  if [ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]; then
    echo "Push main first. Installed copies look at main to learn about version $VERSION." >&2; exit 1
  fi
  if gh release view "v$VERSION" >/dev/null 2>&1; then
    echo "v$VERSION is already released. Raise CFBundleShortVersionString in Resources/Info.plist." >&2; exit 1
  fi
fi

echo "› Building Pasteds $VERSION (Apple silicon + Intel)"
ARCHS="arm64 x86_64" ./build.sh >/dev/null

if [ -n "${PASTEL_SIGN_IDENTITY:-}" ]; then
  echo "› Signing with $PASTEL_SIGN_IDENTITY"
  codesign --force --options runtime --timestamp --sign "$PASTEL_SIGN_IDENTITY" "$APP"
fi
codesign --verify --strict "$APP"

echo "› Drawing the installer window"
mkdir -p "$WORK/stage/.background" "$WORK/art"
SWIFT_MODULECACHE_PATH="$WORK/swift-cache" CLANG_MODULE_CACHE_PATH="$WORK/clang-cache" \
  swift scripts/DMGBackground.swift "$WORK/art" >/dev/null
tiffutil -cathidpicheck "$WORK/art/background.png" "$WORK/art/background@2x.png" \
  -out "$WORK/stage/.background/background.tiff" 2>/dev/null
cp -R "$APP" "$WORK/stage/"
ln -s /Applications "$WORK/stage/Applications"

echo "› Laying out the disk image"
hdiutil create -quiet -srcfolder "$WORK/stage" -volname "Pasteds" -fs HFS+ \
  -format UDRW -size 64m "$WORK/rw.dmg"
MOUNT=$(hdiutil attach -readwrite -noverify -noautoopen "$WORK/rw.dmg" 2>/dev/null | awk -F'\t' '/\/Volumes\// { print $NF; exit }')
DISK_NAME=$(basename "$MOUNT")
# Invisible to Finder, and parked outside the window below for people who show hidden files.
SetFile -a V "$MOUNT/.background"

# Finder stores this layout in the volume's .DS_Store. Positions match scripts/DMGBackground.swift.
# The first run asks for permission to control Finder (System Settings → Privacy & Security → Automation).
if ! osascript <<APPLESCRIPT
tell application "Finder"
  tell disk "$DISK_NAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set pathbar visible of container window to false
    -- 640 × 420 of content under a 32-point title bar.
    set the bounds of container window to {200, 120, 840, 572}
    set options to the icon view options of container window
    set arrangement of options to not arranged
    set icon size of options to 112
    set text size of options to 13
    set label position of options to bottom
    set shows item info of options to false
    set background picture of options to file ".background:background.tiff"
    -- Finder nudges icons placed before the new icon size settles, so place them twice and check.
    repeat 2 times
      set position of item "Pasteds.app" of container window to {176, 214}
      set position of item "Applications" of container window to {464, 214}
      repeat with leftover in {".background", ".fseventsd", ".Trashes"}
        if exists item leftover of container window then set position of item leftover of container window to {1200, 900}
      end repeat
      update without registering applications
      delay 1
    end repeat
    if (position of item "Pasteds.app" of container window as list) is not {176, 214} then error "Pasteds.app landed at " & (position of item "Pasteds.app" of container window as text)
    close
  end tell
end tell
APPLESCRIPT
then
  echo "Finder didn’t arrange the window (see above). If it was refused, allow this terminal to control Finder in" >&2
  echo "System Settings → Privacy & Security → Automation, then run the script again." >&2
  exit 1
fi

sync
rm -rf "$MOUNT/.fseventsd" "$MOUNT/.Trashes"
hdiutil detach "$MOUNT" -quiet
MOUNT=""

echo "› Compressing"
rm -f "$DMG"
hdiutil convert -quiet "$WORK/rw.dmg" -format ULFO -o "$DMG"

if [ -n "${PASTEL_SIGN_IDENTITY:-}" ]; then
  codesign --force --timestamp --sign "$PASTEL_SIGN_IDENTITY" "$DMG"
  if [ -n "${PASTEL_NOTARY_PROFILE:-}" ]; then
    echo "› Notarizing (this takes a few minutes)"
    xcrun notarytool submit "$DMG" --keychain-profile "$PASTEL_NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG"
  fi
fi
hdiutil verify -quiet "$DMG"
echo "Built $DMG ($(du -h "$DMG" | cut -f1 | xargs), version $VERSION)"

if $PUBLISH; then
  echo "› Publishing v$VERSION"
  gh release create "v$VERSION" "$DMG" --target "$(git rev-parse HEAD)" \
    --title "Pasteds $VERSION" --generate-notes --latest
  echo "Released: https://github.com/artush6/Pasteds/releases/tag/v$VERSION"
fi
