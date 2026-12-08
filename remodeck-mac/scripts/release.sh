#!/usr/bin/env bash
# Build, sign (Developer ID), notarize and staple RemoDeck for Mac as a DMG.
# Usage: scripts/release.sh <version> <build-number>
#   The build number is required (no default) and should increase with every release.
# Resume after a notary timeout (keeps the existing build; no build number needed):
#   NOTARY_APP_ID=<submission-id> scripts/release.sh <version>
# Output: <repo>/dist/RemoDeck-<version>.dmg
set -euo pipefail

usage() { echo "usage: scripts/release.sh <version> <build-number>" >&2; exit 2; }
VERSION="${1:-}"
BUILD_NUMBER="${2:-}"
[[ -n "$VERSION" ]] || usage
if [[ -z "${NOTARY_APP_ID:-}" ]]; then
  [[ "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]] || usage
fi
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
NOTARY=(--key "$KEY_PATH" --key-id "$KEY_ID" --issuer "$ISSUER")
# First submissions for a new Developer ID can take hours; wait up to 12h.
wait_accepted() {
  local log="$BUILD/notary-$2.log"
  xcrun notarytool wait "$1" "${NOTARY[@]}" --timeout 12h | tee "$log"
  grep -q "status: Accepted" "$log" || {
    echo "error: notarization of $2 not accepted (id $1)" >&2
    xcrun notarytool log "$1" "${NOTARY[@]}" >&2 || true
    exit 1
  }
}
notarize() {
  local id
  id=$(xcrun notarytool submit "$1" "${NOTARY[@]}" --output-format json | python3 -c 'import json,sys;print(json.load(sys.stdin)["id"])')
  echo "notary submission for $(basename "$1"): $id"
  wait_accepted "$id" "$(basename "$1")"
}

cd "$HERE"
APP="$BUILD/export/RemoDeck.app"
if [[ -n "${NOTARY_APP_ID:-}" ]]; then
  [[ -d "$APP" ]] || { echo "error: no previous build at $APP" >&2; exit 1; }
  echo "==> Resume: waiting for app notarization $NOTARY_APP_ID"
  wait_accepted "$NOTARY_APP_ID" RemoDeck.zip
else
rm -rf "$BUILD" && mkdir -p "$BUILD" "$DIST"
xcodegen generate --quiet

echo "==> Archive (universal)"
xcodebuild archive -project RemoDeck.xcodeproj -scheme RemoDeck -configuration Release \
  -archivePath "$BUILD/RemoDeck.xcarchive" -destination "generic/platform=macOS" \
  MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO -quiet

echo "==> Export (Developer ID)"
xcodebuild -exportArchive -archivePath "$BUILD/RemoDeck.xcarchive" \
  -exportOptionsPlist "$HERE/scripts/ExportOptions.plist" -exportPath "$BUILD/export" -quiet
codesign --verify --deep --strict --verbose=2 "$APP"

echo "==> Notarize app"
ditto -c -k --keepParent "$APP" "$BUILD/RemoDeck.zip"
notarize "$BUILD/RemoDeck.zip"
fi
xcrun stapler staple "$APP"

mkdir -p "$DIST"
echo "==> DMG"
STAGE="$BUILD/dmg"
rm -rf "$STAGE" && mkdir -p "$STAGE" && cp -R "$APP" "$STAGE/" && ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname RemoDeck -srcfolder "$STAGE" -format UDZO -ov "$DMG" >/dev/null
codesign --sign "$IDENTITY" --timestamp "$DMG"

echo "==> Notarize DMG"
notarize "$DMG"
xcrun stapler staple "$DMG"

spctl -a -vvv -t install "$DMG"
echo "done: $DMG"
