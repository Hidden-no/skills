#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' '使い方: size.sh [base]' >&2
  exit 2
}

[ $# -le 1 ] || usage

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
if [ $# -eq 1 ]; then
  base_ref=$1
else
  base_ref=$("$here/base.sh")
fi

resolve_ref() {
  local name=$1
  if git rev-parse --verify --quiet "$name^{commit}" >/dev/null; then
    printf '%s\n' "$name"
    return 0
  fi
  if git rev-parse --verify --quiet "origin/$name^{commit}" >/dev/null; then
    printf '%s\n' "origin/$name"
    return 0
  fi
  return 1
}

cd "$(git rev-parse --show-toplevel)"
resolved=$(resolve_ref "$base_ref") || { printf '%s が見つからない\n' "$base_ref" >&2; exit 2; }
fork=$(git merge-base "$resolved" HEAD) || { printf '%s との分かれ目が見つからない\n' "$resolved" >&2; exit 2; }

excludes=(
  ':!*.md'
  ':!*.png' ':!*.jpg' ':!*.jpeg' ':!*.gif' ':!*.webp' ':!*.svg' ':!*.ico'
  ':!*.mp4' ':!*.webm' ':!*.mov'
  ':!package-lock.json' ':!yarn.lock' ':!pnpm-lock.yaml' ':!Cargo.lock' ':!poetry.lock'
  ':!Gemfile.lock' ':!go.sum' ':!composer.lock' ':!Pipfile.lock'
  ':!dist' ':!dist/**' ':!build' ':!build/**' ':!coverage' ':!coverage/**'
  ':!.next' ':!.next/**' ':!out' ':!out/**'
)

L=0
while IFS=$'\t' read -r added deleted path; do
  [ -n "${path:-}" ] || continue
  if [ "$added" != - ]; then
    L=$((L + added + deleted))
  fi
done < <(git -c core.quotePath=false diff --numstat "$fork" HEAD -- "${excludes[@]}")

limit=400
over=0
[ "$L" -gt "$limit" ] && over=1

printf 'base=%s\n' "$base_ref"
printf 'L=%s\n' "$L"
printf 'limit=%s\n' "$limit"
printf 'over=%s\n' "$over"

[ "$over" -eq 0 ]
