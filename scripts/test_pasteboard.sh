#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/pasteds-pasteboard-tests.XXXXXX")
trap 'rm -rf "$TEST_DIR"' EXIT
swiftc -swift-version 5 -target "$(uname -m)-apple-macos26.0" \
  -module-cache-path "$TEST_DIR/ModuleCache" \
  Sources/Core/*/*.swift Sources/Platform/*.swift Tests/Platform/PasteboardTests.swift \
  -o "$TEST_DIR/PasteboardTests"
"$TEST_DIR/PasteboardTests"
