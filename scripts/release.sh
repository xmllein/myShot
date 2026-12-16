#!/usr/bin/env bash
set -euo pipefail

# Build, bundle, sign, notarize, and package myShot for macOS GitHub Releases (.dmg + .zip + SHA256SUMS)
# Usage:
#   ./scripts/release.sh v1.0.3
#   MYSHOT_ARCH=arm64 ./scripts/release.sh v1.0.3
#   MYSHOT_ARCH=universal MYSHOT_CLEAN_DIST=0 ./scripts/release.sh v1.0.3
#
# Developer ID Signing & Notarization (optional, enabled via env vars):
#   MYSHOT_CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
#   Notarization credential options (pick one):
#     1. Keychain profile (recommended locally):
#        MYSHOT_NOTARY_PROFILE="myshot-notary"
#        (created via: xcrun notarytool store-credentials "myshot-notary" --apple-id ... --team-id ... --password ...)
#     2. Apple ID + App-Specific Password (CI / GitHub Actions):
#        APPLE_ID="..." APPLE_TEAM_ID="..." APPLE_APP_SPECIFIC_PASSWORD="..."
#     3. App Store Connect API Key:
#        APPLE_API_KEY_PATH="/path/to/AuthKey_XXXX.p8" APPLE_API_KEY_ID="XXXX" APPLE_API_ISSUER="uuid"

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="myShot"
BUNDLE_ID="io.myshot.app"
# Default to the version in Info.plist so the script never falls back to a stale hardcoded release.
PLIST_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT_DIR/assets/macos/Info.plist")"
RAW_VERSION="${1:-${MYSHOT_VERSION:-v${PLIST_VERSION}}}"
VERSION="${RAW_VERSION#v}"
ARCH_MODE="${MYSHOT_ARCH:-universal}"
CLEAN_DIST="${MYSHOT_CLEAN_DIST:-1}"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
DMG_STAGING="$DIST_DIR/dmg-staging"
ENTITLEMENTS_PATH="$ROOT_DIR/assets/macos/myShot.entitlements"

if [ "$CLEAN_DIST" = "1" ]; then
  rm -rf "$DIST_DIR"
else
  rm -rf "$APP_BUNDLE" "$DMG_STAGING"
fi
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

echo "==> Building ${APP_NAME} v${VERSION} (${ARCH_MODE})..."

if [ "$ARCH_MODE" = "universal" ]; then
  swift build --package-path "$ROOT_DIR" -c release --arch arm64 --arch x86_64
  BIN_PATH="$(swift build --package-path "$ROOT_DIR" -c release --arch arm64 --arch x86_64 --show-bin-path)/myshot"
elif [ "$ARCH_MODE" = "native" ]; then
  swift build --package-path "$ROOT_DIR" -c release
  BIN_PATH="$(swift build --package-path "$ROOT_DIR" -c release --show-bin-path)/myshot"
else
  swift build --package-path "$ROOT_DIR" -c release --arch "$ARCH_MODE"
  BIN_PATH="$(swift build --package-path "$ROOT_DIR" -c release --arch "$ARCH_MODE" --show-bin-path)/myshot"
fi

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/myshot"
chmod +x "$APP_BUNDLE/Contents/MacOS/myshot"
cp "$ROOT_DIR/assets/macos/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ROOT_DIR/assets/macos/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp -R "$ROOT_DIR/assets/macos/en.lproj" "$ROOT_DIR/assets/macos/zh-Hans.lproj" "$APP_BUNDLE/Contents/Resources/"

# Sync bundle version with release tag
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "$APP_BUNDLE/Contents/Info.plist"

# Codesign (supports Developer ID Application cert or ad-hoc '-')
SIGN_IDENTITY="${MYSHOT_CODESIGN_IDENTITY:--}"
echo "==> Signing ${APP_NAME}.app with identity '${SIGN_IDENTITY}'..."
if [ "$SIGN_IDENTITY" = "-" ]; then
  codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP_BUNDLE"
