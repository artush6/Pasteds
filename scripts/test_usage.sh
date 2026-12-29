#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/pasteds-usage-tests.XXXXXX")
trap 'rm -rf "$TEST_DIR"' EXIT
swiftc -swift-version 5 -target "$(uname -m)-apple-macos26.0" -module-cache-path "$TEST_DIR/ModuleCache" Sources/Core/Usage/*.swift Sources/Core/Preferences/PreferenceKeys.swift Tests/Usage/UsageTests.swift -o "$TEST_DIR/UsageTests"
"$TEST_DIR/UsageTests"
