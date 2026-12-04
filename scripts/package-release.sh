#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:-1.0.0}"
VERSION="${VERSION#v}"

SIGN_IDENTITY="${SIGN_IDENTITY:--}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
STAGE_NAME="VibeDisplay-v${VERSION}-macos-universal"
STAGE_DIR="$DIST_DIR/$STAGE_NAME"
APP_BUNDLE="$STAGE_DIR/VibeDisplay.app"
ZIP_PATH="$DIST_DIR/${STAGE_NAME}.zip"
DMG_PATH="$DIST_DIR/${STAGE_NAME}.dmg"

cd "$ROOT_DIR"
swift build -c release --arch arm64 --arch x86_64

BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
APP_BIN="$BIN_DIR/VibeDisplay"
CLI_BIN="$BIN_DIR/vibedisplayctl"

rm -rf "$STAGE_DIR" "$ZIP_PATH" "$DMG_PATH"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$APP_BIN" "$APP_BUNDLE/Contents/MacOS/VibeDisplay"
cp "$CLI_BIN" "$APP_BUNDLE/Contents/MacOS/vibedisplayctl"

cat > "$APP_BUNDLE/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>VibeDisplay</string>
    <key>CFBundleIdentifier</key>
    <string>io.github.doitintuitively.vibedisplay</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>VibeDisplay</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

if [[ "$SIGN_IDENTITY" == "-" ]]; then
    codesign --force --deep --sign - "$APP_BUNDLE"
else
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP_BUNDLE/Contents/MacOS/vibedisplayctl"
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
fi

cat > "$STAGE_DIR/install.sh" << 'INSTALL'
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_APP="$SCRIPT_DIR/VibeDisplay.app"
DST_APP="/Applications/VibeDisplay.app"

if [[ ! -d "$SRC_APP" ]]; then
    echo "Error: VibeDisplay.app not found next to install.sh" >&2
    exit 1
fi

if command -v vibedisplayctl >/dev/null 2>&1; then
    vibedisplayctl quit >/dev/null 2>&1 || true
    sleep 0.5
fi
pkill -9 -x VibeDisplay >/dev/null 2>&1 || true
sleep 0.2

rm -rf "$DST_APP"
ditto "$SRC_APP" "$DST_APP"

if command -v brew >/dev/null 2>&1 && [[ -w "$(brew --prefix)/bin" ]]; then
    CLI_LINK="$(brew --prefix)/bin/vibedisplayctl"
elif [[ -w "/opt/homebrew/bin" ]]; then
    CLI_LINK="/opt/homebrew/bin/vibedisplayctl"
else
    CLI_LINK="/usr/local/bin/vibedisplayctl"
fi

if [[ -w "$(dirname "$CLI_LINK")" ]]; then
    ln -sf "$DST_APP/Contents/MacOS/vibedisplayctl" "$CLI_LINK"
    echo "Linked CLI: $CLI_LINK"
else
    echo "Note: Run the following to link vibedisplayctl into your PATH:"
    echo "  sudo ln -sf \"$DST_APP/Contents/MacOS/vibedisplayctl\" \"$CLI_LINK\""
fi

open -a "$DST_APP"
echo "Installed and launched: $DST_APP"
INSTALL
chmod +x "$STAGE_DIR/install.sh"

cp "$ROOT_DIR/LICENSE" "$STAGE_DIR/LICENSE"
cp "$ROOT_DIR/README.md" "$STAGE_DIR/README.md"

if [[ "$SIGN_IDENTITY" != "-" ]]; then
    ln -s /Applications "$STAGE_DIR/Applications"
    hdiutil create -volname "VibeDisplay v${VERSION}" -srcfolder "$STAGE_DIR" -ov -format UDZO "$DMG_PATH"
    rm -f "$STAGE_DIR/Applications"
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG_PATH"

    if [[ -n "$NOTARY_PROFILE" ]]; then
        echo "Submitting DMG for Apple notarization..."
        xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$DMG_PATH"
        xcrun stapler staple "$APP_BUNDLE"
        spctl --assess --verbose=4 --type execute "$APP_BUNDLE"
        spctl --assess --verbose=4 --type open --context context:primary-signature "$DMG_PATH"
    fi
fi

ditto -c -k --sequesterRsrc --keepParent "$STAGE_DIR" "$ZIP_PATH"

echo "Packaged release artifacts:"
ls -lh "$DIST_DIR"
shasum -a 256 "$ZIP_PATH"
if [[ -f "$DMG_PATH" ]]; then
    shasum -a 256 "$DMG_PATH"
fi
