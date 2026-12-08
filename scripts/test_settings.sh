#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/pastel-settings-tests.XXXXXX")
trap 'rm -rf "$TEST_DIR"' EXIT
swiftc -swift-version 5 -module-cache-path "$TEST_DIR/ModuleCache" \
  Sources/AppSettings.swift Tests/AppSettingsTests.swift -o "$TEST_DIR/AppSettingsTests"
"$TEST_DIR/AppSettingsTests"
swiftc -swift-version 5 -module-cache-path "$TEST_DIR/ModuleCache" \
  Sources/ClipStore.swift Sources/AppSettings.swift Sources/PasteboardWatcher.swift \
  Tests/CaptureSettingsTests.swift -o "$TEST_DIR/CaptureSettingsTests"
"$TEST_DIR/CaptureSettingsTests"
