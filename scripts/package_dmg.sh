#!/usr/bin/env bash
set -euo pipefail

APP_NAME="AegisDocs"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
DMG_PATH="$DIST_DIR/$APP_NAME.dmg"

# Auto-detect Developer ID Application identity unless SIGN_IDENTITY is provided
SIGN_IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ {print $2; exit}')}"
NOTARY_PROFILE="${NOTARY_PROFILE:-aegisceptor-notary}"

echo "=== 1. Building $APP_NAME.app & aegisdocs-mcp ==="
"$ROOT_DIR/scripts/build_app.sh"

echo "=== 2. Code Signing with Hardened Runtime ==="
if [ -n "$SIGN_IDENTITY" ]; then
    echo "Signing with identity: $SIGN_IDENTITY"
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP_BUNDLE/Contents/MacOS/aegisdocs-mcp"
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
    codesign --force --deep --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
    codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
else
    echo "WARNING: No 'Developer ID Application' certificate found; using ad-hoc signing."
    codesign --force --deep --sign - "$APP_BUNDLE"
fi

echo "=== 3. Creating $DMG_PATH ==="
STAGING_DIR="$(mktemp -d)"
cp -R "$APP_BUNDLE" "$STAGING_DIR/"
ln -s /Applications "$STAGING_DIR/Applications"

rm -f "$DMG_PATH"
hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH"
rm -rf "$STAGING_DIR"

if [ -n "$SIGN_IDENTITY" ]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG_PATH"
fi

echo "=== 4. Apple Notarization ==="
if [ -n "$NOTARY_PROFILE" ]; then
    echo "Submitting $DMG_PATH using notarytool keychain profile '$NOTARY_PROFILE'..."
    xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG_PATH"
    xcrun stapler staple "$APP_BUNDLE"
    spctl --assess --type open --context context:primary-signature -v "$DMG_PATH" || true
    echo "Notarization & stapling complete!"
else
    echo "Skipping notarytool submit (set NOTARY_PROFILE=<keychain-profile> to notarize automatically)."
    echo "First-time setup:"
    echo "  xcrun notarytool store-credentials \"aegisdocs-notary\" --apple-id \"YOUR_APPLE_ID\" --team-id \"YOUR_TEAM_ID\" --password \"APP_SPECIFIC_PASSWORD\""
    echo "Then run:"
    echo "  NOTARY_PROFILE=\"aegisdocs-notary\" ./scripts/package_dmg.sh"
fi

echo "=== 5. Installing to /Applications/$APP_NAME.app ==="
rm -rf "/Applications/$APP_NAME.app"
cp -R "$APP_BUNDLE" "/Applications/$APP_NAME.app"

echo "Done!"
echo "  App: /Applications/$APP_NAME.app"
echo "  DMG: $DMG_PATH"
