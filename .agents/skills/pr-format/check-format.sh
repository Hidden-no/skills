#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' '使い方: check-format.sh commits <base>' '        check-format.sh pr <title> <body-file | ->' >&2
  exit 2
}

subject_ok() {
  printf '%s\n' "$1" | LC_ALL=C grep -Eq '^(feat|fix|perf|docs|refactor|test|chore)(\([a-z0-9-]+\))?: [^[:space:]]'
}

subject_rule='type(scope): subject の形にする（type は feat・fix・perf・docs・refactor・test・chore。(scope) は省ける）'

commits() {
  local log sha subject failed=0
  log=$(git log --no-merges --format='%h %s' "$1..HEAD")
  while read -r sha subject; do
    if [ -n "$sha" ] && ! subject_ok "$subject"; then
      printf 'commit %s: 1行目を %s: %s\n' "$sha" "$subject_rule" "$subject"
      failed=1
    fi
  done <<<"$log"
  return "$failed"
}

body() {
  LC_ALL=C awk '
    function problem(text) { print "本文: " text; failed = 1 }
    function close_section() { if (section != "" && !filled) problem("「## " section "」が空。書くことが無い見出しは消す") }
    BEGIN {
      order = "Why|What changed|Scope|Tradeoffs|Blast Radius|Verification"
      count = split(order, names, "|")
      for (i = 1; i <= count; i++) rank[names[i]] = i
      shown = order
      gsub(/\|/, "・", shown)
    }
    { sub(/\r$/, "") }
    fence != "" {
      filled = 1
      line = $0
      sub(/^ */, "", line)
      sub(/[ \t]+$/, "", line)
      if (index(line, fence) == 1 && line ~ /^(`+|~+)$/) fence = ""
      next
    }
    /^ ? ? ?(```|~~~)/ {
      filled = 1
      match($0, /(`+|~+)/)
      fence = substr($0, RSTART, RLENGTH)
      next
    }
    /^##?[ \t]/ {
      close_section()
      heading = $0
      sub(/[ \t]+$/, "", heading)
      name = heading
      sub(/^##?[ \t]+/, "", name)
      section = name
      filled = 0
      found = 1
      if (heading !~ /^##[ \t]/ || !(name in rank)) {
        problem("「" heading "」は使えない。## の見出しは " shown " だけにする")
        next
      }
      if (name in seen) problem("「## " name "」が2回ある")
      else if (rank[name] < last) problem("「## " name "」の順が違う。" shown " の順に並べる")
      seen[name] = 1
      if (rank[name] > last) last = rank[name]
      next
    }
    /[^ \t]/ { filled = 1 }
    END {
      close_section()
      if (!found) problem("見出しが無い。## Why を書き、ほかは " shown " から、書くことがあるものを使う")
      else if (!("Why" in seen)) problem("「## Why」が無い")
      exit failed
    }
  ' "$1"
}

pr() {
  local failed=0
  if [[ $1 == *$'\n'* ]] || ! subject_ok "$1"; then
    printf 'タイトル: %s: %s\n' "$subject_rule" "$1"
    failed=1
  fi
  body "$2" || failed=1
  return "$failed"
}

case "${1:-}" in
  commits)
    [ $# -eq 2 ] || usage
    git rev-parse --verify --quiet "$2^{commit}" >/dev/null || { printf '%s が見つからない\n' "$2" >&2; exit 2; }
    commits "$2"
    ;;
  pr)
    [ $# -eq 3 ] || usage
    [ "$3" = - ] || [ -r "$3" ] || { printf '%s が読めない\n' "$3" >&2; exit 2; }
    pr "$2" "$3"
    ;;
  *) usage ;;
esac
