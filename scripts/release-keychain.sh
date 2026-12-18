#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
keychain="$RUNNER_TEMP/release.keychain-db"
identity="$RUNNER_TEMP/release.p12"
password=$(openssl rand -hex 24)
trap 'rm -f "$identity"' EXIT

printf '%s' "$RELEASE_CERTIFICATE" | base64 --decode > "$identity"
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$identity" -k "$keychain" -P "$RELEASE_CERTIFICATE_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain" $(security list-keychains -d user | tr -d '"')
sudo security add-trusted-cert -d -r trustRoot -p codeSign -k /Library/Keychains/System.keychain Support/release-certificate.pem
security find-identity -v -p codesigning "$keychain" | grep -F '"Samantha Release Signing"'
