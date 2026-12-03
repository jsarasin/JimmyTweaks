#!/bin/bash
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIGURATION=Development
RESET=false
CONFIGURATION_SET=false
for argument in "$@"; do
    case "$argument" in
        Development|Release)
            if [[ "$CONFIGURATION_SET" == true ]]; then echo 'Specify one build configuration.' >&2; exit 2; fi
            CONFIGURATION="$argument"; CONFIGURATION_SET=true ;;
        --reset-permissions) RESET=true ;;
        --help|-h)
            echo 'Usage: Scripts/update-local.sh [Development|Release] [--reset-permissions]'
            echo 'Build, verify, quit normally, replace /Applications/Jimmy Tweaks.app, and reopen.'
            echo 'Use --reset-permissions only for the one-time signing migration or explicit repair.'
            exit 0 ;;
        *) echo "Unknown argument: $argument" >&2; exit 2 ;;
    esac
done
BUNDLE_ID="${BUNDLE_IDENTIFIER:-local.jimmytweaks.app}"
if [[ ! "$BUNDLE_ID" =~ ^[A-Za-z0-9][A-Za-z0-9-]*(\.[A-Za-z0-9][A-Za-z0-9-]*)+$ ]]; then
    echo 'Invalid app bundle identifier.' >&2; exit 2
fi
source "$PROJECT_ROOT/Scripts/signing.sh"
SIGNING_IDENTITY="$(resolve_signing_identity "${SIGNING_IDENTITY-Jimmy Tweaks Local Development}")"
if [[ "$SIGNING_IDENTITY" == - ]]; then echo 'Local updates require a reusable signing certificate. Run Scripts/setup-local-signing.sh.' >&2; exit 1; fi
export SIGNING_IDENTITY
UPDATE_ROOT="$PROJECT_ROOT/build/LocalUpdates"
mkdir -p "$UPDATE_ROOT/ModuleCache"
STAGING="$(mktemp -d "$UPDATE_ROOT/Build.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
echo "Building $CONFIGURATION with the reusable signing identity…"
BUILD_ROOT="$STAGING" "$PROJECT_ROOT/Scripts/build.sh" "$CONFIGURATION"
xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path "$UPDATE_ROOT/ModuleCache" \
    -framework AppKit -framework Security "$PROJECT_ROOT/Scripts/LocalUpdater.swift" -o "$STAGING/LocalUpdater"
UPDATER_ARGUMENTS=("$STAGING/$CONFIGURATION/JTweakz.app" '/Applications/Jimmy Tweaks.app' "$BUNDLE_ID")
if [[ "$RESET" == true ]]; then UPDATER_ARGUMENTS+=(--reset-permissions); fi
"$STAGING/LocalUpdater" "${UPDATER_ARGUMENTS[@]}"
