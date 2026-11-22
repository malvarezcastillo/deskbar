#!/bin/bash
set -euo pipefail

APP_NAME="DeskBar"
BUILD_DIR=".build/release"
BUNDLE_DIR="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$BUNDLE_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# See config/signing.env: signing with a persistent certificate is what keeps
# the Accessibility and Screen Recording grants across rebuilds, because TCC
# keys a grant to the designated requirement and an ad-hoc signature has no
# stable certificate to anchor one.
SIGNING_CONFIG="${DESKBAR_SIGNING_CONFIG:-$REPO_ROOT/config/signing.env}"
SIGN_IDENTITY="${DESKBAR_SIGN_IDENTITY:-}"
SIGN_CERT_NAME="${DESKBAR_SIGN_CERT_NAME:-}"
SIGN_IDENTIFIER="${DESKBAR_SIGN_IDENTIFIER:-}"
REQUIRE_SIGNING="${DESKBAR_REQUIRE_SIGNING:-0}"

fail() { echo "ERROR: $1" >&2; exit 1; }

# The config is deployment data, not shell code: parse the keys with sed rather
# than sourcing it, so editing it can never execute commands. Values already
# supplied in the environment win.
read_config_key() {
  [[ -r "$SIGNING_CONFIG" ]] || return 0
  sed -n -E "s/^$1=//p" "$SIGNING_CONFIG" | tail -n 1
}
[[ -n "$SIGN_CERT_NAME" ]] || SIGN_CERT_NAME="$(read_config_key DESKBAR_SIGN_CERT_NAME)"
[[ -n "$SIGN_IDENTIFIER" ]] || SIGN_IDENTIFIER="$(read_config_key DESKBAR_SIGN_IDENTIFIER)"
SIGN_CERT_NAME="${SIGN_CERT_NAME:-DeskBar Local Development}"
SIGN_IDENTIFIER="${SIGN_IDENTIFIER:-com.deskbar.app}"

# The identity is this machine's own self-signed certificate, looked up by name
# (scripts/setup-signing.sh creates it). A self-signed certificate is listed as
# not trusted, which does not stop codesign from using it, so the lookup must
# not be restricted to valid identities. DESKBAR_SIGN_IDENTITY overrides the
# lookup with a fingerprint, or with "-" to force ad-hoc signing.
IDENTITIES="$(security find-identity -p codesigning 2>/dev/null \
  | sed -n -E 's/^ *[0-9]+\) ([0-9A-F]{40}) "(.*)".*$/\1 \2/p' | sort -u)"
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="$(printf '%s\n' "$IDENTITIES" | awk -v n="$SIGN_CERT_NAME" '{h=$1; sub(/^[^ ]+ /,""); if ($0==n) print h}')"
  [[ "$(printf '%s\n' "$SIGN_IDENTITY" | grep -c .)" -le 1 ]] \
    || fail "more than one certificate is named \"$SIGN_CERT_NAME\"; set DESKBAR_SIGN_IDENTITY to the fingerprint to use"
fi

# Resolve the signing mode before building anything, so an unusable identity is
# reported immediately instead of after a full package.
ADHOC_REASON=""
if [[ -z "$SIGN_IDENTITY" || "$SIGN_IDENTITY" == "-" ]]; then
  ADHOC_REASON="no certificate named \"$SIGN_CERT_NAME\" is in the keychain (run scripts/setup-signing.sh)"
elif ! [[ "$SIGN_IDENTITY" =~ ^[0-9A-F]{40}$ ]]; then
  fail "DESKBAR_SIGN_IDENTITY must be the uppercase 40-hex fingerprint from 'security find-identity -p codesigning' (got: $SIGN_IDENTITY)"
elif ! printf '%s\n' "$IDENTITIES" | grep -q "^$SIGN_IDENTITY "; then
  ADHOC_REASON="signing identity $SIGN_IDENTITY is not a codesigning identity in this keychain"
fi
if [[ -n "$ADHOC_REASON" && "$REQUIRE_SIGNING" != "0" ]]; then
  fail "$ADHOC_REASON, and DESKBAR_REQUIRE_SIGNING is set"
fi

# Clean previous bundle
rm -rf "$BUNDLE_DIR"

# Create bundle structure
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

# Copy binary
cp "$BUILD_DIR/$APP_NAME" "$MACOS_DIR/$APP_NAME"

# Copy resources
if [ -f "Resources/AppIcon.icns" ]; then
  cp "Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi

# Generate Info.plist from template
sed "s|__EXECUTABLE__|$APP_NAME|g" Info.plist.template > "$CONTENTS_DIR/Info.plist"

# Codesign. The identifier is pinned explicitly so the designated requirement
# does not quietly follow a change to CFBundleIdentifier.
if [[ -n "$ADHOC_REASON" ]]; then
  codesign --force --sign - --identifier "$SIGN_IDENTIFIER" "$BUNDLE_DIR"
  codesign --verify --strict "$BUNDLE_DIR" || fail "signature verification failed"
  echo
  echo "WARNING: ad-hoc signed - $ADHOC_REASON."
  echo "WARNING: macOS will ask for Accessibility and Screen Recording permission"
  echo "WARNING: again after every rebuild. Run scripts/setup-signing.sh once to fix that."
else
  codesign --force --sign "$SIGN_IDENTITY" --identifier "$SIGN_IDENTIFIER" "$BUNDLE_DIR" \
    || fail "codesign with identity $SIGN_IDENTITY failed"
  codesign --verify --strict "$BUNDLE_DIR" || fail "signature verification failed"

  metadata="$(codesign -dvvv "$BUNDLE_DIR" 2>&1)" || fail "could not inspect the signature"
  printf '%s\n' "$metadata" | grep -Fxq "Identifier=$SIGN_IDENTIFIER" \
    || fail "signature identifier is not $SIGN_IDENTIFIER"
  if printf '%s\n' "$metadata" | grep -Fxq 'Signature=adhoc'; then
    fail "signature is ad-hoc despite a configured certificate identity"
  fi

  # TCC matches existing grants against the identifier and the certificate, so
  # confirm the bundle really is anchored to this certificate.
  leaf="$(printf '%s' "$SIGN_IDENTITY" | tr 'A-F' 'a-f')"
  codesign --verify --strict -R "=identifier \"$SIGN_IDENTIFIER\" and certificate leaf = H\"$leaf\"" "$BUNDLE_DIR" \
    || fail "the signature is not anchored to certificate $SIGN_IDENTITY; macOS permission grants would not carry over"
fi

echo "Bundle created: $BUNDLE_DIR"
if [[ -z "$ADHOC_REASON" ]]; then
  echo "Signed with persistent identity $SIGN_IDENTITY ($SIGN_IDENTIFIER)"
fi
echo "To run: open $BUNDLE_DIR"
