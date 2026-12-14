#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/pasteds-ocr-tests.XXXXXX")
trap 'rm -rf "$TEST_DIR"' EXIT
swiftc -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macos26.0" \
  -module-cache-path "$TEST_DIR/ModuleCache" \
  Sources/Platform/TextRecognizer.swift Tests/Platform/TextRecognizerTests.swift -o "$TEST_DIR/TextRecognizerTests"
"$TEST_DIR/TextRecognizerTests"
