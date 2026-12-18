#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
name="Samantha Release Signing"

if gh secret list --json name -q '.[].name' | grep -qx RELEASE_CERTIFICATE; then
  echo "The project already has its certificate. A new one would make everyone who installed Samantha allow it again."
  exit 1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
chmod 700 "$work"
password=$(openssl rand -hex 24)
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
/usr/bin/openssl req -x509 -newkey rsa:3072 -nodes -days 7300 -config "$work/request.cnf" \
  -keyout "$work/key.pem" -out "$work/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -name "$name" -inkey "$work/key.pem" -in "$work/cert.pem" \
  -out "$work/identity.p12" -passout "pass:$password"

base64 -i "$work/identity.p12" | gh secret set RELEASE_CERTIFICATE
printf '%s' "$password" | gh secret set RELEASE_CERTIFICATE_PASSWORD
cp "$work/cert.pem" Support/release-certificate.pem
/usr/bin/openssl x509 -in Support/release-certificate.pem -noout -subject -fingerprint -sha256
