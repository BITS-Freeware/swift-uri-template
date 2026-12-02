#!/bin/sh
# Runs exactly what CI runs: build, then test, then a quick benchmark.
set -e
cd "$(dirname "$0")/.."
swift build
swift test
# Quick benchmark mode: build the benchmark and run a small number of
# iterations to confirm it builds and runs. The full 100,000-iteration run
# is recorded in docs/PERF.md.
swift build --product URITemplateBenchmark
.build/debug/URITemplateBenchmark 1000
