#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/pasteds-keyboard-tests.XXXXXX")
trap 'rm -rf "$TEST_DIR"' EXIT
swiftc -swift-version 5 -target "$(uname -m)-apple-macos26.0" \
  -module-cache-path "$TEST_DIR/ModuleCache" \
  $(find Sources -name '*.swift' -not -path 'Sources/App/*' | sort) Tests/Shelf/KeyboardTests.swift \
  -o "$TEST_DIR/KeyboardTests"
"$TEST_DIR/KeyboardTests"
