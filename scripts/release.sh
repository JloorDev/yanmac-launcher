#!/bin/bash
# Genera YanMacLauncher.dmg. Sin variables solo compila y empaqueta (sin firmar). - JloorDev
#   SIGN_ID="Developer ID Application: Nombre (TEAMID)"  -> firma app y dmg
#   NOTARY_PROFILE=nombre-del-perfil                     -> notariza y engrapa
#     (perfil creado antes con: xcrun notarytool store-credentials nombre-del-perfil)
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${OUT:-build}"
rm -rf "$OUT/dd" "$OUT/dmg"; mkdir -p "$OUT/dmg"

xcodebuild -project YanMacLauncher.xcodeproj -scheme YanMacLauncher -configuration Release \
  -destination 'platform=macOS' -derivedDataPath "$OUT/dd" build
APP="$OUT/dd/Build/Products/Release/YanMacLauncher.app"
cp -R "$APP" "$OUT/dmg/"
ln -s /Applications "$OUT/dmg/Applications"

if [ -n "${SIGN_ID:-}" ]; then
  codesign --force --deep --options runtime --timestamp --sign "$SIGN_ID" "$OUT/dmg/YanMacLauncher.app"
fi

DMG="$OUT/YanMacLauncher.dmg"
rm -f "$DMG"
hdiutil create -volname "YanMac Launcher" -srcfolder "$OUT/dmg" -ov -format UDZO "$DMG"

if [ -n "${SIGN_ID:-}" ]; then codesign --sign "$SIGN_ID" --timestamp "$DMG"; fi
if [ -n "${NOTARY_PROFILE:-}" ]; then
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG"
fi
echo "Listo: $DMG"
