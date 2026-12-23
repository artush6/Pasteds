#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/pasteds-shelf-tests.XXXXXX")
trap 'rm -rf "$TEST_DIR"' EXIT
swiftc -swift-version 5 -target "$(uname -m)-apple-macos26.0" \
  -module-cache-path "$TEST_DIR/ModuleCache" \
  $(find Sources -name '*.swift' -not -path 'Sources/App/*' | sort) Tests/Shelf/ShelfTests.swift \
  -o "$TEST_DIR/ShelfTests"
"$TEST_DIR/ShelfTests"
