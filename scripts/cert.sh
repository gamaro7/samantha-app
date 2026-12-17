#!/bin/bash
# Makes a signing certificate that exists only on this Mac. With the same certificate on every build, macOS keeps
# the permissions you gave the app. It isn't an Apple certificate and proves nothing to anyone else.
#
# macOS asks for your password once, to trust the certificate for code signing. The private key stays in your
# login keychain and is never written to the repo.
set -euo pipefail
name="${1:-Samantha Local Signing}"

if security find-identity -v -p codesigning | grep -qF "\"$name\""; then
  echo "\"$name\" is ready."
  exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
chmod 700 "$work"
password=$(openssl rand -hex 16)
cat > "$work/request.cnf" <<CONF
[req]
distinguished_name = subject
x509_extensions = signing
prompt = no
[subject]
CN = $name
[signing]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CONF
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$work/request.cnf" \
  -keyout "$work/key.pem" -out "$work/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -name "$name" -inkey "$work/key.pem" -in "$work/cert.pem" \
  -out "$work/identity.p12" -passout "pass:$password"

# Only codesign may use the key without asking.
security import "$work/identity.p12" -P "$password" -T /usr/bin/codesign >/dev/null
echo "macOS now asks for your password, to trust this certificate for code signing only."
security add-trusted-cert -r trustRoot -p codeSign "$work/cert.pem"
security find-identity -v -p codesigning | grep -F "\"$name\""
