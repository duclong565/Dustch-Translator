#!/bin/bash
# Build Vorleser.app (+ a zip to share).  Usage: ./scripts/build.sh [--install]
set -euo pipefail
cd "$(dirname "$0")/.."

APP=build/Vorleser.app
mkdir -p build

echo "🌸 Compiling…"
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"
BIN="$BIN_DIR/Vorleser"

if [ ! -f build/AppIcon.icns ]; then
  echo "🎀 Drawing icon…"
  rm -rf build/AppIcon.iconset
  swift scripts/make-icon.swift build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi

echo "📦 Bundling…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp "$BIN" "$APP/Contents/MacOS/Vorleser"
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Pixel theme fonts (VT323 + Tiny5, OFL)
ditto Resources/Fonts "$APP/Contents/Resources/Fonts"
# Built-in word lists (A1–C1)
ditto Resources/Packs "$APP/Contents/Resources/Packs"
# Sparkle (auto-update): embed the framework, keeping its symlinks.
ditto "$BIN_DIR/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP/Contents/MacOS/Vorleser" 2>/dev/null || true

# Desktop widget (app extension), always the same version as the app.
WX="$APP/Contents/PlugIns/VorleserWidget.appex"
mkdir -p "$WX/Contents/MacOS" "$WX/Contents/Resources"
cp Resources/Widget/Info.plist "$WX/Contents/Info.plist"
cp "$BIN_DIR/VorleserWidget" "$WX/Contents/MacOS/VorleserWidget"
cp Resources/Fonts/VT323-Regular.ttf "$WX/Contents/Resources/"
# Describes the widget's buttons; regenerate with scripts/make-widget-metadata.sh
ditto Resources/Widget/Metadata.appintents "$WX/Contents/Resources/Metadata.appintents"
for k in CFBundleShortVersionString CFBundleVersion; do
  /usr/libexec/PlistBuddy -c "Set :$k $(/usr/libexec/PlistBuddy -c "Print :$k" Resources/Info.plist)" "$WX/Contents/Info.plist"
done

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
# Inside-out signing (Sparkle's helpers first, then the framework, then the app).
SPK="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
for item in "$SPK/XPCServices/Installer.xpc" "$SPK/XPCServices/Downloader.xpc" "$SPK/Autoupdate" "$SPK/Updater.app"; do
  [ -e "$item" ] && codesign --force --sign "$IDENTITY" --preserve-metadata=entitlements "$item"
done
codesign --force --sign "$IDENTITY" "$APP/Contents/Frameworks/Sparkle.framework"
codesign --force --sign "$IDENTITY" --entitlements Resources/Widget/Widget.entitlements "$WX"
codesign --force --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"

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
