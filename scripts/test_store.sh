#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/pasteds-store-tests.XXXXXX")
trap 'rm -rf "$TEST_DIR"' EXIT
swiftc -swift-version 5 -module-cache-path "$TEST_DIR/ModuleCache" Sources/Core/History/*.swift Tests/History/ClipStoreTests.swift -o "$TEST_DIR/ClipStoreTests"
"$TEST_DIR/ClipStoreTests"
