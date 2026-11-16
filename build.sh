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

# Firma con el certificado fijo «Jarvis Local» (creado una vez en este Mac, ver tools/crear-firma.sh): así macOS reconoce
# siempre la misma app y NO vuelve a pedir permisos en cada instalación. Sin ese certificado cae a firma ad-hoc.
if security find-identity -p codesigning 2>/dev/null | grep -q '"Jarvis Local"'; then SIGN="Jarvis Local"; else SIGN="-"; fi
codesign --force --sign "$SIGN" "$APP" >/dev/null 2>&1
codesign --verify "$APP" && echo "Firma OK ($([ "$SIGN" = "-" ] && echo "ad-hoc: los permisos se pedirán de nuevo en cada instalación" || echo "Jarvis Local: los permisos se conservan"))"
echo "Construida: $(pwd)/$APP"

if [ "${1:-}" = "--run" ]; then
  open "$APP"
fi
