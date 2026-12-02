#!/bin/bash
# Widget buttons need an App Intents description that Xcode normally generates. Run this (needs Xcode.app)
# after changing an AppIntent in Sources/VorleserWidget, and commit Resources/Widget/Metadata.appintents.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${XCODE_DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
TC="$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
TARGET=arm64-apple-macos26.0
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
ls "$PWD"/Sources/VorleserWidget/*.swift > "$W/sources"
echo '["AppIntent","AppEntity","AppEnum","AppShortcutsProvider","EntityQuery","DynamicOptionsProvider","AppIntentsPackage","AnyResolverProviding","WidgetConfigurationIntent"]' > "$W/protocols.json"
FILES=(); while IFS= read -r f; do FILES+=("$f"); done < "$W/sources"
xcrun swiftc -swift-version 5 -parse-as-library -application-extension -wmo -O -target "$TARGET" -sdk "$SDK" \
  -module-name VorleserWidget -emit-const-values -emit-const-values-path "$W/w.swiftconstvalues" \
  -Xfrontend -const-gather-protocols-file -Xfrontend "$W/protocols.json" -c "${FILES[@]}" -o "$W/w.o"
echo "$W/w.swiftconstvalues" > "$W/consts"
xcrun appintentsmetadataprocessor --output "$W" --toolchain-dir "$TC" --module-name VorleserWidget --sdk-root "$SDK" \
  --xcode-version "$(xcodebuild -version | awk '/Build/{print $3}')" --platform-family macOS --deployment-target 26.0 \
  --target-triple "$TARGET" --source-file-list "$W/sources" --swift-const-vals-list "$W/consts" --force
rm -rf Resources/Widget/Metadata.appintents
ditto "$W/Metadata.appintents" Resources/Widget/Metadata.appintents
grep -q GuessArticleIntent -r Resources/Widget/Metadata.appintents && echo "✅ Resources/Widget/Metadata.appintents"
