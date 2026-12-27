#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' '使い方: comment.sh <番号> <commit_id> <本文のファイル | ->' >&2
  exit 2
}

[ $# -eq 3 ] || usage
number=$1
commit=$2
src=$3
printf '%s\n' "$number" | LC_ALL=C grep -Eq '^[0-9]+$' || usage
[ -n "$commit" ] || usage

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
if [ "$src" = - ]; then
  body=$(cat)
else
  [ -r "$src" ] || { printf '%s が読めない\n' "$src" >&2; exit 2; }
  body=$(cat "$src")
fi

"$here/check-comment.sh" - <<<"$body"

gh api -X POST "repos/{owner}/{repo}/pulls/${number}/reviews" \
  -f commit_id="$commit" \
  -f event=COMMENT \
  -f body="$body"
