#!/bin/bash
# Ship an update to everyone who has Vorleser installed.
#
#   ./scripts/release.sh 1.2 "Sửa lỗi panel; Thêm phím tắt mới"
#
# Bumps the version, builds, signs the zip for Sparkle, writes appcast.xml, tags, pushes and
# creates a GitHub Release. Installed apps see it within a day (or via "Kiểm tra cập nhật…").
# Notes: separate items with ";" — each becomes a bullet in the update dialog.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:?Usage: ./scripts/release.sh <version> \"note 1; note 2\"}"
NOTES="${2:-Cải thiện và sửa lỗi.}"
REPO="duclong565/Dustch-Translator"
PLIST=Resources/Info.plist
KEY="$HOME/Library/Application Support/Vorleser-Release/sparkle_ed25519_private.key"
TOOLS=.build/sparkle-tools
SPARKLE_VERSION=2.10.1

[ -f "$KEY" ] || { echo "❌ No update key. Run ./scripts/setup-updates.sh first."; exit 1; }
git diff --quiet && git diff --cached --quiet || { echo "❌ Commit your changes first."; exit 1; }
if git rev-parse "v$VERSION" >/dev/null 2>&1; then echo "❌ Tag v$VERSION already exists."; exit 1; fi

# Sparkle's signing tool (downloaded once, kept out of git).
if [ ! -x "$TOOLS/bin/sign_update" ]; then
  echo "⬇️  Fetching Sparkle tools…"
  mkdir -p "$TOOLS"
  curl -sL -o "$TOOLS/sparkle.tar.xz" \
    "https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE_VERSION/Sparkle-$SPARKLE_VERSION.tar.xz"
  tar -xf "$TOOLS/sparkle.tar.xz" -C "$TOOLS"
fi

# 1. Version: marketing version from the argument, build number +1.
BUILD=$(( $(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$PLIST") + 1 ))
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$PLIST"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$PLIST"
echo "🏷  Vorleser $VERSION (build $BUILD)"

# 2. Build + zip.
./scripts/build.sh
ZIP="build/Vorleser-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --keepParent build/Vorleser.app "$ZIP"

# 3. Sign the zip (EdDSA) → sparkle:edSignature="…" length="…"
SIGNATURE=$("$TOOLS/bin/sign_update" --ed-key-file "$KEY" "$ZIP")

# 4. appcast.xml (uploaded as a release asset; the app reads releases/latest/download/appcast.xml).
ITEMS=""
IFS=';' read -ra PARTS <<< "$NOTES"
for p in "${PARTS[@]}"; do
  p="$(echo "$p" | sed 's/^ *//;s/ *$//')"
  [ -n "$p" ] && ITEMS="$ITEMS<li>$p</li>"
done
cat > build/appcast.xml <<EOF
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Vorleser</title>
    <item>
      <title>Vorleser $VERSION</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
      <description><![CDATA[<h3>🌸 Có gì mới</h3><ul>$ITEMS</ul>]]></description>
      <enclosure url="https://github.com/$REPO/releases/download/v$VERSION/Vorleser-$VERSION.zip"
                 type="application/octet-stream" $SIGNATURE />
    </item>
  </channel>
</rss>
EOF

# 5. Commit the version bump, tag, push, publish.
git add "$PLIST"
git commit -q -m "Release $VERSION"
git tag "v$VERSION"
git push -q origin HEAD --tags
NOTES_MD=$(for p in "${PARTS[@]}"; do p="$(echo "$p" | sed 's/^ *//;s/ *$//')"; [ -n "$p" ] && echo "- $p"; done)
gh release create "v$VERSION" "$ZIP" build/appcast.xml \
  --repo "$REPO" --title "Vorleser $VERSION" \
  --notes "$NOTES_MD

**Cài lần đầu:** tải \`Vorleser-$VERSION.zip\`, giải nén, kéo vào Applications. Đã cài rồi thì app tự hỏi cập nhật."
echo "🚀 Released Vorleser $VERSION — installed apps will offer the update."
