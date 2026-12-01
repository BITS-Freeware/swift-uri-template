#!/bin/sh
# Runs exactly what CI runs: build, then test.
set -e
cd "$(dirname "$0")/.."
swift build
swift test
