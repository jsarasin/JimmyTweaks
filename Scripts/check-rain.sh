#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/test-support.sh"
CHECK_ROOT="$PROJECT_ROOT/build/RainCheck"
compile_test "$CHECK_ROOT/RainFeatureCheck" "${APP_SOURCES[@]}" "$PROJECT_ROOT/Tests/TestSupport.swift" "$PROJECT_ROOT/Tests/RainFeatureCheck.swift"
"$CHECK_ROOT/RainFeatureCheck" "$CHECK_ROOT"
