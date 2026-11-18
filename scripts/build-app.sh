#!/bin/bash
# Compila Dictador y crea build/Dictador.app
#
# Variables opcionales:
#   VERSION            versión visible (por defecto: la del último tag git, o 0.0.0-dev)
#   BUILD_NUMBER       número de compilación (por defecto: nº de commits)
#   BUNDLE_ID          identificador (por defecto io.github.dictador.Dictador)
#   SIGN_IDENTITY      identidad de firma, p. ej. "Developer ID Application: Nombre (TEAMID)".
#                      Sin ella se firma «ad hoc» (-), suficiente para uso local.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)}"
VERSION="${VERSION:-0.0.0-dev}"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
BUNDLE_ID="${BUNDLE_ID:-io.github.dictador.Dictador}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

echo "▸ Compilando Dictador $VERSION ($BUILD_NUMBER)"
swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)"

APP="build/Dictador.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Dictador" "$APP/Contents/MacOS/Dictador"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp -R Resources/*.lproj "$APP/Contents/Resources/"   # traducciones (en, es)
# Recursos de las dependencias (p. ej. configuraciones del tokenizador)
for b in "$BIN"/*.bundle; do [ -e "$b" ] && cp -R "$b" "$APP/Contents/Resources/"; done
sed -e "s/__BUNDLE_ID__/$BUNDLE_ID/" -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD_NUMBER/" \
    Resources/Info.plist > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

echo "▸ Firmando ($([ "$SIGN_IDENTITY" = "-" ] && echo "ad hoc" || echo "$SIGN_IDENTITY"))"
if [ "$SIGN_IDENTITY" = "-" ]; then
  codesign --force --sign - --identifier "$BUNDLE_ID" \
           --entitlements Resources/Dictador.entitlements "$APP"
else
  codesign --force --sign "$SIGN_IDENTITY" --identifier "$BUNDLE_ID" --options runtime --timestamp \
           --entitlements Resources/Dictador.entitlements "$APP"
fi
codesign --verify --strict "$APP"
echo "✓ $APP"
