#!/bin/bash
# Instala Jarvis.app en ~/Applications (sin sudo).
# Uso: ./install.sh                -> construye e instala
#      ./install.sh --login-item   -> ademas la abre sola cada vez que inicias sesion
# Para quitar todo: ./uninstall.sh
set -euo pipefail
cd "$(dirname "$0")"

./build.sh

DEST="$HOME/Applications"
mkdir -p "$DEST"
pkill -x Jarvis 2>/dev/null || true
sleep 1
rm -rf "$DEST/Jarvis.app"
cp -R Jarvis.app "$DEST/Jarvis.app"
if security find-identity -p codesigning 2>/dev/null | grep -q '"Jarvis Local"'; then SIGN="Jarvis Local"; else SIGN="-"; fi
codesign --force --sign "$SIGN" "$DEST/Jarvis.app" >/dev/null 2>&1
echo "Instalada: $DEST/Jarvis.app"

if [ "${1:-}" = "--login-item" ]; then
  PLIST="$HOME/Library/LaunchAgents/local.jarvis.app.plist"
  mkdir -p "$HOME/Library/LaunchAgents"
  cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>local.jarvis.app</string>
	<key>ProgramArguments</key>
	<array>
		<string>/usr/bin/open</string>
		<string>$DEST/Jarvis.app</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
</dict>
</plist>
EOF
  plutil -lint "$PLIST" >/dev/null
  launchctl bootout "gui/$(id -u)" "$PLIST" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$PLIST"
  echo "Arranque automatico: ACTIVADO (se abre al iniciar sesion)"
else
  echo "Arranque automatico: no activado (usa --login-item para activarlo)"
fi
