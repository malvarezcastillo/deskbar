#!/bin/bash
# Creates this machine's persistent DeskBar signing certificate in the login
# keychain. Run once per machine; running it again changes nothing.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="${DESKBAR_SIGNING_CONFIG:-$SCRIPT_DIR/../config/signing.env}"
CERT_NAME="${DESKBAR_SIGN_CERT_NAME:-$(sed -n -E 's/^DESKBAR_SIGN_CERT_NAME=//p' "$CONFIG" | tail -n 1)}"
CERT_NAME="${CERT_NAME:-DeskBar Local Development}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
# The system LibreSSL writes a PKCS#12 that `security import` can read; a newer
# OpenSSL from Homebrew does not by default.
OPENSSL=/usr/bin/openssl

existing() {
  security find-identity -p codesigning | sed -n -E "s/^ *[0-9]+\\) ([0-9A-F]{40}) \"$CERT_NAME\".*/\\1/p" | sort -u
}

if [[ -n "$(existing)" ]]; then
  echo "Signing certificate \"$CERT_NAME\" already exists: $(existing | tr '\n' ' ')"
  exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
PASS="$("$OPENSSL" rand -hex 16)"

cat > "$WORK/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = codesign
prompt = no
[dn]
CN = $CERT_NAME
[codesign]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF

"$OPENSSL" req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$WORK/cert.cnf" \
  -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>/dev/null
"$OPENSSL" pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
  -name "$CERT_NAME" -out "$WORK/identity.p12" -passout "pass:$PASS"
security import "$WORK/identity.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign >/dev/null

[[ -n "$(existing)" ]] || { echo "ERROR: the certificate was not found after import" >&2; exit 1; }
echo "Created signing certificate \"$CERT_NAME\": $(existing)"
echo "If the first build asks to use the key, enter your login password and choose Always Allow."
