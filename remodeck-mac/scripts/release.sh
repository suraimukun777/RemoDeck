#!/usr/bin/env bash
# Build, sign (Developer ID), notarize and staple RemoDeck for Mac as a DMG.
# Usage: scripts/release.sh <version> [build-number]
# Output: <repo>/dist/RemoDeck-<version>.dmg
set -euo pipefail

VERSION="${1:?usage: release.sh <version> [build-number]}"
BUILD_NUMBER="${2:-1}"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
BUILD="$HERE/build/release"
DIST="$REPO/dist"
DMG="$DIST/RemoDeck-$VERSION.dmg"
IDENTITY="Developer ID Application"
CONFIG="$HOME/.blitz/asc-agent/config.json"

security find-identity -v -p codesigning | grep -q "Developer ID Application: .*(N9DQ8RB7VC)" || {
  echo "error: no 'Developer ID Application' identity for team N9DQ8RB7VC in the keychain" >&2
  echo "Create one in Xcode > Settings > Accounts > Manage Certificates (Account Holder only)." >&2
  exit 1
}

# Notary credentials come from the ASC API key config (never printed).
read -r KEY_ID ISSUER KEY_PATH < <(python3 -c '
import json, os, sys
c = json.load(open(sys.argv[1]))
print(c["key_id"], c["issuer_id"], os.path.expanduser(c["private_key_path"]))' "$CONFIG")
notarize() {
  xcrun notarytool submit "$1" --key "$KEY_PATH" --key-id "$KEY_ID" --issuer "$ISSUER" --wait --timeout 30m \
    | tee "$BUILD/notary-$(basename "$1").log"
  grep -q "status: Accepted" "$BUILD/notary-$(basename "$1").log" || { echo "error: notarization failed for $1" >&2; exit 1; }
}

rm -rf "$BUILD" && mkdir -p "$BUILD" "$DIST"
cd "$HERE"
xcodegen generate --quiet

echo "==> Archive (universal)"
xcodebuild archive -project RemoDeck.xcodeproj -scheme RemoDeck -configuration Release \
  -archivePath "$BUILD/RemoDeck.xcarchive" -destination "generic/platform=macOS" \
  MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO -quiet

echo "==> Export (Developer ID)"
xcodebuild -exportArchive -archivePath "$BUILD/RemoDeck.xcarchive" \
  -exportOptionsPlist "$HERE/scripts/ExportOptions.plist" -exportPath "$BUILD/export" -quiet
APP="$BUILD/export/RemoDeck.app"
codesign --verify --deep --strict --verbose=2 "$APP"

echo "==> Notarize app"
ditto -c -k --keepParent "$APP" "$BUILD/RemoDeck.zip"
notarize "$BUILD/RemoDeck.zip"
xcrun stapler staple "$APP"

echo "==> DMG"
STAGE="$BUILD/dmg"
mkdir -p "$STAGE" && cp -R "$APP" "$STAGE/" && ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname RemoDeck -srcfolder "$STAGE" -format UDZO -ov "$DMG" >/dev/null
codesign --sign "$IDENTITY" --timestamp "$DMG"

echo "==> Notarize DMG"
notarize "$DMG"
xcrun stapler staple "$DMG"

spctl -a -vvv -t install "$DMG"
echo "done: $DMG"
