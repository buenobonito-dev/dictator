#!/bin/bash
# Empaqueta build/Dictator.app en build/Dictator-<versión>.dmg
# y, si hay credenciales, lo notariza.
#
# Notarización (opcional) — necesita la app firmada con Developer ID y:
#   NOTARY_APPLE_ID        tu Apple ID
#   NOTARY_TEAM_ID         tu Team ID
#   NOTARY_PASSWORD        contraseña específica de app (appleid.apple.com)
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Dictator.app"
[ -d "$APP" ] || { echo "Primero ejecuta scripts/build-app.sh"; exit 1; }
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
DMG="build/Dictator-$VERSION.dmg"

STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Dictator" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
rm -rf "$STAGE"

if [ -n "${SIGN_IDENTITY:-}" ] && [ "$SIGN_IDENTITY" != "-" ]; then
  codesign --force --sign "$SIGN_IDENTITY" --timestamp "$DMG"
fi

if [ -n "${NOTARY_APPLE_ID:-}" ] && [ -n "${NOTARY_TEAM_ID:-}" ] && [ -n "${NOTARY_PASSWORD:-}" ]; then
  echo "▸ Notarizando (puede tardar unos minutos)…"
  xcrun notarytool submit "$DMG" --apple-id "$NOTARY_APPLE_ID" --team-id "$NOTARY_TEAM_ID" \
        --password "$NOTARY_PASSWORD" --wait
  xcrun stapler staple "$DMG"
fi
echo "✓ $DMG"
