#!/usr/bin/env bash
set -euo pipefail

# Build, bundle, sign, and package myShot for macOS GitHub Releases (.dmg + .zip + SHA256SUMS)
# Usage:
#   ./scripts/release.sh v1.0.0
#   MYSHOT_ARCH=arm64 ./scripts/release.sh v1.0.0
#   MYSHOT_ARCH=universal MYSHOT_CLEAN_DIST=0 ./scripts/release.sh v1.0.0

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="myShot"
BUNDLE_ID="io.myshot.app"
RAW_VERSION="${1:-${MYSHOT_VERSION:-v0.3.1}}"
VERSION="${RAW_VERSION#v}"
ARCH_MODE="${MYSHOT_ARCH:-universal}"
CLEAN_DIST="${MYSHOT_CLEAN_DIST:-1}"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
DMG_STAGING="$DIST_DIR/dmg-staging"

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

# Sync bundle version with release tag
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "$APP_BUNDLE/Contents/Info.plist"

# Codesign (supports Developer ID Application cert or ad-hoc '-')
SIGN_IDENTITY="${MYSHOT_CODESIGN_IDENTITY:--}"
echo "==> Signing ${APP_NAME}.app with identity '${SIGN_IDENTITY}'..."
if [ "$SIGN_IDENTITY" = "-" ]; then
  codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP_BUNDLE"
else
  codesign --force --deep --options runtime --timestamp --sign "$SIGN_IDENTITY" --identifier "$BUNDLE_ID" "$APP_BUNDLE"
fi

ARCHIVE_BASE="${APP_NAME}-${RAW_VERSION}-macos-${ARCH_MODE}"
ZIP_PATH="$DIST_DIR/${ARCHIVE_BASE}.zip"
DMG_PATH="$DIST_DIR/${ARCHIVE_BASE}.dmg"

echo "==> Creating ZIP archive: ${ZIP_PATH}"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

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

echo "==> Generating SHA256 checksums..."
(
  cd "$DIST_DIR"
  shopt -s nullglob
  FILES=( *.dmg *.zip )
  shasum -a 256 "${FILES[@]}" > SHA256SUMS.txt
)

echo "==> Release artifacts ready in ${DIST_DIR}:"
ls -lh "$DIST_DIR"/*.dmg "$DIST_DIR"/*.zip "$DIST_DIR/SHA256SUMS.txt"
