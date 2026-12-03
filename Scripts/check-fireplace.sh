#!/bin/bash
set -euo pipefail
if [[ "${1:-}" == --headless ]]; then exec bash "$(dirname "${BASH_SOURCE[0]}")/test.sh" fireplace; fi
source "$(dirname "${BASH_SOURCE[0]}")/test-support.sh"
case "${1:-}" in
    ''|--layering|--performance) ;;
    *) echo "Usage: Scripts/check-fireplace.sh [--headless|--layering|--performance]" >&2; exit 2 ;;
esac
CHECK_ROOT="$PROJECT_ROOT/build/FireplaceCheck"
compile_test "$CHECK_ROOT/FireplaceFeatureCheck" "${APP_SOURCES[@]}" "$PROJECT_ROOT/Tests/TestSupport.swift" "$PROJECT_ROOT/Tests/FireplaceFeatureCheck.swift"
"$CHECK_ROOT/FireplaceFeatureCheck" "$CHECK_ROOT" "$@"
