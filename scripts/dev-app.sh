#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="myShot"
BUNDLE_ID="io.myshot.app"
BUILD_CONFIG="${MYSHOT_BUILD_CONFIG:-debug}"
APP_BUNDLE="$ROOT_DIR/.build/${BUILD_CONFIG}/${APP_NAME}.app"

echo "==> Building pure Swift myShot (${BUILD_CONFIG})..."
swift build --package-path "$ROOT_DIR" -c "$BUILD_CONFIG"

BIN_PATH="$(swift build --package-path "$ROOT_DIR" -c "$BUILD_CONFIG" --show-bin-path)/myshot"

echo "==> Stopping previous myShot instances (if any)..."
pkill -9 -x myshot 2>/dev/null || true
sleep 0.2

echo "==> Assembling ${APP_BUNDLE}..."
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/myshot"
cp "$ROOT_DIR/assets/macos/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ROOT_DIR/assets/macos/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp -R "$ROOT_DIR/assets/macos/en.lproj" "$ROOT_DIR/assets/macos/zh-Hans.lproj" "$APP_BUNDLE/Contents/Resources/"

SIGN_IDENTITY="${MYSHOT_CODESIGN_IDENTITY:--}"
if [ "$SIGN_IDENTITY" = "-" ] && security find-identity -v -p codesigning 2>/dev/null | grep -q '"myShot Dev"'; then
    SIGN_IDENTITY="myShot Dev"
fi

echo "==> Signing ${APP_NAME}.app with identity '${SIGN_IDENTITY}' (${BUNDLE_ID})..."
codesign --force --deep --sign "$SIGN_IDENTITY" --identifier "$BUNDLE_ID" "$APP_BUNDLE"

echo "==> Launching ${APP_NAME}.app..."
open "$APP_BUNDLE"
ls -lh "$APP_BUNDLE/Contents/MacOS/myshot"
echo "Done: $APP_BUNDLE"
