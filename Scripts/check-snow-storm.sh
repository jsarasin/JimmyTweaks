#!/bin/bash
set -euo pipefail
if [[ "${1:-}" == --christmas ]]; then exec bash "$(dirname "${BASH_SOURCE[0]}")/test.sh" christmas; fi
source "$(dirname "${BASH_SOURCE[0]}")/test-support.sh"
case "${1:-}" in
    ''|--fireplace-mask) ;;
    *) echo "Usage: Scripts/check-snow-storm.sh [--christmas|--fireplace-mask]" >&2; exit 2 ;;
esac
CHECK_ROOT="$PROJECT_ROOT/build/SnowStormCheck"
compile_test "$CHECK_ROOT/SnowStormFeatureCheck" "${APP_SOURCES[@]}" "$PROJECT_ROOT/Tests/TestSupport.swift" "$PROJECT_ROOT/Tests/SnowStormFeatureCheck.swift"
if [[ $# == 0 ]]; then
    "$CHECK_ROOT/SnowStormFeatureCheck" "$CHECK_ROOT"
else
    "$CHECK_ROOT/SnowStormFeatureCheck" --fireplace-mask
fi
