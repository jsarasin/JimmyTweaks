#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/test-support.sh"
case "${1:-}" in
    ''|--build-only|--ordinary|--crystal) ;;
    *) echo "Usage: Scripts/check-effects.sh [--build-only|--ordinary|--crystal]" >&2; exit 2 ;;
esac
CHECK_ROOT="$PROJECT_ROOT/build/EffectsCheck"
compile_test "$CHECK_ROOT/EffectsFeatureCheck" "${APP_SOURCES[@]}" "$PROJECT_ROOT/Tests/TestSupport.swift" "$PROJECT_ROOT/Tests/EffectsFeatureCheck.swift"
if [[ "${1:-}" == --build-only ]]; then exit 0; fi
if [[ $# == 0 ]]; then
    "$CHECK_ROOT/EffectsFeatureCheck" "$CHECK_ROOT"
else
    "$CHECK_ROOT/EffectsFeatureCheck" "$1" "$CHECK_ROOT"
fi
