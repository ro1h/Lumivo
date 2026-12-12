#!/bin/bash
# Turns a built Lumivo.app into a self-contained, signed app and a DMG.
#
#   scripts/release/package-macos.sh <build-dir> <qt-root> <version> <out-dir>
#
# Signing, all optional (without them the app is ad-hoc signed: it runs, but
# Gatekeeper asks the user to confirm the first launch via right-click > Open):
#   MACOS_SIGN_IDENTITY   "Developer ID Application: Name (TEAMID)", already in the keychain
#   MACOS_NOTARY_APPLE_ID, MACOS_NOTARY_TEAM_ID, MACOS_NOTARY_PASSWORD (app-specific password)
set -euo pipefail
BUILD=$1; QT=$2; VERSION=$3; OUT=$4
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
APP="$BUILD/macos/Lumivo.app"
[ -d "$APP" ] || { echo "no $APP" >&2; exit 1; }
mkdir -p "$OUT"
STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/Lumivo.app"
APP="$STAGE/Lumivo.app"

# Licences travel inside the app and next to it in the DMG.
for f in LICENSE NOTICE.md THIRD_PARTY_NOTICES.md; do
  [ -f "$ROOT/$f" ] && cp "$ROOT/$f" "$APP/Contents/Resources/"
done
# The AI model's licence (BSD-3-Clause) ships with the model.
if [ -d "$APP/Contents/Resources/models" ]; then
  mkdir -p "$APP/Contents/Resources/licenses"
  cp "$ROOT/third_party/realesrgan/LICENSE" "$APP/Contents/Resources/licenses/Real-ESRGAN_BSD-3-Clause.txt"
fi

# Qt frameworks and QML plugins into the bundle: users need no Qt, Homebrew or Xcode.
"$QT/bin/macdeployqt" "$APP" -qmldir="$ROOT/qml" -always-overwrite -verbose=1

# Native arm64 only.
lipo -archs "$APP/Contents/MacOS/Lumivo" | grep -qx arm64 || { echo "Lumivo is not arm64-only" >&2; exit 1; }

if [ -n "${MACOS_SIGN_IDENTITY:-}" ]; then
  codesign --force --deep --options runtime --timestamp \
    --entitlements "$ROOT/macos/Lumivo.entitlements" -s "$MACOS_SIGN_IDENTITY" "$APP"
else
  # Ad-hoc: required on Apple Silicon for any code to run at all.
  codesign --force --deep --entitlements "$ROOT/macos/Lumivo.entitlements" -s - "$APP"
fi
codesign --verify --deep --strict "$APP"

DMG="$OUT/Lumivo-v$VERSION-macOS-arm64.dmg"
DMGROOT=$(mktemp -d)
cp -R "$APP" "$DMGROOT/"
ln -s /Applications "$DMGROOT/Applications"
for f in LICENSE NOTICE.md; do [ -f "$ROOT/$f" ] && cp "$ROOT/$f" "$DMGROOT/"; done
rm -f "$DMG"
hdiutil create -volname "Lumivo $VERSION" -srcfolder "$DMGROOT" -fs HFS+ -format UDZO "$DMG"

if [ -n "${MACOS_SIGN_IDENTITY:-}" ]; then
  codesign --force --timestamp -s "$MACOS_SIGN_IDENTITY" "$DMG"
  if [ -n "${MACOS_NOTARY_APPLE_ID:-}" ] && [ -n "${MACOS_NOTARY_TEAM_ID:-}" ] && [ -n "${MACOS_NOTARY_PASSWORD:-}" ]; then
    xcrun notarytool submit "$DMG" --apple-id "$MACOS_NOTARY_APPLE_ID" --team-id "$MACOS_NOTARY_TEAM_ID" \
      --password "$MACOS_NOTARY_PASSWORD" --wait
    xcrun stapler staple "$DMG"
  fi
fi
shasum -a 256 "$DMG" | tee "$DMG.sha256"
echo "$DMG"
