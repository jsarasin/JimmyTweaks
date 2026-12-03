#!/bin/bash
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_ROOT="$PROJECT_ROOT/build/LocalUpdateTests"
mkdir -p "$TEST_ROOT/ModuleCache"
xcrun swiftc -swift-version 5 -parse-as-library -D TESTING -module-cache-path "$TEST_ROOT/ModuleCache" \
    -framework AppKit -framework Security "$PROJECT_ROOT/Scripts/LocalUpdater.swift" \
    "$PROJECT_ROOT/Tests/LocalUpdaterTests.swift" -o "$TEST_ROOT/LocalUpdaterTests"
"$TEST_ROOT/LocalUpdaterTests"
for script in signing setup-local-signing build distribute build-awake-sleep-helper \
    build-icon-absorber-agent update-local test-local-update check-local-signing; do
    bash -n "$PROJECT_ROOT/Scripts/$script.sh"
done
"$PROJECT_ROOT/Scripts/update-local.sh" --help >/dev/null
if SIGNING_IDENTITY=- "$PROJECT_ROOT/Scripts/update-local.sh" >"$TEST_ROOT/ad-hoc.log" 2>&1; then
    echo 'The updater accepted an ad-hoc identity.' >&2; exit 1
fi
rg -q 'Local updates require a reusable signing certificate' "$TEST_ROOT/ad-hoc.log"
if SIGNING_IDENTITY='Jimmy Tweaks Missing Test Identity 7E419D' "$PROJECT_ROOT/Scripts/build.sh" >"$TEST_ROOT/missing.log" 2>&1; then
    echo 'The build accepted a missing identity.' >&2; exit 1
fi
rg -q 'found 0' "$TEST_ROOT/missing.log"
plutil -lint "$PROJECT_ROOT/JTweakz.xcodeproj/project.pbxproj"
echo 'Local update script checks passed.'
