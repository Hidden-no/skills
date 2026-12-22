#!/usr/bin/env bash
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
base=$(git merge-base "${1:-origin/main}" HEAD)
mainline=$(git rev-list --first-parent "$base")

pr_of() {
  local sha=$1 merge
  if grep -q "^$sha" <<<"$mainline"; then
    git log -1 --format='%h %s' "$sha"
    return
  fi
  merge=$(git rev-list --ancestry-path --first-parent --merges --reverse "$sha..$base" | head -1)
  if [ -n "$merge" ]; then
    git log -1 --format='%h %s' "$merge"
  else
    git log -1 --format='%h %s' "$sha"
  fi
}

git diff -U0 "$base" HEAD | awk '
  /^--- / { file = ($2 == "/dev/null") ? "" : substr($2, 3); next }
  /^@@ / {
    if (file == "") next
    split($2, old, ",")
    start = substr(old[1], 2); count = (2 in old) ? old[2] : 1
    if (count > 0) print file "\t" start "\t" count
  }' | while IFS=$'\t' read -r file start count; do
    git blame -w -M -C -l -s -L "$start,+$count" "$base" -- "$file" | cut -d' ' -f1 | tr -d '^'
  done | sort -u | while read -r sha; do
    pr_of "$sha"
  done | sort -u
