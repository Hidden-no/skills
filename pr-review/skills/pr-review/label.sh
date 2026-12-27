#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' \
    '使い方: label.sh <番号> --commit <sha> --findings <0|1> --checks <pass|fail> --unverified <0|1> [--needs-fix <名>] [--reviewed <名>] [--review <名>]' >&2
  exit 2
}

[ $# -ge 1 ] || usage
number=$1
shift

commit=
findings=
checks=
unverified=
needs_fix=needs-fix
reviewed=reviewed
review=review

need_bit() {
  case $1 in
    0|1) ;;
    *) usage ;;
  esac
}

while [ $# -gt 0 ]; do
  case $1 in
    --commit) [ $# -ge 2 ] || usage; commit=$2; shift 2 ;;
    --findings) [ $# -ge 2 ] || usage; need_bit "$2"; findings=$2; shift 2 ;;
    --checks) [ $# -ge 2 ] || usage; case $2 in pass|fail) checks=$2 ;; *) usage ;; esac; shift 2 ;;
    --unverified) [ $# -ge 2 ] || usage; need_bit "$2"; unverified=$2; shift 2 ;;
    --needs-fix) [ $# -ge 2 ] || usage; needs_fix=$2; shift 2 ;;
    --reviewed) [ $# -ge 2 ] || usage; reviewed=$2; shift 2 ;;
    --review) [ $# -ge 2 ] || usage; review=$2; shift 2 ;;
    *) usage ;;
  esac
done

[ -n "$commit" ] && [ -n "$findings" ] && [ -n "$checks" ] && [ -n "$unverified" ] || usage

json=$(gh pr view "$number" --json headRefOid,labels)
head=$(node -e 'const j=JSON.parse(require("fs").readFileSync(0,"utf8")); process.stdout.write(j.headRefOid||"")' <<<"$json")
[ -n "$head" ] || { printf 'PR の head が取れない\n' >&2; exit 2; }

has_label() {
  local name=$1
  node -e 'const j=JSON.parse(require("fs").readFileSync(0,"utf8")); const n=process.argv[1]; process.exit((j.labels||[]).some((l)=> (l.name||l)===n)?0:1)' "$name" <<<"$json"
}

remove_if() {
  local name=$1
  if has_label "$name"; then
    gh pr edit "$number" --remove-label "$name"
  fi
}

if [ "$head" != "$commit" ]; then
  remove_if "$needs_fix"
  remove_if "$reviewed"
  printf 'state=stale\n'
  printf 'head=%s\n' "$head"
  printf 'commit=%s\n' "$commit"
  exit 0
fi

if [ "$findings" = 1 ] || [ "$checks" = fail ] || [ "$unverified" = 1 ]; then
  want=$needs_fix
  other=$reviewed
else
  want=$reviewed
  other=$needs_fix
fi

remove_if "$review"
remove_if "$other"
if ! has_label "$want"; then
  gh pr edit "$number" --add-label "$want"
fi

printf 'state=%s\n' "$want"
printf 'head=%s\n' "$head"
printf 'commit=%s\n' "$commit"
