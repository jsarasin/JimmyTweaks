#!/bin/bash
# Shared compiler setup for opt-in native checks. Sourced, never executed directly.
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_CACHE="${TEST_CACHE:-$PROJECT_ROOT/build/Tests/ModuleCache}"
mkdir -p "$TEST_CACHE"
TEST_FLAGS=(-swift-version 5 -target arm64-apple-macosx27.0 -sdk "$(xcrun --show-sdk-path)"
    -module-cache-path "$TEST_CACHE" -parse-as-library -D TESTING
    -framework AppKit -framework ApplicationServices -framework CoreGraphics -framework CoreServices
    -framework ServiceManagement -framework Security -framework ScreenCaptureKit -framework MetalKit -framework ImageIO)
APP_SOURCES=()
while IFS= read -r -d '' file; do APP_SOURCES+=("$file"); done < <(find "$PROJECT_ROOT/Sources" -name '*.swift' ! -name main.swift -print0)

compile_test() {
    local output="$1"; shift
    local source rebuild=false manifest
    mkdir -p "$(dirname "$output")"
    manifest="$(mktemp "${TMPDIR:-/tmp}/jimmy-test-sources.XXXXXX")"
    printf '%s\n' "$(xcrun swiftc --version 2>&1)" "${TEST_FLAGS[@]}" "$@" > "$manifest"
    if [[ ! -x "$output" || ! -f "$output.inputs" ]] || ! cmp -s "$manifest" "$output.inputs"; then rebuild=true; fi
    if [[ "$PROJECT_ROOT/Scripts/test-support.sh" -nt "$output" ]]; then rebuild=true; fi
    for source in "$@"; do if [[ "$source" -nt "$output" ]]; then rebuild=true; break; fi; done
    if [[ "$rebuild" == true ]]; then
        echo "Building $(basename "$output")…"
        if ! xcrun swiftc "${TEST_FLAGS[@]}" "$@" -o "$output.next"; then rm -f "$manifest"; return 1; fi
        mv "$output.next" "$output"
        mv "$manifest" "$output.inputs"
    else
        rm -f "$manifest"
    fi
}
