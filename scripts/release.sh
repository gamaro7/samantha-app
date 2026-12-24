#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

version="${1:-}"
stop() { echo "$1"; exit 1; }

[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || stop "Give the version: make release V=1.2.3"
[[ -z "$(git status --porcelain)" ]] || stop "Commit or remove every change first."
[[ "$(git rev-parse --abbrev-ref HEAD)" == main ]] || stop "Release from main."
git fetch --quiet origin main
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || stop "Push main first, so the tag is on what GitHub has."

last="$(git describe --tags --abbrev=0 --match 'v*')"
! git rev-parse --quiet --verify "refs/tags/v$version" > /dev/null || stop "v$version already exists."
[[ "$(printf '%s\n%s\n' "${last#v}" "$version" | sort -V | tail -1)" == "$version" ]] || stop "v$version isn't newer than $last."
app=(Sources/Samantha Sources/SamanthaApp Sources/SamanthaBrain Sources/SamanthaControl Sources/SamanthaCore Sources/SamanthaRemote Sources/SamanthaSession
    Sources/SamanthaSpeech Sources/SamanthaUpdate Sources/samantha-guard Sources/samantha-remote Sources/samantha-voice docs/remote/link.js Support Profiles Package.swift Package.resolved
    ':!Support/Bench-Info.plist' ':!Support/Fixture-Info.plist' ':!Support/Browser-Info.plist')
! git diff --quiet "$last" HEAD -- "${app[@]}" || stop "The app's code hasn't changed since $last, so there is nothing to release."
[[ "$(cat .build/e2e-passed 2> /dev/null)" == "$(git rev-parse HEAD)" ]] || stop "make e2e hasn't passed on this commit. Run it with nothing uncommitted."

make test
make scan
git tag -a "v$version" -m "Samantha $version"
git push origin "v$version"
echo "Tagged v$version. GitHub builds the draft release. Publish it once its notes are written."
