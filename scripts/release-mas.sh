#!/usr/bin/env bash
set -euo pipefail

# Build, bundle, sandbox-sign, and package myShot for the Mac App Store (.pkg)
#
# Usage:
#   # 1. Local sandbox smoke test (builds with -DAPP_STORE + App Sandbox entitlements):
#   ./scripts/release-mas.sh
#
#   # 2. Production Mac App Store .pkg ready for Transporter / App Store Connect:
#   MYSHOT_MAS_APP_IDENTITY="Apple Distribution: Your Name (TEAMID)" \
#   MYSHOT_MAS_INSTALLER_IDENTITY="3rd Party Mac Developer Installer: Your Name (TEAMID)" \
#   MYSHOT_MAS_PROVISIONING_PROFILE="/path/to/myShot_MAS.provisionprofile" \
#   ./scripts/release-mas.sh v1.0.7
#
# Optional build number override (must increase for every App Store Connect upload):
#   MYSHOT_BUILD_NUMBER=13
#
# Optional validation / upload via App Store Connect API Key:
#   APPLE_API_KEY_ID="XXXX" APPLE_API_ISSUER="uuid" \
#   MYSHOT_MAS_VALIDATE=1 MYSHOT_MAS_UPLOAD=0 ./scripts/release-mas.sh v1.0.7
#   (API key file must live in ~/.appstoreconnect/private_keys/AuthKey_<ID>.p8)

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="myShot"
BUNDLE_ID="${MYSHOT_BUNDLE_ID:-io.myshot.app}"
PLIST_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT_DIR/assets/macos/Info.plist")"
PLIST_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$ROOT_DIR/assets/macos/Info.plist")"
RAW_VERSION="${1:-${MYSHOT_VERSION:-v${PLIST_VERSION}}}"
VERSION="${RAW_VERSION#v}"
BUILD_NUMBER="${MYSHOT_BUILD_NUMBER:-${PLIST_BUILD}}"
ARCH_MODE="${MYSHOT_ARCH:-universal}"
DIST_DIR="$ROOT_DIR/dist-mas"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
BASE_ENTITLEMENTS="$ROOT_DIR/assets/macos/myShot.mas.entitlements"
TEMP_ENTITLEMENTS="$DIST_DIR/myShot.mas.resolved.entitlements"

APP_IDENTITY="${MYSHOT_MAS_APP_IDENTITY:--}"
INSTALLER_IDENTITY="${MYSHOT_MAS_INSTALLER_IDENTITY:-}"
PROVISIONING_PROFILE="${MYSHOT_MAS_PROVISIONING_PROFILE:-}"

rm -rf "$DIST_DIR"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

echo "==> Building ${APP_NAME} v${VERSION} (${BUILD_NUMBER}) for Mac App Store (${ARCH_MODE}, -DAPP_STORE)..."

SWIFT_MAS_FLAGS=(-Xswiftc -DAPP_STORE)
if [ "$ARCH_MODE" = "universal" ]; then
  swift build --package-path "$ROOT_DIR" -c release --arch arm64 --arch x86_64 "${SWIFT_MAS_FLAGS[@]}"
  BIN_PATH="$(swift build --package-path "$ROOT_DIR" -c release --arch arm64 --arch x86_64 "${SWIFT_MAS_FLAGS[@]}" --show-bin-path)/myshot"
elif [ "$ARCH_MODE" = "native" ]; then
  swift build --package-path "$ROOT_DIR" -c release "${SWIFT_MAS_FLAGS[@]}"
  BIN_PATH="$(swift build --package-path "$ROOT_DIR" -c release "${SWIFT_MAS_FLAGS[@]}" --show-bin-path)/myshot"
else
  swift build --package-path "$ROOT_DIR" -c release --arch "$ARCH_MODE" "${SWIFT_MAS_FLAGS[@]}"
  BIN_PATH="$(swift build --package-path "$ROOT_DIR" -c release --arch "$ARCH_MODE" "${SWIFT_MAS_FLAGS[@]}" --show-bin-path)/myshot"
