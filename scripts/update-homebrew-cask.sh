#!/usr/bin/env bash
set -euo pipefail

# Update Casks/myshot.rb (and emit dist/myshot.rb) with version and SHA256 checksums from dist/SHA256SUMS.txt
# Usage:
#   ./scripts/update-homebrew-cask.sh v1.0.1

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
# Default to the version in Info.plist so the script never falls back to a stale hardcoded release.
PLIST_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT_DIR/assets/macos/Info.plist")"
RAW_VERSION="${1:-${MYSHOT_VERSION:-v${PLIST_VERSION}}}"
VERSION="${RAW_VERSION#v}"
DIST_DIR="$ROOT_DIR/dist"
SUMS_FILE="$DIST_DIR/SHA256SUMS.txt"
CASK_FILE="$ROOT_DIR/Casks/myshot.rb"

ARM_DMG="myShot-${RAW_VERSION}-macos-arm64.dmg"
UNI_DMG="myShot-${RAW_VERSION}-macos-universal.dmg"

SHA_ARM=":no_check"
SHA_INTEL=":no_check"

if [ -f "$SUMS_FILE" ]; then
  FOUND_ARM="$(awk -v f="$ARM_DMG" '$2 == f { print $1 }' "$SUMS_FILE" || true)"
  FOUND_UNI="$(awk -v f="$UNI_DMG" '$2 == f { print $1 }' "$SUMS_FILE" || true)"
  if [ -n "$FOUND_ARM" ]; then
    SHA_ARM="\"${FOUND_ARM}\""
  fi
  if [ -n "$FOUND_UNI" ]; then
    SHA_INTEL="\"${FOUND_UNI}\""
  fi
fi

mkdir -p "$(dirname "$CASK_FILE")"
cat > "$CASK_FILE" <<EOF
cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "${VERSION}"
  sha256 arm:   ${SHA_ARM},
         intel: ${SHA_INTEL}

  url "https://github.com/xmllein/myShot/releases/download/v#{version}/myShot-v#{version}-macos-#{arch}.dmg"
  name "myShot"
  desc "Fast, lightweight, local-first macOS screenshot, annotation, pin, OCR, and recording suite"
  homepage "https://github.com/xmllein/myShot"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :ventura"

  app "myShot.app"

  zap trash: [
    "~/Library/Application Support/io.myshot.myShot",
    "~/Library/Preferences/io.myshot.app.plist",
  ]
end
EOF

if [ -d "$DIST_DIR" ]; then
  cp "$CASK_FILE" "$DIST_DIR/myshot.rb"
fi

echo "==> Updated Homebrew Cask formula: ${CASK_FILE} (version ${VERSION})"
