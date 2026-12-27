#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' \
    '使い方: measure.sh <base> [--since <commit>] [--deep] [--small-lines <n>] [--small-files <n>] [--large-lines <n>] [--important <pathspec>]...' >&2
  exit 2
}

[ $# -ge 1 ] || usage
base_ref=$1
shift

since=
deep=0
small_lines=80
small_files=5
large_lines=400
important=()

need_num() {
  printf '%s\n' "$1" | LC_ALL=C grep -Eq '^[0-9]+$' || usage
}

while [ $# -gt 0 ]; do
  case $1 in
    --since) [ $# -ge 2 ] || usage; since=$2; shift 2 ;;
    --deep) deep=1; shift ;;
    --small-lines) [ $# -ge 2 ] || usage; need_num "$2"; small_lines=$2; shift 2 ;;
    --small-files) [ $# -ge 2 ] || usage; need_num "$2"; small_files=$2; shift 2 ;;
    --large-lines) [ $# -ge 2 ] || usage; need_num "$2"; large_lines=$2; shift 2 ;;
    --important) [ $# -ge 2 ] || usage; important+=("$2"); shift 2 ;;
    *) usage ;;
  esac
done

cd "$(git rev-parse --show-toplevel)"
fork=$(git merge-base "$base_ref" HEAD) || { printf '%s との分かれ目が見つからない\n' "$base_ref" >&2; exit 2; }
head=$(git rev-parse HEAD)
from=$fork
if [ -n "$since" ]; then
  git rev-parse --verify --quiet "$since^{commit}" >/dev/null || { printf '%s が見つからない\n' "$since" >&2; exit 2; }
  git merge-base --is-ancestor "$since" HEAD || { printf '%s は HEAD の祖先ではない\n' "$since" >&2; exit 2; }
  from=$(git rev-parse "$since")
fi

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
F=0
while IFS=$'\t' read -r added deleted path; do
  [ -n "${path:-}" ] || continue
  F=$((F + 1))
  if [ "$added" != - ]; then
    L=$((L + added + deleted))
  fi
done < <(git -c core.quotePath=false diff --numstat "$from" HEAD -- "${excludes[@]}")

important_hit=0
if [ ${#important[@]} -gt 0 ]; then
  if [ -n "$(git -c core.quotePath=false diff --name-only "$from" HEAD -- "${important[@]}")" ]; then
    important_hit=1
  fi
fi

if [ "$L" -eq 0 ]; then
  stage=S0
elif [ "$deep" -eq 1 ] || [ "$L" -gt "$large_lines" ]; then
  stage=S3
elif [ "$important_hit" -eq 1 ] && { [ "$L" -gt "$small_lines" ] || [ "$F" -gt "$small_files" ]; }; then
  stage=S3
elif [ "$L" -gt "$small_lines" ] || [ "$F" -gt "$small_files" ] || [ "$important_hit" -eq 1 ]; then
  stage=S2
else
  stage=S1
fi

docs_only=1
changed=0
while IFS= read -r path; do
  [ -n "${path:-}" ] || continue
  changed=1
  case $path in
    *.md|*.png|*.jpg|*.jpeg|*.gif|*.webp|*.svg|*.ico) ;;
    *) docs_only=0 ;;
  esac
done < <(git -c core.quotePath=false diff --name-only --no-renames "$fork" HEAD)
[ "$changed" -eq 1 ] || docs_only=0

if [ "$docs_only" -eq 1 ]; then
  next=no-review
elif [ "$stage" = S0 ]; then
  next=checks
else
  next=review
fi

printf 'fork=%s\n' "$fork"
printf 'head=%s\n' "$head"
printf 'from=%s\n' "$from"
printf 'since=%s\n' "${since:+$from}"
printf 'L=%s\n' "$L"
printf 'F=%s\n' "$F"
printf 'important=%s\n' "$important_hit"
printf 'deep=%s\n' "$deep"
printf 'docs_only=%s\n' "$docs_only"
printf 'stage=%s\n' "$stage"
printf 'next=%s\n' "$next"
