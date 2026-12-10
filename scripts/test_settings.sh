#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/pasteds-settings-tests.XXXXXX")
trap 'rm -rf "$TEST_DIR"' EXIT
swiftc -swift-version 5 -module-cache-path "$TEST_DIR/ModuleCache" \
  Sources/Core/Preferences/*.swift Tests/Preferences/AppSettingsTests.swift -o "$TEST_DIR/AppSettingsTests"
"$TEST_DIR/AppSettingsTests"
swiftc -swift-version 5 -module-cache-path "$TEST_DIR/ModuleCache" \
  Sources/Core/History/*.swift Sources/Core/Preferences/*.swift Sources/Platform/PasteboardWatcher.swift \
  Tests/Preferences/CaptureSettingsTests.swift -o "$TEST_DIR/CaptureSettingsTests"
"$TEST_DIR/CaptureSettingsTests"
