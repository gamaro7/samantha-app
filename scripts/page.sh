#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

repository="$1"
owner="$(tr '[:upper:]' '[:lower:]' <<< "${repository%%/*}")"
holder="$(sed -n 's/^Copyright (c) [0-9]* //p' LICENSE | tr '[:upper:]' '[:lower:]')"

if [[ "$owner" == "$holder" ]]; then
  echo "https://samantha-mac.github.io/remote/"
else
  echo "https://$owner.github.io/${repository#*/}/remote/"
fi
