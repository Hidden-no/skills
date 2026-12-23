#!/usr/bin/env bash
set -euo pipefail

die() {
  printf 'publish.sh: %s\n' "$1" >&2
  exit 1
}

[ $# -ge 2 ] || die '使い方: publish.sh <全体の題> <画像か GIF>=<題>...'
title=$1
shift

dir=.github/pr-media
branch=$(git symbolic-ref --quiet --short HEAD) || die 'ブランチの上で実行する'
default=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD || true)
case "$branch" in
  main | master | "${default#origin/}") die "$branch には置かない。PR のブランチで実行する" ;;
esac
head=$(git rev-parse HEAD)
! git rev-parse --quiet --verify "$head:$dir" >/dev/null || die "$dir が既に git にある。消してから実行する"

slug=$(git config --get remote.origin.url | sed -E 's#/*$##; s#\.git$##; s#^.*[/:]([^/:]+/[^/:]+)$#\1#')
sign=()
[ "$(git config --type=bool commit.gpgsign || true)" != true ] || sign=(-S)

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export GIT_INDEX_FILE=$work/index
git read-tree "$head"

put() {
  git update-index --add --cacheinfo "100644,$(git hash-object -w --no-filters -- "$1"),$dir/$2"
}

printf '# %s\n' "$title" >"$work/README.md"
n=0
shots=()
for arg in "$@"; do
  file=$arg
  caption=
  if [ ! -f "$file" ] && [[ $arg == *=* ]]; then
    file=${arg%%=*}
    caption=${arg#*=}
  fi
  [ -f "$file" ] || die "ファイルが無い: $file"
  [[ $caption == *[![:space:]]* ]] || die "題が無い: $file（<ファイル>=<どの画面で何をしているか> と書く）"
  ext=$(printf '%s' "${file##*.}" | tr '[:upper:]' '[:lower:]')
  case "$ext" in
    png | jpg | jpeg | gif | webp) ;;
    *) die "md の中で表示できない形式: $file（png、jpg、gif、webp にする。動画は GIF にする）" ;;
  esac
  n=$((n + 1))
  name=$(printf '%02d.%s' "$n" "$ext")
  put "$file" "$name"
  printf '\n## %s\n' "$caption" >>"$work/README.md"
  alt=$(printf '%s' "$caption" | tr -d '[]')
  printf '\n![%s](%s)\n' "$alt" "$name" >>"$work/README.md"
  shots+=("$caption" "$alt" "$name")
done
put "$work/README.md" README.md

added=$(git commit-tree ${sign[@]+"${sign[@]}"} -p "$head" -m 'chore: PR からリンクする画面を置く（次のコミットで消す）' "$(git write-tree)")
removed=$(git commit-tree ${sign[@]+"${sign[@]}"} -p "$added" -m 'chore: PR からリンクした画面を消す' "$head^{tree}")
unset GIT_INDEX_FILE

git push origin "$removed:refs/heads/$branch" >&2
git update-ref "refs/heads/$branch" "$removed" "$head"
printf '#### %s\n\n![%s](https://github.com/'"$slug/raw/$added/$dir"'/%s)\n\n' "${shots[@]}"
printf '[%s](https://github.com/%s/blob/%s/%s/README.md)\n' "$(printf '%s' "$title" | tr -d '[]')" "$slug" "$added" "$dir"
