#!/bin/bash
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$PROJECT_ROOT/Scripts/signing.sh"
NAME='Jimmy Tweaks Local Development'
if [[ $# != 0 ]]; then echo 'Usage: Scripts/setup-local-signing.sh' >&2; exit 2; fi
if resolve_signing_identity "$NAME" >/dev/null 2>&1; then
    echo "Already configured: $NAME. Keeping the existing certificate and private key."
    exit 0
fi
# Also catch expired/untrusted certificates: never silently replace the identity.
if /usr/bin/security find-certificate -c "$NAME" >/dev/null 2>&1; then
    echo "A certificate named '$NAME' already exists but is not a unique valid signing identity." >&2
    echo 'Check its private key, expiration and Code Signing trust in Keychain Access. Do not regenerate it.' >&2
    exit 1
fi
KEYCHAIN="$(/usr/bin/security default-keychain -d user | sed -e 's/^[[:space:]]*"//' -e 's/"[[:space:]]*$//')"
if [[ ! -f "$KEYCHAIN" ]]; then echo 'No default user keychain is available.' >&2; exit 1; fi
umask 077
SCRATCH="$(mktemp -d "${TMPDIR:-/tmp}/jimmy-local-signing.XXXXXX")"
trap 'rm -rf "$SCRATCH"' EXIT
cat > "$SCRATCH/certificate.cnf" <<'CONFIG'
[req]
distinguished_name = subject
x509_extensions = signing
prompt = no
[subject]
CN = Jimmy Tweaks Local Development
[signing]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = codeSigning
subjectKeyIdentifier = hash
CONFIG
echo 'Creating the reusable ten-year local code-signing identity. macOS may ask to unlock your keychain or approve Code Signing trust.'
/usr/bin/openssl req -new -newkey rsa:3072 -x509 -sha256 -days 3650 -nodes \
    -config "$SCRATCH/certificate.cnf" -keyout "$SCRATCH/key.pem" -out "$SCRATCH/certificate.pem" 2> "$SCRATCH/openssl.log"
# Use Keychain-compatible PKCS#12 algorithms and a temporary random password.
# The export and private key are readable only by this user and deleted on exit.
LOCAL_SIGNING_IMPORT_PASSWORD="$(/usr/bin/openssl rand -hex 32)"
export LOCAL_SIGNING_IMPORT_PASSWORD
/usr/bin/openssl pkcs12 -export -name "$NAME" -inkey "$SCRATCH/key.pem" -in "$SCRATCH/certificate.pem" \
    -out "$SCRATCH/identity.p12" -macalg sha1 -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES \
    -passout env:LOCAL_SIGNING_IMPORT_PASSWORD
/usr/bin/security import "$SCRATCH/identity.p12" -k "$KEYCHAIN" -P "$LOCAL_SIGNING_IMPORT_PASSWORD" -T /usr/bin/codesign
unset LOCAL_SIGNING_IMPORT_PASSWORD
# User-level trust, restricted to code signing (no TLS or system trust changes).
/usr/bin/security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$SCRATCH/certificate.pem"
resolve_signing_identity "$NAME"
echo 'Ready. Back up this identity from Keychain Access → My Certificates → Export, using an encrypted .p12.'
echo 'Daily updates: ./Scripts/update-local.sh'
