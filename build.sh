#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

CONFIGURATION="${1:-release}"
APP_NAME="MacPet"
BUNDLE="build/${APP_NAME}.app"
EXECUTABLE="DeskPet"
VERSION="${VERSION:-0.7.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"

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

rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp "$BIN" "$BUNDLE/Contents/MacOS/${EXECUTABLE}"
rm -rf "$BUNDLE/Contents/Resources/Pets"
cp -R Resources/Pets "$BUNDLE/Contents/Resources/Pets"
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
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$BUNDLE" >/dev/null 2>&1 || true
codesign --verify --deep --strict "$BUNDLE" >/dev/null 2>&1 || true

echo "==> Built $BUNDLE (version ${VERSION}, build ${BUILD_NUMBER})"
echo "    open \"$BUNDLE\""
