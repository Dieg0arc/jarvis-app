#!/bin/bash
# Compila la app y la empaqueta como Jarvis.app (firma ad-hoc, solo para este Mac).
# Uso: ./build.sh          -> construye Jarvis.app en esta carpeta
#      ./build.sh --run    -> construye y la abre
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="Jarvis.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Jarvis "$APP/Contents/MacOS/Jarvis"
cp Info.plist "$APP/Contents/Info.plist"
[ -f AppIcon.icns ] && cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns" || true

codesign --force --sign - "$APP" >/dev/null 2>&1
codesign --verify "$APP" && echo "Firma ad-hoc OK"
echo "Construida: $(pwd)/$APP"

if [ "${1:-}" = "--run" ]; then
  open "$APP"
fi
