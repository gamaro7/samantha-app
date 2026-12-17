#!/bin/bash
# Looks for secrets and personal details in every file git would publish, in the whole history,
# and in commit metadata. Run it before every push. It prints where a match is, never the match.
#
# Personal search terms go in scan-terms.local.txt (ignored by git), one per line.
set -uo pipefail
cd "$(dirname "$0")/.."

GITLEAKS_VERSION=8.30.1
fail=0
problem() { echo "FOUND: $1"; fail=1; }

# --- gitleaks, pinned and checked against its published SHA-256 ---
case "$(uname -s)-$(uname -m)" in
  Darwin-arm64) asset=darwin_arm64; sum=b40ab0ae55c505963e365f271a8d3846efbc170aa17f2607f13df610a9aeb6a5 ;;
  Linux-x86_64) asset=linux_x64; sum=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb ;;
  *) echo "No pinned gitleaks for this system"; exit 2 ;;
esac
tools=.build/tools/gitleaks-$GITLEAKS_VERSION
if [ ! -x "$tools/gitleaks" ]; then
  mkdir -p "$tools"
  curl -fsSL -o "$tools/gitleaks.tar.gz" \
    "https://github.com/gitleaks/gitleaks/releases/download/v$GITLEAKS_VERSION/gitleaks_${GITLEAKS_VERSION}_$asset.tar.gz" || exit 2
  echo "$sum  $tools/gitleaks.tar.gz" | shasum -a 256 -c - >/dev/null || { echo "gitleaks checksum mismatch"; rm -rf "$tools"; exit 2; }
  tar -xzf "$tools/gitleaks.tar.gz" -C "$tools" gitleaks || exit 2
fi

has_commits=0
git rev-parse -q --verify HEAD >/dev/null && has_commits=1

# Files git tracks or would add: the ignored ones never leave this Mac.
export_dir=$(mktemp -d)
trap 'rm -rf "$export_dir"' EXIT
git ls-files -z --cached --others --exclude-standard | while IFS= read -r -d '' f; do
  [ -f "$f" ] || continue
  mkdir -p "$export_dir/$(dirname "$f")" && cp "$f" "$export_dir/$f"
done
[ -n "$(ls -A "$export_dir")" ] || { echo "No files to scan"; exit 2; }

"$tools/gitleaks" dir "$export_dir" --no-banner --redact --exit-code 1 >/dev/null 2>&1
code=$?
[ $code -eq 0 ] || problem "gitleaks, in the current files (exit $code)"
if [ $has_commits -eq 1 ]; then
  "$tools/gitleaks" git . --log-opts=--all --no-banner --redact --exit-code 1 >/dev/null 2>&1
  code=$?
  [ $code -eq 0 ] || problem "gitleaks, in the history (exit $code)"
fi

# --- personal details ---
email='[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}'
home='/(Users|home)/[A-Za-z0-9._-]+'
allowed='@users\.noreply\.github\.com|@example\.(com|org)|/Users/(runner|Shared)\b|/home/runner\b'

# Every line ever committed, without the diff markers, plus the commit messages.
history() { git log --all -p --no-color --format='commit %h%n%B' | sed 's/^[+-]//'; }

# Reads "place:line:text" and prints "place:line" when something not allowed matches.
check() { # name, pattern, grep flags
  local name=$1 pattern=$2 flags=$3 hits
  hits=$(cd "$export_dir" && grep -rInoE$flags -- "$pattern" . | grep -vE "$allowed" | cut -d: -f1,2 | sort -u)
  [ -z "$hits" ] || problem "$name in: $(echo $hits)"
  if [ $has_commits -eq 1 ]; then
    hits=$(history | grep -oE$flags -- "$pattern" | grep -cvE "$allowed")
    [ "$hits" -eq 0 ] || problem "$name in the history ($hits)"
  fi
}
check "email address" "$email" ""
check "home-folder path" "$home" ""

if [ -f scan-terms.local.txt ]; then
  n=0
  while IFS= read -r term || [ -n "$term" ]; do
    [ -n "$term" ] || continue
    n=$((n + 1))
    # The copyright line in LICENSE is the one exception.
    hits=$(cd "$export_dir" && grep -rInFi -- "$term" . | grep -v '^\./LICENSE:[0-9]*:Copyright (c)' | cut -d: -f1,2 | sort -u)
    [ -z "$hits" ] || problem "personal term $n in: $(echo $hits)"
    names=$(cd "$export_dir" && find . -iname "*$term*")
    [ -z "$names" ] || problem "personal term $n in a file name"
    if [ $has_commits -eq 1 ]; then
      hits=$(history | grep -Fi -- "$term" | grep -cvE '^Copyright \(c\)')
      [ "$hits" -eq 0 ] || problem "personal term $n in the history ($hits)"
    fi
  done < scan-terms.local.txt
  echo "Checked $n personal terms."
elif [ -z "${CI:-}" ]; then
  echo "scan-terms.local.txt is missing: add your personal search terms, one per line."
  fail=1
fi

# Commits must use a private noreply address.
if [ $has_commits -eq 1 ]; then
  bad=$(git log --all --format='%ae%n%ce' | grep -vcE '@users\.noreply\.github\.com$|^noreply@github\.com$')
  [ "$bad" -eq 0 ] || problem "commit address that is not a GitHub noreply address ($bad)"
fi

[ $fail -eq 0 ] && echo "Scan clean."
exit $fail
