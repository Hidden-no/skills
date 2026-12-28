#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' '使い方: size.sh [base]' >&2
  exit 2
}

[ $# -le 1 ] || usage

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

resolve_ref() {
  local name=$1
  case $name in
    origin/*|refs/*)
      if git rev-parse --verify --quiet "$name^{commit}" >/dev/null; then
        printf '%s\n' "$name"
        return 0
      fi
      return 1
      ;;
  esac
  if git rev-parse --verify --quiet "origin/$name^{commit}" >/dev/null; then
    printf '%s\n' "origin/$name"
    return 0
  fi
  if git rev-parse --verify --quiet "$name^{commit}" >/dev/null; then
    printf '%s\n' "$name"
    return 0
  fi
  return 1
}

has_pr() {
  local err
  err=$(mktemp)
  if gh pr view --json number >/dev/null 2>"$err"; then
    rm -f "$err"
    return 0
  fi
  if printf '%s\n' "$(cat "$err")" | LC_ALL=C grep -Eqi 'no pull requests found|no open pull requests|Could not find pull request'; then
    rm -f "$err"
    return 1
  fi
  cat "$err" >&2
  rm -f "$err"
  printf 'PR の有無が取れない\n' >&2
  exit 2
}

infer_lower() {
  local current default best best_count ref name count tip
  current=$(git rev-parse --abbrev-ref HEAD)
  default=$("$here/base.sh")
  best=
  best_count=
  while IFS= read -r ref; do
    [ -n "$ref" ] || continue
    name=${ref#origin/}
    [ "$name" = "$current" ] && continue
    [ "$name" = HEAD ] && continue
    [ "$ref" = "origin/$current" ] && continue
    [ "$ref" = origin ] && continue
    tip=$(git rev-parse --verify --quiet "$ref^{commit}") || continue
    git merge-base --is-ancestor "$tip" HEAD || continue
    [ "$tip" = "$(git rev-parse HEAD)" ] && continue
    count=$(git rev-list --count "$tip"..HEAD)
    [ "$count" -gt 0 ] || continue
    if [ -z "$best_count" ] || [ "$count" -lt "$best_count" ]; then
      best=$name
      best_count=$count
    elif [ "$count" -eq "$best_count" ] && [ "$name" != "$default" ] && [ "$best" = "$default" ]; then
      best=$name
    fi
  done < <(git for-each-ref --format='%(refname:short)' refs/heads refs/remotes/origin)
  default_tip=$(resolve_ref "$default") || default_tip=
  default_count=
  if [ -n "$default_tip" ]; then
    default_count=$(git rev-list --count "$default_tip"..HEAD)
  fi
  if [ -n "$best" ] && [ "$best" != "$default" ] && [ -n "$default_count" ] && [ "$best_count" -lt "$default_count" ]; then
    printf '%s\n' "$best"
    return 0
  fi
  printf '%s\n' "$default"
}

if [ $# -eq 1 ]; then
  base_ref=$1
else
  if has_pr; then
    base_ref=$("$here/base.sh")
  else
    base_ref=$(infer_lower)
  fi
fi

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
