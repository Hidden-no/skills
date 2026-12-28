#!/usr/bin/env bash
set -euo pipefail

[ $# -eq 2 ] || { printf '使い方: uncovered.sh <base> <lcov のファイル>\n' >&2; exit 2; }
[ -s "$2" ] || { printf '%s が無いか、空\n' "$2" >&2; exit 2; }
base=$(git merge-base "$1" HEAD) || { printf '%s との分かれ目が見つからない\n' "$1" >&2; exit 2; }

top=$(git rev-parse --show-toplevel)
prefix=$(git rev-parse --show-prefix)
work=$(mktemp -d)
trap 'rm -rf "${work:?}"' EXIT
export LC_ALL=C

awk -v top="$top/" -v prefix="$prefix" -v OFS='\t' '
  { sub(/\r$/, "") }
  /^SF:/ {
    path = substr($0, 4)
    if (index(path, top) == 1) path = substr(path, length(top) + 1)
    else if (path !~ /^\//) { sub(/^\.\//, "", path); path = prefix path }
    while (match(path, /[^\/]+\/\.\.\//)) path = substr(path, 1, RSTART - 1) substr(path, RSTART + RLENGTH)
    print path, 0, 0
  }
  /^DA:/ { split(substr($0, 4), part, ","); print path, part[1], part[2] }
' "$2" >"$work/hits"
[ -s "$work/hits" ] || { printf '%s は lcov ではない\n' "$2" >&2; exit 2; }

cd "$top"
{
  git -c core.quotePath=false diff --no-ext-diff --no-color --src-prefix=a/ --dst-prefix=b/ -M -U0 "$base" -- |
    awk -v OFS='\t' '
      /^diff --git / { path = ""; head = 1 }
      head && /^\+\+\+ b\// { path = substr($0, 7); sub(/\t$/, "", path) }
      /^@@ / {
        head = 0
        split($3, part, ",")
        count = part[2] == "" ? 1 : part[2]
        if (path != "" && count > 0) print path, substr(part[1], 2), count
      }'
  git -c core.quotePath=false ls-files --others --exclude-standard |
    while IFS= read -r path; do printf '%s\t1\t%s\n' "$path" "$(awk 'END { print NR }' "$path")"; done
} >"$work/changed"

awk -F '\t' '
  function kind(path) { return match(path, /\.[^.\/]+$/) ? substr(path, RSTART) : "" }
  function is_test(path) { return path ~ /(^|\/)(__tests__|tests?|specs?|e2e)\/|[._-](test|spec)\.[^\/]+$|(^|\/)test_[^\/]+$|Tests?\.[^.\/]+$/ }
  function flush() {
    if (from) { print path ":" (from == to ? from : from "-" to); found = 1 }
    from = 0
  }
  NR == FNR {
    seen[$1] = 1
    kinds[kind($1)] = 1
    if ($2) { known[$1, $2] = 1; hits[$1, $2] += $3 }
    next
  }
  is_test($1) { next }
  !($1 in seen) {
    if (kind($1) != "" && (kind($1) in kinds) && !told[$1]++) { print $1 ": どのテストも読み込んでいない"; found = 1 }
    next
  }
  {
    path = $1
    for (line = $2; line < $2 + $3; line++) {
      if (!((path, line) in known)) continue
      if (hits[path, line]) { flush(); continue }
      if (!from) from = line
      to = line
    }
    flush()
  }
  END { exit found }
' "$work/hits" "$work/changed"
