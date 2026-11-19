#!/bin/bash
# Compila Dictator y crea build/Dictator.app
#
# Firma local estable (recomendado para desarrollar): ver «Compilar desde el código» en el README.
#
# Variables opcionales:
#   VERSION            versión visible (por defecto: la del último tag git, o 0.0.0-dev)
#   BUILD_NUMBER       número de compilación (por defecto: nº de commits)
#   BUNDLE_ID          identificador (por defecto io.github.dictator.Dictator)
#   SIGN_IDENTITY      identidad de firma, p. ej. "Developer ID Application: Nombre (TEAMID)".
#                      Sin ella se firma «ad hoc» (-), suficiente para uso local.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)}"
VERSION="${VERSION:-0.0.0-dev}"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
BUNDLE_ID="${BUNDLE_ID:-io.github.dictator.Dictator}"
# Sin SIGN_IDENTITY: si existe el certificado local «Dictator Local Signing» se usa
# (firma estable: macOS conserva los permisos entre compilaciones); si no, ad hoc.
if [ -z "${SIGN_IDENTITY:-}" ]; then
  if security find-certificate -c "Dictator Local Signing" >/dev/null 2>&1; then
    SIGN_IDENTITY="Dictator Local Signing"
  else
    SIGN_IDENTITY="-"
  fi
fi

echo "▸ Compilando Dictator $VERSION ($BUILD_NUMBER)"
swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)"

APP="build/Dictator.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Dictator" "$APP/Contents/MacOS/Dictator"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp -R Resources/*.lproj "$APP/Contents/Resources/"   # traducciones (en, es)
# Recursos de las dependencias (p. ej. configuraciones del tokenizador)
for b in "$BIN"/*.bundle; do [ -e "$b" ] && cp -R "$b" "$APP/Contents/Resources/"; done
sed -e "s/__BUNDLE_ID__/$BUNDLE_ID/" -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD_NUMBER/" \
    Resources/Info.plist > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

echo "▸ Firmando ($([ "$SIGN_IDENTITY" = "-" ] && echo "ad hoc" || echo "$SIGN_IDENTITY"))"
if [[ "$SIGN_IDENTITY" != *"Developer ID"* ]]; then
  # ad hoc o certificado local: sin hardened runtime ni sello de tiempo
  codesign --force --sign "$SIGN_IDENTITY" --identifier "$BUNDLE_ID" \
           --entitlements Resources/Dictator.entitlements "$APP"
else
  codesign --force --sign "$SIGN_IDENTITY" --identifier "$BUNDLE_ID" --options runtime --timestamp \
           --entitlements Resources/Dictator.entitlements "$APP"
fi
codesign --verify --strict "$APP"
echo "✓ $APP"
