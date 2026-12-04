#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_BUNDLE="/Applications/VibeDisplay.app"
CLI_LINK="/opt/homebrew/bin/vibedisplayctl"

cd "$ROOT_DIR"
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
APP_BIN="$BIN_DIR/VibeDisplay"
CLI_BIN="$BIN_DIR/vibedisplayctl"

if command -v vibedisplayctl >/dev/null 2>&1; then
    vibedisplayctl quit >/dev/null 2>&1 || true
    sleep 0.5
fi
pkill -9 -x VibeDisplay >/dev/null 2>&1 || true
sleep 0.2

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$APP_BIN" "$APP_BUNDLE/Contents/MacOS/VibeDisplay"
cp "$CLI_BIN" "$APP_BUNDLE/Contents/MacOS/vibedisplayctl"

cat > "$APP_BUNDLE/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>VibeDisplay</string>
    <key>CFBundleIdentifier</key>
    <string>com.jason.vibedisplay</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>VibeDisplay</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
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

codesign --force --deep --sign - "$APP_BUNDLE"
ln -sf "$APP_BUNDLE/Contents/MacOS/vibedisplayctl" "$CLI_LINK"

echo "Built and installed:"
echo "  App: $APP_BUNDLE"
echo "  CLI: $CLI_LINK"
