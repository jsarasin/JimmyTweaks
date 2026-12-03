#!/bin/bash
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NATIVE_GROUPS=(engine permissions awake timely shortcuts scripts requests settings icons snow christmas fireplace desktop)
usage() {
    cat <<'USAGE'
Usage: Scripts/test.sh GROUP [GROUP ...]
Groups: core boundaries engine permissions awake timely shortcuts scripts requests
        settings icons snow christmas fireplace desktop
Use all for the complete regression suite. Graphics and performance checks remain
opt-in Scripts/check-*.sh commands. No arguments show help without running tests.
Examples:
  Scripts/test.sh timely
  Scripts/test.sh core settings
USAGE
}
if [[ $# == 0 || "${1:-}" == --help || "${1:-}" == --list ]]; then usage; exit 0; fi
# Validate and deduplicate before compiling or running anything.
SELECTED=()
for group in "$@"; do
    if [[ "$group" == all ]]; then candidates=(core boundaries "${NATIVE_GROUPS[@]}"); else candidates=("$group"); fi
    for candidate in "${candidates[@]}"; do
        valid=false
        for known in core boundaries "${NATIVE_GROUPS[@]}"; do
            if [[ "$candidate" == "$known" ]]; then valid=true; break; fi
        done
        if [[ "$valid" == false ]]; then echo "Unknown test group: $candidate" >&2; usage >&2; exit 2; fi
        case " ${SELECTED[*]:-} " in *" $candidate "*) ;; *) SELECTED+=("$candidate") ;; esac
    done
done
TEST_ROOT="${TEST_ROOT:-$PROJECT_ROOT/build/Tests}"
export TEST_CACHE="$TEST_ROOT/ModuleCache"
source "$PROJECT_ROOT/Scripts/test-support.sh"
RUN_ROOT="$(mktemp -d "$TEST_ROOT/Run.XXXXXX")"
printf '%s\n' "$RUN_ROOT" > "$TEST_ROOT/latest-run.txt"
NATIVE=()
for group in "${SELECTED[@]}"; do
    case "$group" in
        core)
            CORE=()
            while IFS= read -r -d '' file; do CORE+=("$file"); done < <(find "$PROJECT_ROOT/Sources/Core" -name '*.swift' -print0)
            compile_test "$TEST_ROOT/CoreTests" "${CORE[@]}" "$PROJECT_ROOT/Tests/TestSupport.swift" "$PROJECT_ROOT/Tests/CoreTests.swift"
            "$TEST_ROOT/CoreTests" "$RUN_ROOT/logging-scratch" ;;
        boundaries) python3 "$PROJECT_ROOT/Tests/check_boundaries.py" ;;
        *) NATIVE+=("$group") ;;
    esac
done
if [[ ${#NATIVE[@]} -gt 0 ]]; then
    TESTS=()
    for name in TestSupport NativeTests EngineTests PermissionTests AwakeSleepTests WorkerLifecycleTests AwakeSleepSettingsTests TimelyHelperTests ShortcutTests ScriptTests RequestTests SettingsRegressionTests SettingsSmokeTests IconAbsorberPreviewTests SnowStormTests ChristmasTests FireplaceTests FireplaceSettingsTests DesktopInteractionTests DesktopFeatureCheck MonitorAudioTests MouseEffectsTests; do
        TESTS+=("$PROJECT_ROOT/Tests/$name.swift")
    done
    compile_test "$TEST_ROOT/NativeTests" "${APP_SOURCES[@]}" "${TESTS[@]}"
    "$TEST_ROOT/NativeTests" "$RUN_ROOT" "${NATIVE[@]}" | tee "$RUN_ROOT/native.log"
    # AppKit can terminate early with exit 0 when desktop services are unavailable.
    rg -q '^Selected native tests passed:' "$RUN_ROOT/native.log"
fi
echo "Selected tests passed: ${SELECTED[*]}"
