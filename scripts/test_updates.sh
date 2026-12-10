#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/pasteds-update-tests.XXXXXX")
trap 'rm -rf "$TEST_DIR"' EXIT
swiftc -swift-version 5 -module-cache-path "$TEST_DIR/ModuleCache" Sources/Core/Updates/*.swift Sources/Core/Preferences/PreferenceKeys.swift Tests/Updates/UpdateTests.swift -o "$TEST_DIR/UpdateTests"
"$TEST_DIR/UpdateTests"
