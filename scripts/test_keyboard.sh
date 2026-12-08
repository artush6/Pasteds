#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/pastel-keyboard-tests.XXXXXX")
trap 'rm -rf "$TEST_DIR"' EXIT
swiftc -swift-version 5 -target "$(uname -m)-apple-macos26.0" \
  -module-cache-path "$TEST_DIR/ModuleCache" \
  Sources/ClipStore.swift Sources/PasteboardWatcher.swift Sources/System.swift \
  Sources/PanelController.swift Sources/BarView.swift Sources/AppSettings.swift Sources/Settings.swift Sources/Updater.swift Tests/KeyboardTests.swift \
  -o "$TEST_DIR/KeyboardTests"
"$TEST_DIR/KeyboardTests"
