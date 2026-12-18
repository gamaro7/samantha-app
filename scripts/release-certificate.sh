#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
name="Samantha Release Signing"

if gh secret list --json name -q '.[].name' | grep -qx RELEASE_CERTIFICATE; then
  echo "The project already has its certificate. A new one would make everyone who installed Samantha allow it again."
  exit 1
fi

source scripts/identity.sh
make_identity "$name" 3072 7300

base64 -i "$work/identity.p12" | gh secret set RELEASE_CERTIFICATE
printf '%s' "$password" | gh secret set RELEASE_CERTIFICATE_PASSWORD
cp "$work/cert.pem" Support/release-certificate.pem
/usr/bin/openssl x509 -in Support/release-certificate.pem -noout -subject -fingerprint -sha256
