#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
[ $# -eq 3 ] || [ $# -eq 4 ] || { printf '使い方: prepare.sh <課題> <コミットかブランチ、作業中のものは .> <まだ無いフォルダ> [先の課題を終えたフォルダ]\n' >&2; exit 2; }
task=$1
version=$2
target=$3
[ ! -e "$target" ] || { printf '%s は既にある\n' "$target" >&2; exit 2; }
parent=$(mkdir -p "$(dirname "$target")" && cd "$(dirname "$target")" && pwd -P)
case "$parent/" in "$(cd "$root" && pwd -P)"/*) printf 'リポジトリの外に作る\n' >&2; exit 2 ;; esac

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/skills"
if [ "$version" = . ]; then
  (cd "$root" && git ls-files -z -co --exclude-standard | while IFS= read -r -d '' file; do
    [ ! -e "$file" ] || printf '%s\0' "$file"
  done | tar --null -T - -cf -) | tar -xf - -C "$work/skills"
else
  commit=$(git -C "$root" rev-parse --verify --quiet "$version^{commit}") || { printf '版が見つからない: %s\n' "$version" >&2; exit 2; }
  git -C "$root" archive "$commit" | tar -xf - -C "$work/skills"
fi

content=$(cd "$work/skills" && find . \( -path './*/skills/*' -o -path './pr-*/pr-*.md' \) ! -path './.*/*' -type f | LC_ALL=C sort | while IFS= read -r file; do
  printf '%s %s\n' "$(git hash-object --no-filters "$file")" "$file"
done | git hash-object --stdin)
if [ $# -eq 4 ] && [ "$(cat "$4/content.txt" 2>/dev/null)" != "$content" ]; then
  printf '%s は、違う版で用意したフォルダである\n' "$4" >&2
  exit 2
fi

SKILLS_SOURCE=$work/skills "$root/.cursor/skills/verify-skills/scripts/sample.sh" "$task" "$target" "${@:4}"
printf '%s\n' "$content" >"$target/content.txt"
