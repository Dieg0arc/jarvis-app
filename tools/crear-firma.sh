#!/bin/bash
# Crea (una sola vez) el certificado «Jarvis Local» para firmar la app siempre con la misma identidad.
# Sin él, cada compilación cambia la huella de la app y macOS vuelve a pedir TODOS los permisos
# (calendario, recordatorios, micrófono, dictado, automatización).
# El certificado es solo de este Mac: no sirve para nada fuera de aquí.
set -euo pipefail
if security find-identity -p codesigning | grep -q '"Jarvis Local"'; then echo "Ya existe el certificado «Jarvis Local»."; exit 0; fi
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
cat > "$T/cs.cnf" <<'CNF'
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = Jarvis Local
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$T/key.pem" -out "$T/cert.pem" -days 3650 -config "$T/cs.cnf" 2>/dev/null
# Formato antiguo del .p12: el llavero de macOS no lee el de OpenSSL 3 por defecto.
openssl pkcs12 -export -inkey "$T/key.pem" -in "$T/cert.pem" -out "$T/j.p12" -passout pass:jarvis \
  -certpbe PBE-SHA1-3DES -keypbe PBE-SHA1-3DES -macalg sha1
security import "$T/j.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P jarvis -T /usr/bin/codesign
echo "Listo: certificado «Jarvis Local» creado."
