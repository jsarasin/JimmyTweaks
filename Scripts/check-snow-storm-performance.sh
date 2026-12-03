#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/test-support.sh"
CHECK_ROOT="$PROJECT_ROOT/build/SnowStormPerformance"
TEST_FLAGS+=(-O)
compile_test "$CHECK_ROOT/SnowStormPerformanceCheck" "${APP_SOURCES[@]}" "$PROJECT_ROOT/Tests/SnowStormPerformanceCheck.swift"
"$CHECK_ROOT/SnowStormPerformanceCheck"
