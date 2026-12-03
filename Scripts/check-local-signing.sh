#!/bin/bash
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$PROJECT_ROOT/Scripts/signing.sh"
IDENTITY="$(resolve_signing_identity "${SIGNING_IDENTITY-Jimmy Tweaks Local Development}")"
if [[ "$IDENTITY" == - ]]; then echo 'This check requires a reusable signing certificate.' >&2; exit 1; fi
mkdir -p "$PROJECT_ROOT/build/SigningChecks/ModuleCache"
SCRATCH="$(mktemp -d "$PROJECT_ROOT/build/SigningChecks/Run.XXXXXX")"
trap 'rm -rf "$SCRATCH"' EXIT
for version in A B; do
    APP="$SCRATCH/$version.app"
    mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Library/HelperTools"
    cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.jimmytweaks.app</string>
<key>CFBundleExecutable</key><string>JimmyTweaks</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
    printf 'print("Signing fixture version %s")\n' "$version" > "$SCRATCH/$version.swift"
    xcrun swiftc -module-cache-path "$PROJECT_ROOT/build/SigningChecks/ModuleCache" \
        "$SCRATCH/$version.swift" -o "$APP/Contents/MacOS/JimmyTweaks"
    cp "$APP/Contents/MacOS/JimmyTweaks" "$APP/Contents/Helpers/IconAbsorberAgent"
    cp "$APP/Contents/MacOS/JimmyTweaks" "$APP/Contents/Library/HelperTools/AwakeSleepHelper"
    codesign --force --sign "$IDENTITY" --timestamp=none --options runtime \
        --identifier local.jimmytweaks.app.icon-helper "$APP/Contents/Helpers/IconAbsorberAgent"
    codesign --force --sign "$IDENTITY" --timestamp=none --options runtime \
        --identifier local.jimmytweaks.app.power-helper "$APP/Contents/Library/HelperTools/AwakeSleepHelper"
    codesign --force --sign "$IDENTITY" --timestamp=none --options runtime "$APP"
    codesign --verify --deep --strict "$APP"
    codesign -d -r- "$APP" 2>&1 | sed -n 's/^#* *designated => //p' > "$SCRATCH/$version.requirement"
    codesign -d --verbose=4 "$APP" 2>&1 | sed -n 's/^CDHash=//p' > "$SCRATCH/$version.hash"
    test -s "$SCRATCH/$version.requirement"
    test -s "$SCRATCH/$version.hash"
done
if cmp -s "$SCRATCH/A.hash" "$SCRATCH/B.hash"; then echo 'Fixture code hashes did not change.' >&2; exit 1; fi
codesign --verify --strict -R "=$(cat "$SCRATCH/A.requirement")" "$SCRATCH/B.app"
codesign --verify --strict -R "=$(cat "$SCRATCH/B.requirement")" "$SCRATCH/A.app"
xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path "$PROJECT_ROOT/build/SigningChecks/ModuleCache" \
    -framework AppKit -framework Security "$PROJECT_ROOT/Scripts/LocalUpdater.swift" -o "$SCRATCH/LocalUpdater"
"$SCRATCH/LocalUpdater" --verify "$SCRATCH/A.app" local.jimmytweaks.app
"$SCRATCH/LocalUpdater" --verify "$SCRATCH/B.app" local.jimmytweaks.app
codesign --force --sign - --timestamp=none --options runtime "$SCRATCH/B.app"
if "$SCRATCH/LocalUpdater" --verify "$SCRATCH/B.app" local.jimmytweaks.app >"$SCRATCH/ad-hoc.log" 2>&1; then
    echo 'The verifier accepted an ad-hoc app.' >&2; exit 1
fi
rg -q 'refuses ad-hoc builds' "$SCRATCH/ad-hoc.log"
echo 'Different code hashes, mutually compatible designated requirements, nested signatures, and ad-hoc rejection verified.'
