#!/bin/bash
# Shared by command-line builds and the Xcode helper build phases.
resolve_signing_identity() {
    local requested="${1-Jimmy Tweaks Local Development}" identities line hash name
    local matches=() pattern='^[[:space:]]*[0-9]+\) ([[:xdigit:]]{40}) "(.*)"$'
    if [[ "$requested" == - ]]; then
        echo 'Warning: ad-hoc signing is for disposable builds; privacy permissions may not survive rebuilding.' >&2
        printf '%s\n' -
        return
    fi
    if ! identities="$(/usr/bin/security find-identity -v -p codesigning)"; then
        echo 'Cannot read code-signing identities from the keychain.' >&2
        return 1
    fi
    while IFS= read -r line; do
        if [[ "$line" =~ $pattern ]]; then
            hash="${BASH_REMATCH[1]}"; name="${BASH_REMATCH[2]}"
            if [[ "$name" == "$requested" || "$hash" == "$requested" ]]; then matches+=("$hash"); fi
        fi
    done <<< "$identities"
    if [[ ${#matches[@]} != 1 ]]; then
        echo "Expected one valid code-signing identity named '$requested'; found ${#matches[@]}." >&2
        echo 'Run Scripts/setup-local-signing.sh once, or set SIGNING_IDENTITY to an exact certificate name or SHA-1 fingerprint.' >&2
        echo 'See Docs/LocalDevelopment.md. Explicit SIGNING_IDENTITY=- is available for disposable builds only.' >&2
        return 1
    fi
    printf '%s\n' "${matches[0]}"
}