fi

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/myshot"
chmod +x "$APP_BUNDLE/Contents/MacOS/myshot"
cp "$ROOT_DIR/assets/macos/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ROOT_DIR/assets/macos/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp -R "$ROOT_DIR"/assets/macos/*.lproj "$APP_BUNDLE/Contents/Resources/"

# Compile Assets.xcassets into Assets.car when available (required by modern Mac App Store validation)
XCASSETS_DIR="$ROOT_DIR/assets/macos/Assets.xcassets"
if [ -d "$XCASSETS_DIR" ] && xcrun --find actool >/dev/null 2>&1; then
  echo "==> Compiling Assets.xcassets into Assets.car..."
  xcrun actool "$XCASSETS_DIR" \
    --compile "$APP_BUNDLE/Contents/Resources" \
    --platform macosx \
    --minimum-deployment-target 13.0 \
    --app-icon AppIcon \
    --output-partial-info-plist "$DIST_DIR/assetcatalog_generated_info.plist" >/dev/null
  /usr/libexec/PlistBuddy -c "Set :CFBundleIconName AppIcon" "$APP_BUNDLE/Contents/Info.plist" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Add :CFBundleIconName string AppIcon" "$APP_BUNDLE/Contents/Info.plist"
  rm -f "$DIST_DIR/assetcatalog_generated_info.plist"
fi

PLIST="$APP_BUNDLE/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier ${BUNDLE_ID}" "$PLIST"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "$PLIST"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD_NUMBER}" "$PLIST"

# Inject Xcode / macOS SDK metadata keys required by App Store Connect validation
set_or_add_plist_string() {
  local key="$1"
  local value="$2"
  /usr/libexec/PlistBuddy -c "Set :${key} ${value}" "$PLIST" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Add :${key} string ${value}" "$PLIST"
}

SDK_VERSION="$(xcrun --sdk macosx --show-sdk-version 2>/dev/null || true)"
SDK_BUILD="$(xcrun --sdk macosx --show-sdk-build-version 2>/dev/null || true)"
MACOS_BUILD="$(sw_vers -buildVersion 2>/dev/null || true)"
XCODE_VER_LINE="$(xcodebuild -version 2>/dev/null | head -n 1 || true)"
XCODE_BUILD_LINE="$(xcodebuild -version 2>/dev/null | sed -n '2p' || true)"

if [ -n "$SDK_VERSION" ]; then
  set_or_add_plist_string "DTPlatformName" "macosx"
  set_or_add_plist_string "DTPlatformVersion" "$SDK_VERSION"
  set_or_add_plist_string "DTSDKName" "macosx${SDK_VERSION}"
fi
if [ -n "$SDK_BUILD" ]; then
  set_or_add_plist_string "DTPlatformBuild" "$SDK_BUILD"
  set_or_add_plist_string "DTSDKBuild" "$SDK_BUILD"
fi
if [ -n "$MACOS_BUILD" ]; then
  set_or_add_plist_string "BuildMachineOSBuild" "$MACOS_BUILD"
fi
if [[ "$XCODE_VER_LINE" =~ Xcode[[:space:]]+([0-9]+)\.([0-9]+)(\.([0-9]+))? ]]; then
  XCODE_MAJOR="${BASH_REMATCH[1]}"
  XCODE_MINOR="${BASH_REMATCH[2]}"
  XCODE_PATCH="${BASH_REMATCH[4]:-0}"
  DTXCODE="$(printf "%02d%d%d" "$XCODE_MAJOR" "$XCODE_MINOR" "$XCODE_PATCH")"
  set_or_add_plist_string "DTXcode" "$DTXCODE"
fi
if [[ "$XCODE_BUILD_LINE" =~ Build\ version[[:space:]]+([A-Za-z0-9]+) ]]; then
  set_or_add_plist_string "DTXcodeBuild" "${BASH_REMATCH[1]}"
fi

cp "$BASE_ENTITLEMENTS" "$TEMP_ENTITLEMENTS"

