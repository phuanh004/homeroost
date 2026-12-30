#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

bad="$(git ls-files --cached --others --exclude-standard | grep -iE '\.(deb|ipa|dylib|tbd|o|a|dmg|pkg|app|i64|idb|gzf)(/|$)|decompiled|class-dump' || true)"
if [[ -n "$bad" ]]; then
  echo "These files are not allowed:" >&2
  echo "$bad" >&2
  exit 1
fi

number='#[0-9]{1,5}([^0-9A-Za-z]|$)'
issue_refs="$(
  git grep -InE "//.*${number}" -- '*.swift' '*.m' '*.rs' || true
  git grep -InE "(^|[[:space:]])#.*${number}" -- '*.sh' '*.pl' '*.yml' Makefile ':!.github/ISSUE_TEMPLATE' || true
)"
if [[ -n "$issue_refs" ]]; then
  echo "Issue numbers belong in commits and pull requests, not code comments:" >&2
  echo "$issue_refs" >&2
  exit 1
fi

for script in scripts/*.sh; do
  bash -n "$script"
done
echo "Repository check passed."
