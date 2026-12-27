#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' '使い方: base.sh' >&2
  exit 2
}

[ $# -eq 0 ] || usage

if json=$(gh pr view --json baseRefName 2>/dev/null); then
  ref=$(node -e 'const j=JSON.parse(require("fs").readFileSync(0,"utf8")); process.stdout.write(j.baseRefName||"")' <<<"$json")
  [ -n "$ref" ] || { printf 'PR の base.ref が取れない\n' >&2; exit 2; }
  printf '%s\n' "$ref"
  exit 0
fi

if json=$(gh repo view --json defaultBranchRef 2>/dev/null); then
  ref=$(node -e 'const j=JSON.parse(require("fs").readFileSync(0,"utf8")); process.stdout.write((j.defaultBranchRef&&j.defaultBranchRef.name)||"")' <<<"$json")
  [ -n "$ref" ] || { printf 'デフォルトブランチが取れない\n' >&2; exit 2; }
  printf '%s\n' "$ref"
  exit 0
fi

if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  ref=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)
  ref=${ref#origin/}
  if [ -n "$ref" ]; then
    printf '%s\n' "$ref"
    exit 0
  fi
fi

printf 'base ブランチが取れない\n' >&2
exit 2
