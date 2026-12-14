#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/pasteds-transform-tests.XXXXXX")
trap 'rm -rf "$TEST_DIR"' EXIT
swiftc -swift-version 5 -module-cache-path "$TEST_DIR/ModuleCache" \
  Sources/Core/Transforms/*.swift Tests/Transforms/TextTransformTests.swift -o "$TEST_DIR/TextTransformTests"
"$TEST_DIR/TextTransformTests"
