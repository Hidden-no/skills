#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' '使い方: check-comment.sh <本文のファイル | ->' >&2
  exit 2
}

[ $# -eq 1 ] || usage
src=$1
if [ "$src" != - ]; then
  [ -r "$src" ] || { printf '%s が読めない\n' "$src" >&2; exit 2; }
fi

LC_ALL=C awk '
  function problem(text) { print "本文: " text; failed = 1 }
  function close_section() {
    if (section == "") return
    if (!filled) problem("「## " section "」が空。書くことが無い見出しは消す")
    if (section == "Verdict") {
      if (!verdict_line) problem("「## Verdict」の1行目が無い")
      else if (verdict_line !~ /^`(needs-fix|reviewed)` · S[0-3] · `[0-9a-f]{7}`（base `[0-9a-f]{7}`）$/)
        problem("「## Verdict」の1行目は `needs-fix` か `reviewed`、段階、見たコミットの先頭7文字、分かれ目の先頭7文字を `needs-fix` · S2 · `c623466`（base `993641e`）の形で書く")
      if (verdict_body < 2) problem("「## Verdict」に段階にした理由が無い")
    }
    if (section == "Findings") {
      if (findings_none && findings_other) problem("「## Findings」は指摘か「指摘なし。」のどちらかにする")
      else if (!findings_none && !findings_other) problem("「## Findings」に指摘が無いときは「指摘なし。」の1行だけにする")
    }
  }
  { sub(/\r$/, "") }
  fence != "" {
    filled = 1
    if (section == "Verdict") verdict_body++
    if (section == "Findings") findings_other = 1
    line = $0
    sub(/^ */, "", line)
    sub(/[ \t]+$/, "", line)
    if (index(line, fence) == 1 && line ~ /^(`+|~+)$/) fence = ""
    next
  }
  /^ ? ? ?(```|~~~)/ {
    filled = 1
    if (section == "Verdict") verdict_body++
    if (section == "Findings") findings_other = 1
    match($0, /(`+|~+)/)
    fence = substr($0, RSTART, RLENGTH)
    next
  }
  /^ {0,3}##?[ \t]/ {
    close_section()
    heading = $0
    sub(/^ {0,3}/, "", heading)
    sub(/[ \t]+$/, "", heading)
    name = heading
    sub(/^##?[ \t]+/, "", name)
    section = name
    filled = 0
    found = 1
    if (heading !~ /^##[ \t]/ || (name != "Verdict" && name != "Findings" && name != "Verification" && name != "Not verified")) {
      problem("「" heading "」は使えない。## の見出しは Verdict・Findings・Verification・Not verified だけにする")
      next
    }
    if (name in seen) problem("「## " name "」が2回ある")
    else if (rank[name] < last) problem("「## " name "」の順が違う。Verdict・Findings・Verification・Not verified の順に並べる")
    seen[name] = 1
    if (rank[name] > last) last = rank[name]
    next
  }
  /[^ \t]/ {
    filled = 1
    if (section == "Verdict") {
      verdict_body++
      if (!verdict_line) verdict_line = $0
    }
    if (section == "Findings") {
      if ($0 == "指摘なし。") findings_none = 1
      else findings_other = 1
    }
  }
  BEGIN {
    rank["Verdict"] = 1
    rank["Findings"] = 2
    rank["Verification"] = 3
    rank["Not verified"] = 4
  }
  END {
    close_section()
    if (!found) problem("見出しが無い。## Verdict、## Findings、## Verification をこの順で書く")
    else {
      if (!("Verdict" in seen)) problem("「## Verdict」が無い")
      if (!("Findings" in seen)) problem("「## Findings」が無い")
      if (!("Verification" in seen)) problem("「## Verification」が無い")
    }
    exit failed
  }
' "$src"