else
  codesign --force --deep --options runtime --timestamp \
    --entitlements "$ENTITLEMENTS_PATH" \
    --sign "$SIGN_IDENTITY" \
    --identifier "$BUNDLE_ID" \
    "$APP_BUNDLE"
  echo "==> Verifying codesign signature..."
  codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
fi

# Resolve optional notarization mode
NOTARY_ARGS=()
if [ "$SIGN_IDENTITY" != "-" ]; then
  if [ -n "${MYSHOT_NOTARY_PROFILE:-}" ]; then
    NOTARY_ARGS=(--keychain-profile "$MYSHOT_NOTARY_PROFILE")
  elif [ -n "${APPLE_API_KEY_PATH:-}" ] && [ -n "${APPLE_API_KEY_ID:-}" ] && [ -n "${APPLE_API_ISSUER:-}" ]; then
    NOTARY_ARGS=(--key "$APPLE_API_KEY_PATH" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER")
  elif [ -n "${APPLE_ID:-}" ] && [ -n "${APPLE_TEAM_ID:-}" ] && [ -n "${APPLE_APP_SPECIFIC_PASSWORD:-}" ]; then
    NOTARY_ARGS=(--apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_SPECIFIC_PASSWORD")
  fi
fi

ARCHIVE_BASE="${APP_NAME}-${RAW_VERSION}-macos-${ARCH_MODE}"
ZIP_PATH="$DIST_DIR/${ARCHIVE_BASE}.zip"
DMG_PATH="$DIST_DIR/${ARCHIVE_BASE}.dmg"

echo "==> Creating ZIP archive: ${ZIP_PATH}"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

if [ "${#NOTARY_ARGS[@]}" -gt 0 ]; then
  echo "==> Submitting ${APP_NAME}.app ZIP to Apple Notary Service..."
  xcrun notarytool submit "$ZIP_PATH" "${NOTARY_ARGS[@]}" --wait

  echo "==> Stapling notarization ticket to ${APP_NAME}.app..."
  xcrun stapler staple "$APP_BUNDLE"
  xcrun stapler validate "$APP_BUNDLE"

  echo "==> Re-packing stapled ${APP_NAME}.app into ZIP..."
  rm -f "$ZIP_PATH"
  ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

  echo "==> Assessing Gatekeeper acceptance for ${APP_NAME}.app..."
  spctl --assess --type execute --verbose=2 "$APP_BUNDLE"
fi

echo "==> Creating DMG installer: ${DMG_PATH}"
mkdir -p "$DMG_STAGING"
cp -R "$APP_BUNDLE" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"
hdiutil create \
  -volname "${APP_NAME} ${RAW_VERSION}" \
  -srcfolder "$DMG_STAGING" \
  -ov \
  -format UDZO \
  "$DMG_PATH"
rm -rf "$DMG_STAGING"

if [ "$SIGN_IDENTITY" != "-" ]; then
  echo "==> Signing DMG installer: ${DMG_PATH}"
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG_PATH"
fi

if [ "${#NOTARY_ARGS[@]}" -gt 0 ]; then
  echo "==> Submitting DMG to Apple Notary Service..."
  xcrun notarytool submit "$DMG_PATH" "${NOTARY_ARGS[@]}" --wait

  echo "==> Stapling notarization ticket to DMG..."
  xcrun stapler staple "$DMG_PATH"
  xcrun stapler validate "$DMG_PATH"
fi

echo "==> Generating SHA256 checksums..."
(
  cd "$DIST_DIR"
  shopt -s nullglob
  FILES=( *.dmg *.zip )
  shasum -a 256 "${FILES[@]}" > SHA256SUMS.txt
)

echo "==> Release artifacts ready in ${DIST_DIR}:"
ls -lh "$DIST_DIR"/*.dmg "$DIST_DIR"/*.zip "$DIST_DIR/SHA256SUMS.txt"
