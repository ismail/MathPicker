#!/usr/bin/env bash
set -euo pipefail

CERT_NAME="${1:-MathPicker Local Dev}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -v -p codesigning "$KEYCHAIN" 2>/dev/null | grep -Fq "\"$CERT_NAME\""; then
    echo "Code-signing identity '$CERT_NAME' already exists."
    exit 0
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

cat > "$TMP_DIR/cert.cfg" <<EOF
[req]
distinguished_name = dn
x509_extensions = codesign_ext
prompt = no

[dn]
CN = $CERT_NAME

[codesign_ext]
basicConstraints = critical, CA:FALSE
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
subjectKeyIdentifier = hash
EOF

echo "Generating 10-year self-signed code-signing certificate '$CERT_NAME'..."
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes \
    -keyout "$TMP_DIR/key.pem" \
    -out "$TMP_DIR/cert.pem" \
    -days 3650 \
    -config "$TMP_DIR/cert.cfg" >/dev/null 2>&1

PASS="mathpicker-local-import"
/usr/bin/openssl pkcs12 -export \
    -inkey "$TMP_DIR/key.pem" \
    -in "$TMP_DIR/cert.pem" \
    -passout "pass:$PASS" \
    -out "$TMP_DIR/identity.p12" >/dev/null 2>&1

echo "Importing identity into login keychain..."
security import "$TMP_DIR/identity.p12" \
    -k "$KEYCHAIN" \
    -P "$PASS" \
    -T /usr/bin/codesign \
    -T /usr/bin/security >/dev/null

echo "Marking certificate trusted for code signing (macOS may prompt for keychain password)..."
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$TMP_DIR/cert.pem"

echo "Verified identities:"
security find-identity -v -p codesigning "$KEYCHAIN" | grep -F "\"$CERT_NAME\"" || true
