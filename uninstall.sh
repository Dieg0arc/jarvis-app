#!/bin/bash
# Quita Jarvis.app de ~/Applications y desactiva el arranque automatico.
# No toca tus datos ni el servidor de Jarvis (~/Projects/openjarvis-local).
set -euo pipefail

PLIST="$HOME/Library/LaunchAgents/local.jarvis.app.plist"
if [ -f "$PLIST" ]; then
  launchctl bootout "gui/$(id -u)" "$PLIST" 2>/dev/null || true
  rm -f "$PLIST"
  echo "Arranque automatico: DESACTIVADO"
else
  echo "Arranque automatico: ya estaba desactivado"
fi

pkill -x Jarvis 2>/dev/null || true
rm -rf "$HOME/Applications/Jarvis.app"
echo "App quitada de ~/Applications"
