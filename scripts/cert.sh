#!/bin/bash
set -euo pipefail
name="${1:-Samantha Local Signing}"

if security find-identity -v -p codesigning | grep -qF "\"$name\""; then
  echo "\"$name\" is ready."
  exit 0
fi

source "$(dirname "$0")/identity.sh"
make_identity "$name" 2048 3650

security import "$work/identity.p12" -P "$password" -T /usr/bin/codesign >/dev/null
echo "macOS now asks for your password, to trust this certificate for code signing only."
security add-trusted-cert -r trustRoot -p codeSign "$work/cert.pem"
security find-identity -v -p codesigning | grep -F "\"$name\""
