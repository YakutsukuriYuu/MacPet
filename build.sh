#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

CONFIGURATION="${1:-release}"
APP_NAME="MacPet"
BUNDLE="build/${APP_NAME}.app"
EXECUTABLE="DeskPet"
VERSION="${VERSION:-0.9.0}"
BUILD_NUMBER="${BUILD_NUMBER:-$VERSION}"

if [[ -n "${DESKPET_BINARY:-}" ]]; then
    BIN="$DESKPET_BINARY"
    echo "==> Using provided binary: $BIN"
else
    echo "==> Building ${EXECUTABLE} (${CONFIGURATION})"
    swift build -c "$CONFIGURATION" --product "$EXECUTABLE"
    BIN=".build/${CONFIGURATION}/${EXECUTABLE}"
    if [[ ! -x "$BIN" ]]; then
        BIN="$(swift build -c "$CONFIGURATION" --show-bin-path)/${EXECUTABLE}"
    fi
fi

if [[ ! -x "$BIN" ]]; then
    echo "error: executable not found at $BIN" >&2
    exit 1
fi

# SwiftPM's artifact directory depends on the checkout folder name.
SPARKLE=(.build/artifacts/*/Sparkle)
FRAMEWORK="${SPARKLE[0]}/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
[[ -d "$FRAMEWORK" ]] || { echo "Missing Sparkle. Run swift build first." >&2; exit 1; }
rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
mkdir -p "$BUNDLE/Contents/Frameworks"
ditto "$FRAMEWORK" "$BUNDLE/Contents/Frameworks/Sparkle.framework"
cp "${SPARKLE[0]}/LICENSE" "$BUNDLE/Contents/Resources/Sparkle-LICENSE.txt"
cp "$BIN" "$BUNDLE/Contents/MacOS/${EXECUTABLE}"
rm -rf "$BUNDLE/Contents/Resources/Pets"
cp -R Resources/Pets "$BUNDLE/Contents/Resources/Pets"
cp -R Resources/Arcade "$BUNDLE/Contents/Resources/Arcade"
# Include standard and Retina representations for Finder and update dialogs.
ICONSET="build/MacPet.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" Resources/MacPet.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    retina=$((size * 2))
    sips -z "$retina" "$retina" Resources/MacPet.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$BUNDLE/Contents/Resources/MacPet.icns"
printf "APPL????" > "$BUNDLE/Contents/PkgInfo"

cat > "$BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>${EXECUTABLE}</string>
    <key>CFBundleIconFile</key>
    <string>MacPet.icns</string>
    <key>CFBundleIdentifier</key>
    <string>com.yakutsukuriyuu.macpet</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>SUFeedURL</key>
    <string>https://github.com/YakutsukuriYuu/MacPet/releases/latest/download/appcast.xml</string>
    <key>SUPublicEDKey</key>
    <string>lzcL0JcSaNYvXFFxlsJV07x+AfaB23uV5PQpdmcFG8g=</string>
    <key>SUVerifyUpdateBeforeExtraction</key>
    <true/>
    <key>SURequireSignedFeed</key>
    <true/>
    <key>SUEnableAutomaticChecks</key>
    <true/>
    <key>SUAutomaticallyUpdate</key>
    <true/>
    <key>SUScheduledCheckInterval</key>
    <integer>86400</integer>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$BUNDLE"
codesign --verify --deep --strict "$BUNDLE"
"$BUNDLE/Contents/MacOS/$EXECUTABLE" --validate-updater

echo "==> Built $BUNDLE (version ${VERSION}, build ${BUILD_NUMBER})"
echo "    open \"$BUNDLE\""
