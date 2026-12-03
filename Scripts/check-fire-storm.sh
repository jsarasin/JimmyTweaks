#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/test-support.sh"
CHECK_ROOT="$PROJECT_ROOT/build/FireStormCheck"
compile_test "$CHECK_ROOT/FireStormFeatureCheck" "${APP_SOURCES[@]}" "$PROJECT_ROOT/Tests/TestSupport.swift" "$PROJECT_ROOT/Tests/FireStormFeatureCheck.swift"
"$CHECK_ROOT/FireStormFeatureCheck" "$CHECK_ROOT"
