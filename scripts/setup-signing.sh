#!/bin/bash
# One-time: create a local self-signed code-signing identity in its own keychain.
# Signing every build with the same identity keeps the Accessibility permission across rebuilds
# (ad-hoc signatures change on every build, so macOS treats each build as a new app).
set -euo pipefail

NAME="Vorleser Local Signing"
KC="$HOME/Library/Keychains/vorleser-signing.keychain-db"
PASS="vorleser"

if security find-certificate -c "$NAME" "$KC" >/dev/null 2>&1; then
  echo "✅ Identity \"$NAME\" already exists"
  exit 0
fi

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF

# Use macOS's own LibreSSL: Homebrew OpenSSL 3 writes AES/SHA-256 PKCS#12 files that `security import` rejects.
OPENSSL=/usr/bin/openssl
$OPENSSL req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -config "$TMP/cert.cnf"
$OPENSSL pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
  -out "$TMP/id.p12" -passout pass:$PASS -name "$NAME"

[ -f "$KC" ] || security create-keychain -p "$PASS" "$KC"
security set-keychain-settings "$KC"   # no auto-lock
security unlock-keychain -p "$PASS" "$KC"
security import "$TMP/id.p12" -k "$KC" -P "$PASS" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$PASS" "$KC" >/dev/null

# Make the keychain visible to codesign (keeps the existing ones).
EXISTING=$(security list-keychains -d user | sed 's/[" ]//g')
if ! echo "$EXISTING" | grep -q "vorleser-signing"; then
  # shellcheck disable=SC2086
  security list-keychains -d user -s $EXISTING "$KC"
fi

echo "✅ Created identity \"$NAME\" in $KC"
