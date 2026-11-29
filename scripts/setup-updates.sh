#!/bin/bash
# One-time: create the EdDSA key pair that signs auto-updates (Sparkle).
# The private key stays OUTSIDE the repo; the public key goes into Resources/Info.plist.
# BACK UP the private key: without it you can never ship an update to people who already installed the app.
set -euo pipefail
cd "$(dirname "$0")/.."

KEY_DIR="$HOME/Library/Application Support/Vorleser-Release"
KEY="$KEY_DIR/sparkle_ed25519_private.key"
PLIST=Resources/Info.plist

mkdir -p "$KEY_DIR"
chmod 700 "$KEY_DIR"

if [ ! -f "$KEY" ]; then
  # 32-byte Ed25519 seed, base64 — the format `sign_update --ed-key-file` reads.
  swift - "$KEY" <<'SWIFT'
import CryptoKit
import Foundation
let key = Curve25519.Signing.PrivateKey()
try! key.rawRepresentation.base64EncodedString().write(toFile: CommandLine.arguments[1], atomically: true, encoding: .utf8)
SWIFT
  chmod 600 "$KEY"
  echo "🔑 Created private key: $KEY"
else
  echo "🔑 Private key already exists: $KEY"
fi

PUBLIC=$(swift - "$KEY" <<'SWIFT'
import CryptoKit
import Foundation
let b64 = try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
let key = try! Curve25519.Signing.PrivateKey(rawRepresentation: Data(base64Encoded: b64)!)
print(key.publicKey.rawRepresentation.base64EncodedString())
SWIFT
)

/usr/libexec/PlistBuddy -c "Set :SUPublicEDKey $PUBLIC" "$PLIST" 2>/dev/null \
  || /usr/libexec/PlistBuddy -c "Add :SUPublicEDKey string $PUBLIC" "$PLIST"
echo "✅ Public key in $PLIST: $PUBLIC"
echo "⚠️  Back up $KEY (password manager / iCloud Keychain). Losing it = no more updates for existing users."
