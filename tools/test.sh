#!/bin/bash
# Corre las pruebas automáticas de la lógica (JarvisCore). No toca Recordatorios, ni el modelo, ni la voz.
# Con solo las "Command Line Tools" (sin Xcode) hay que indicarle dónde está el marco de pruebas.
set -euo pipefail
cd "$(dirname "$0")/.."
D="$(xcode-select -p)/Library/Developer"
if [ -d "$D/Frameworks/Testing.framework" ]; then
  exec swift test -Xswiftc -F"$D/Frameworks" -Xlinker -F"$D/Frameworks" \
       -Xlinker -rpath -Xlinker "$D/Frameworks" -Xlinker -rpath -Xlinker "$D/usr/lib" "$@"
fi
exec swift test "$@"
