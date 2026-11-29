#!/bin/bash
# Build Vorleser.app (+ a zip to share).  Usage: ./scripts/build.sh [--install]
set -euo pipefail
cd "$(dirname "$0")/.."

APP=build/Vorleser.app
mkdir -p build

echo "🌸 Compiling…"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/Vorleser"

if [ ! -f build/AppIcon.icns ]; then
  echo "🎀 Drawing icon…"
  rm -rf build/AppIcon.iconset
  swift scripts/make-icon.swift build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi

echo "📦 Bundling…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp "$BIN" "$APP/Contents/MacOS/Vorleser"
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Sign with a stable identity (keeps the Accessibility permission across rebuilds), else ad-hoc.
# Create the identity once with ./scripts/setup-signing.sh
KC="$HOME/Library/Keychains/vorleser-signing.keychain-db"
IDENTITY="${VORLESER_SIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ] && security find-certificate -c "Vorleser Local Signing" "$KC" >/dev/null 2>&1; then
  security unlock-keychain -p vorleser "$KC"
  IDENTITY="Vorleser Local Signing"
fi
STABLE=1
if [ -z "$IDENTITY" ]; then IDENTITY="-"; STABLE=0; echo "⚠️  Ad-hoc signing: Accessibility permission resets each build (run ./scripts/setup-signing.sh once)"; fi
codesign --force --deep --sign "$IDENTITY" "$APP"

rm -f build/Vorleser.zip
ditto -c -k --keepParent "$APP" build/Vorleser.zip
echo "✅ $APP  (+ build/Vorleser.zip để gửi máy khác)"

if [ "${1:-}" = "--install" ]; then
  pkill -x Vorleser 2>/dev/null || true
  rm -rf /Applications/Vorleser.app
  # Ad-hoc signature = macOS sees a new app; drop the stale Accessibility entry so it asks again cleanly.
  if [ "$STABLE" = 0 ]; then tccutil reset Accessibility app.vorleser.Vorleser >/dev/null 2>&1 || true; fi
  cp -R "$APP" /Applications/
  echo "💗 Installed to /Applications — opening…"
  open /Applications/Vorleser.app
fi
