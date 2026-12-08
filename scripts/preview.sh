#!/bin/bash
# Opens a separate app with disposable sample history. Pass --empty for the empty state.
set -euo pipefail
cd "$(dirname "$0")/.."
PREVIEW_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/pastel-preview.XXXXXX")
PREVIEW_APP="$PREVIEW_ROOT/Pasteds Preview.app"
mkdir -p "$PREVIEW_APP/Contents/MacOS" "$PREVIEW_APP/Contents/Resources"
swiftc -O -swift-version 5 -parse-as-library \
  -module-cache-path "$PREVIEW_ROOT/ModuleCache" \
  -target "$(uname -m)-apple-macos26.0" \
  Sources/ClipStore.swift Sources/PasteboardWatcher.swift Sources/System.swift \
  Sources/PanelController.swift Sources/BarView.swift Sources/AppSettings.swift Sources/Settings.swift Sources/Updater.swift Tests/PreviewMain.swift \
  -o "$PREVIEW_APP/Contents/MacOS/PastelPreview"
cp Resources/AppIcon.png Resources/AppMark.png "$PREVIEW_APP/Contents/Resources/"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
cat > "$PREVIEW_APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Pasteds Preview</string>
<key>CFBundleIdentifier</key><string>app.pastel.preview</string>
<key>CFBundleExecutable</key><string>PastelPreview</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$PREVIEW_APP" >/dev/null 2>&1
open -n "$PREVIEW_APP" --args "$@"
echo "$PREVIEW_APP"