# Embed provisioning profile and merge Team/App ID entitlements when provided
if [ -n "$PROVISIONING_PROFILE" ]; then
  if [ ! -f "$PROVISIONING_PROFILE" ]; then
    echo "Error: Provisioning profile not found at $PROVISIONING_PROFILE" >&2
    exit 1
  fi
  echo "==> Embedding provisioning profile: ${PROVISIONING_PROFILE}"
  cp "$PROVISIONING_PROFILE" "$APP_BUNDLE/Contents/embedded.provisionprofile"

  PROFILE_PLIST="$DIST_DIR/profile.plist"
  security cms -D -i "$PROVISIONING_PROFILE" > "$PROFILE_PLIST"
  TEAM_ID="$(/usr/libexec/PlistBuddy -c 'Print :TeamIdentifier:0' "$PROFILE_PLIST" 2>/dev/null || true)"
  PROFILE_APP_ID="$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.application-identifier' "$PROFILE_PLIST" 2>/dev/null || true)"
  rm -f "$PROFILE_PLIST"

  if [ -n "$TEAM_ID" ]; then
    /usr/libexec/PlistBuddy -c "Add :com.apple.developer.team-identifier string ${TEAM_ID}" "$TEMP_ENTITLEMENTS"
    APP_ID="${PROFILE_APP_ID:-${TEAM_ID}.${BUNDLE_ID}}"
    # Replace wildcard suffix if profile uses a wildcard app ID
    if [[ "$APP_ID" == *".*" ]]; then
      APP_ID="${TEAM_ID}.${BUNDLE_ID}"
    fi
    /usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string ${APP_ID}" "$TEMP_ENTITLEMENTS"
  fi
fi

echo "==> Signing ${APP_NAME}.app with App Sandbox entitlements (identity: '${APP_IDENTITY}')..."
if [ "$APP_IDENTITY" = "-" ]; then
  codesign --force --deep --entitlements "$TEMP_ENTITLEMENTS" --sign - --identifier "$BUNDLE_ID" "$APP_BUNDLE"
else
  codesign --force --deep --options runtime --timestamp \
    --entitlements "$TEMP_ENTITLEMENTS" \
    --sign "$APP_IDENTITY" \
    --identifier "$BUNDLE_ID" \
    "$APP_BUNDLE"
fi

echo "==> Verifying codesign signature and sandbox entitlements..."
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
codesign -d --entitlements - --xml "$APP_BUNDLE" 2>/dev/null | grep -q "com.apple.security.app-sandbox" \
  || { echo "Error: App Sandbox entitlement missing after codesign!" >&2; exit 1; }

PKG_PATH="$DIST_DIR/${APP_NAME}-${RAW_VERSION}-mas-${ARCH_MODE}.pkg"
if [ -n "$INSTALLER_IDENTITY" ]; then
  echo "==> Packaging Mac App Store installer: ${PKG_PATH}"
  productbuild \
    --component "$APP_BUNDLE" /Applications \
    --sign "$INSTALLER_IDENTITY" \
    "$PKG_PATH"
  pkgutil --check-signature "$PKG_PATH"

  if [ "${MYSHOT_MAS_VALIDATE:-0}" = "1" ] && [ -n "${APPLE_API_KEY_ID:-}" ] && [ -n "${APPLE_API_ISSUER:-}" ]; then
    echo "==> Validating ${PKG_PATH} with App Store Connect..."
    xcrun altool --validate-app -f "$PKG_PATH" -t macos \
      --apiKey "$APPLE_API_KEY_ID" --apiIssuer "$APPLE_API_ISSUER"
  fi

  if [ "${MYSHOT_MAS_UPLOAD:-0}" = "1" ] && [ -n "${APPLE_API_KEY_ID:-}" ] && [ -n "${APPLE_API_ISSUER:-}" ]; then
    echo "==> Uploading ${PKG_PATH} to App Store Connect..."
    xcrun altool --upload-app -f "$PKG_PATH" -t macos \
      --apiKey "$APPLE_API_KEY_ID" --apiIssuer "$APPLE_API_ISSUER"
  fi
else
  echo "==> Local sandbox smoke-test bundle ready (no MYSHOT_MAS_INSTALLER_IDENTITY set; skipped .pkg)."
fi

rm -f "$TEMP_ENTITLEMENTS"

echo "==> Mac App Store artifacts ready in ${DIST_DIR}:"
ls -lh "$DIST_DIR"
