#!/bin/bash
# Create a self-signed code signing certificate "CaptureBatch Local Signing" in the login keychain (run once).
#
# Ad-hoc signing makes the app's identity its binary hash (cdhash), which changes on every build, so macOS
# forgets the Screen Recording permission. Signing with a fixed certificate makes the identity
# "bundle ID + certificate", which survives rebuilds and updates. It does NOT remove the Gatekeeper warning
# (that needs a paid Developer ID + notarization). Back the certificate up: see docs/RELEASING.md.
#
# Remove: security delete-identity -c "CaptureBatch Local Signing" ~/Library/Keychains/login.keychain-db
set -euo pipefail

NAME="CaptureBatch Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
# A .p12 written by Homebrew OpenSSL 3/4 fails to import ("MAC verification failed"); use the system LibreSSL.
OPENSSL=/usr/bin/openssl

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
    echo "already exists: $NAME"; exit 0
fi

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF

"$OPENSSL" req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -config "$TMP/cert.cnf" 2>/dev/null
"$OPENSSL" pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
    -name "$NAME" -out "$TMP/id.p12" -passout pass:capturebatch 2>/dev/null
security import "$TMP/id.p12" -k "$KEYCHAIN" -P capturebatch -T /usr/bin/codesign >/dev/null
echo "created: $NAME"
