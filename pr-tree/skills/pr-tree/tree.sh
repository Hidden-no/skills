#!/usr/bin/env bash
set -euo pipefail

[ $# -ge 1 ] || { printf '%s\n' '使い方: tree.sh <base> [<git の pathspec>...]' >&2; exit 2; }

cd "$(git rev-parse --show-toplevel)"
base=$(git merge-base "$1" HEAD) || { printf '%s との分かれ目が見つからない\n' "$1" >&2; exit 2; }
shift

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export LC_ALL=C

git -c core.quotePath=false ls-tree -r -d --name-only "$base" >"$work/before"
git -c core.quotePath=false ls-tree -r -d --name-only HEAD >"$work/after"
git -c core.quotePath=false diff -M --diff-filter=ARD --name-status "$base" HEAD -- "$@" |
  awk -F '\t' -v OFS='\t' '{ print $NF, substr($1, 1, 1), (NF == 3 ? $2 : "") }' | sort >"$work/files"

awk -F '\t' '
  function width(text, wide) {
    gsub(/[\200-\277]/, "", text)
    wide = gsub(/[\340-\367]/, "&", text)
    return length(text) + wide
  }
  function dir_of(path) { return match(path, /.*\//) ? substr(path, 1, RLENGTH) : "" }
  function add(dir, child) {
    if (child in known) return
    known[child] = 1
    kids[dir, ++kid_count[dir]] = child
  }
  function emit(head, name, columns, note) {
    lines++
    heads[lines] = head name
    widths[lines] = columns + width(name)
    notes[lines] = note
    if (note != "" && widths[lines] > widest) widest = widths[lines]
  }
  function source(from, to, short) {
    short = dir_of(from)
    if (short == "" || substr(from, length(short) + 1) != substr(to, length(dir_of(to)) + 1)) short = from
    if (root != "" && index(short, root) == 1 && short != root) short = substr(short, length(root) + 1)
    return short
  }
  function folded(dir, i, count, tail, origin, first) {
    for (i = 1; i <= total; i++) {
      if (index(path[i], dir) != 1) continue
      count++
      if (kind[i] == "A") return ""
      if (kind[i] == "D") tail = ""
      else {
        tail = substr(path[i], length(dir) + 1)
        if (length(old[i]) <= length(tail) || substr(old[i], length(old[i]) - length(tail)) != "/" tail) return ""
        tail = substr(old[i], 1, length(old[i]) - length(tail))
      }
      if (count == 1) { origin = tail; first = kind[i] }
      else if (kind[i] != first || tail != origin) return ""
    }
    if (count < 5) return ""
    if (first == "D") return (dir in after) ? "" : deleted count "ファイル"
    return moved source(origin, dir) " から " count "ファイル"
  }
  function show(node, shown_from, head, below, columns, in_new, i, name, note, last) {
    while (node ~ /\/$/ && kid_count[node] == 1 && (columns > 0 || kids[node, 1] ~ /\/$/) && folded(node) == "") node = kids[node, 1]
    if (columns == 0) root = (node ~ /\/$/) ? node : ""
    name = substr(node, shown_from)
    if (node !~ /\/$/) {
      i = file[node]
      if (kind[i] == "D") note = deleted
      else if (kind[i] == "R") note = moved source(old[i], node) " から: "
      else note = in_new ? "" : added
      emit(head, name, columns, note "（役割）")
      return
    }
    note = folded(node)
    if (note != "") { emit(head, name, columns, note ": （役割）"); return }
    if (!in_new && !(node in before) && (node in after)) { in_new = 1; note = added "（役割）" }
    emit(head, name, columns, note)
    for (i = 1; i <= kid_count[node]; i++) {
      last = i == kid_count[node]
      show(kids[node, i], length(node) + 1, below (last ? "└─ " : "├─ "), below (last ? "   " : "│  "), columns + 3, in_new)
    }
  }
  BEGIN { added = "🆕 "; moved = "🚚 "; deleted = "🗑️ " }
  FILENAME == ARGV[1] { before[$0 "/"] = 1; next }
  FILENAME == ARGV[2] { after[$0 "/"] = 1; next }
  {
    total++
    path[total] = $1; kind[total] = $2; old[total] = $3; file[$1] = total
    dir = ""
    rest = $1
    while (match(rest, /^[^\/]*\//)) {
      add(dir, dir substr(rest, 1, RLENGTH))
      dir = dir substr(rest, 1, RLENGTH)
      rest = substr(rest, RLENGTH + 1)
    }
    add(dir, $1)
  }
  END {
    for (i = 1; i <= kid_count[""]; i++) {
      if (i > 1 && (kids["", i] ~ /\/$/ || kids["", i - 1] ~ /\/$/)) emit("", "", 0, "")
      show(kids["", i], 1, "", "", 0, 0)
    }
    for (i = 1; i <= total; i++) used[kind[i]] = 1
    legend = ("A" in used ? added "追加（フォルダなら中身も）  " : "") ("R" in used ? moved "移動・改名  " : "") ("D" in used ? deleted "削除  " : "")
    if (legend != "") {
      emit("", "", 0, "")
      emit("", substr(legend, 1, length(legend) - 2), 0, "")
    }
    for (i = 1; i <= lines; i++) {
      if (notes[i] == "") print heads[i]
      else printf "%s%" (widest - widths[i] + 2) "s%s\n", heads[i], "", notes[i]
    }
  }
' "$work/before" "$work/after" "$work/files"
