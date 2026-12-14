#!/usr/bin/env bash
set -euo pipefail

APP_NAME="AegisDocs"
BUNDLE_ID="com.jimmyleonardo.AegisDocs"
APP_VERSION="${APP_VERSION:-1.0.0}"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"

echo "Building $APP_NAME (release)..."
cd "$ROOT_DIR"
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
BIN_PATH="$BIN_DIR/$APP_NAME"
MCP_BIN_PATH="$BIN_DIR/aegisdocs-mcp"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
if [ -f "$MCP_BIN_PATH" ]; then
    cp "$MCP_BIN_PATH" "$APP_BUNDLE/Contents/MacOS/aegisdocs-mcp"
    cp "$MCP_BIN_PATH" "$DIST_DIR/aegisdocs-mcp"
    chmod +x "$APP_BUNDLE/Contents/MacOS/aegisdocs-mcp" "$DIST_DIR/aegisdocs-mcp"
fi

# Generate AppIcon.icns
ICON_TMP="$(mktemp -d)"
ICON_PNG="$ICON_TMP/icon_1024.png"
ICONSET_DIR="$ICON_TMP/AppIcon.iconset"
mkdir -p "$ICONSET_DIR"
if swift "$ROOT_DIR/scripts/generate_icon.swift" "$ICON_PNG" >/dev/null 2>&1; then
    for sz in 16 32 64 128 256 512; do
        sips -z $sz $sz "$ICON_PNG" --out "$ICONSET_DIR/icon_${sz}x${sz}.png" >/dev/null 2>&1 || true
        sz2=$((sz * 2))
        sips -z $sz2 $sz2 "$ICON_PNG" --out "$ICONSET_DIR/icon_${sz}x${sz}@2x.png" >/dev/null 2>&1 || true
    done
    iconutil -c icns "$ICONSET_DIR" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns" >/dev/null 2>&1 || true
fi
rm -rf "$ICON_TMP"

cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleVersion</key>
    <string>$APP_VERSION</string>
    <key>CFBundleShortVersionString</key>
    <string>$APP_VERSION</string>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 Jimmy Leonardo. All rights reserved.</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>AegisDocs uses the microphone for local on-device voice dictation into your Markdown notes.</string>
    <key>NSSpeechRecognitionUsageDescription</key>
    <string>AegisDocs uses on-device speech recognition to transcribe your voice directly into Markdown notes.</string>
    <key>NSCalendarsUsageDescription</key>
    <string>AegisDocs syncs your linked tasks and meetings with Apple Calendar.</string>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>AegisDocs syncs your linked tasks and meetings with Apple Calendar.</string>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsArbitraryLoads</key>
        <true/>
    </dict>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true

echo "Built $APP_BUNDLE"
echo "Run with: open \"$APP_BUNDLE\""
