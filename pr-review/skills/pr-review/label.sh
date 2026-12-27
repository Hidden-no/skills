#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' \
    '使い方: label.sh <番号> reviewing [--stale <秒>] [ラベル名...]' \
    '        label.sh <番号> none [ラベル名...]' \
    '        label.sh <番号> no-review [ラベル名...]' \
    '        label.sh <番号> --commit <sha> --findings <0|1> --checks <pass|fail> --unverified <0|1> [ラベル名...]' \
    '        label.sh sweep [--stale <秒>] [ラベル名...]' >&2
  exit 2
}

need_bit() {
  case $1 in
    0|1) ;;
    *) usage ;;
  esac
}

need_num() {
  printf '%s\n' "$1" | LC_ALL=C grep -Eq '^[0-9]+$' || usage
}

enc() {
  node -e 'process.stdout.write(encodeURIComponent(process.argv[1]))' "$1"
}

review=review
reviewing=reviewing
needs_fix=needs-fix
reviewed=reviewed
no_review=no-review
deep_review=deep-review
review_full=review-full
stale_sec=${PR_REVIEW_STALE:-3600}

parse_labels() {
  while [ $# -gt 0 ]; do
    case $1 in
      --review) [ $# -ge 2 ] || usage; review=$2; shift 2 ;;
      --reviewing) [ $# -ge 2 ] || usage; reviewing=$2; shift 2 ;;
      --needs-fix) [ $# -ge 2 ] || usage; needs_fix=$2; shift 2 ;;
      --reviewed) [ $# -ge 2 ] || usage; reviewed=$2; shift 2 ;;
      --no-review) [ $# -ge 2 ] || usage; no_review=$2; shift 2 ;;
      --deep-review) [ $# -ge 2 ] || usage; deep_review=$2; shift 2 ;;
      --review-full) [ $# -ge 2 ] || usage; review_full=$2; shift 2 ;;
      --stale) [ $# -ge 2 ] || usage; need_num "$2"; stale_sec=$2; shift 2 ;;
      *) usage ;;
    esac
  done
}

json_field() {
  node -e 'const j=JSON.parse(require("fs").readFileSync(0,"utf8")); const k=process.argv[1]; const v=j[k]; process.stdout.write(v==null?"":String(v))' "$1"
}

has_label() {
  local name=$1
  node -e 'const j=JSON.parse(require("fs").readFileSync(0,"utf8")); const n=String(process.argv[1]||"").toLowerCase(); process.exit((j.labels||[]).some((l)=> String(l.name||l).toLowerCase()===n)?0:1)' "$name" <<<"$json"
}

actual_label() {
  local name=$1
  node -e 'const j=JSON.parse(require("fs").readFileSync(0,"utf8")); const n=String(process.argv[1]||"").toLowerCase(); const hit=(j.labels||[]).find((l)=> String(l.name||l).toLowerCase()===n); process.stdout.write(hit ? String(hit.name||hit) : "");' "$name" <<<"$json"
}

same_label() {
  [ "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "$2" | tr '[:upper:]' '[:lower:]')" ]
}

load_pr() {
  json=$(gh pr view "$number" --json headRefOid,labels,updatedAt)
  head=$(json_field headRefOid <<<"$json")
  updated=$(json_field updatedAt <<<"$json")
  [ -n "$head" ] || { printf 'PR の head が取れない\n' >&2; exit 2; }
}

add_label() {
  local name=$1
  if has_label "$name"; then
    return 0
  fi
  gh api -X POST "repos/{owner}/{repo}/issues/${number}/labels" -f "labels[]=${name}" >/dev/null
  json=$(gh pr view "$number" --json headRefOid,labels)
}

remove_label() {
  local name=$1 actual
  actual=$(actual_label "$name")
  [ -n "$actual" ] || actual=$name
  gh api -X DELETE "repos/{owner}/{repo}/issues/${number}/labels/$(enc "$actual")" >/dev/null 2>&1 || true
  json=$(gh pr view "$number" --json headRefOid,labels)
}

delete_lock() {
  local name=$1 actual err
  actual=$(actual_label "$name")
  [ -n "$actual" ] || return 1
  err=$(mktemp)
  if gh api -X DELETE "repos/{owner}/{repo}/issues/${number}/labels/$(enc "$actual")" >/dev/null 2>"$err"; then
    rm -f "$err"
    json=$(gh pr view "$number" --json headRefOid,labels)
    return 0
  fi
  rm -f "$err"
  return 1
}

age_sec() {
  node -e 'const t=Date.parse(process.argv[1]); if (!Number.isFinite(t)) process.exit(1); process.stdout.write(String(Math.max(0, Math.floor((Date.now()-t)/1000))))' "$1"
}

reviewing_age() {
  local events last age
  events=$(gh api --paginate "repos/{owner}/{repo}/issues/${number}/events?per_page=100")
  last=$(node -e '
    const rows=JSON.parse(require("fs").readFileSync(0,"utf8"));
    const name=process.argv[1];
    const list=Array.isArray(rows)?rows:[];
    const hit=list.filter((e)=>e && e.event==="labeled" && e.label && String(e.label.name||"").toLowerCase()===String(name||"").toLowerCase()).at(-1);
    process.stdout.write(hit && hit.created_at ? hit.created_at : "");
  ' "$reviewing" <<<"$events")
  if [ -n "$last" ] && age=$(age_sec "$last"); then
    printf '%s\n' "$age"
    return
  fi
  if [ -n "${updated:-}" ] && age=$(age_sec "$updated"); then
    printf '%s\n' "$age"
    return
  fi
  printf '%s\n' "$stale_sec"
}

fresh_reviewing() {
  has_label "$reviewing" || return 1
  [ "$(reviewing_age)" -lt "$stale_sec" ]
}

exclusive() {
  printf '%s\n' "$review" "$reviewing" "$needs_fix" "$reviewed" "$no_review"
}

clear_exclusive() {
  local keep=${1:-} name
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    same_label "$name" "$keep" && continue
    if has_label "$name"; then
      remove_label "$name"
    fi
  done < <(exclusive)
}

review_requeued() {
  has_label "$reviewing" && has_label "$review"
}

taken() {
  printf '%s\n' "#${number} は別の回がレビュー中" >&2
  exit 3
}

start_review() {
  load_pr
  if fresh_reviewing; then
    taken
  fi
  if has_label "$reviewing"; then
    delete_lock "$reviewing" || taken
    load_pr
    if fresh_reviewing; then
      taken
    fi
  fi
  if has_label "$review"; then
    delete_lock "$review" || taken
    load_pr
    if fresh_reviewing; then
      taken
    fi
  else
    load_pr
    if has_label "$reviewing"; then
      taken
    fi
  fi
  load_pr
  if has_label "$reviewing"; then
    taken
  fi
  clear_exclusive "$reviewing"
  add_label "$reviewing"
  if has_label "$review_full"; then
    remove_label "$review_full"
  fi
  printf 'state=%s\n' "$reviewing"
}

finish_keep_review() {
  clear_exclusive "$review"
  has_label "$review" || add_label "$review"
  printf 'state=%s\n' "$review"
  printf 'head=%s\n' "$head"
  printf 'commit=%s\n' "$commit"
}

finish_review() {
  load_pr
  if review_requeued; then
    finish_keep_review
    exit 0
  fi
  if [ "$head" != "$commit" ]; then
    clear_exclusive
    printf 'state=stale\n'
    printf 'head=%s\n' "$head"
    printf 'commit=%s\n' "$commit"
    exit 0
  fi
  if [ "$findings" = 1 ] || [ "$checks" = fail ] || [ "$unverified" = 1 ]; then
    want=$needs_fix
  else
    want=$reviewed
  fi
  clear_exclusive "$want"
  add_label "$want"
  printf 'state=%s\n' "$want"
  printf 'head=%s\n' "$head"
  printf 'commit=%s\n' "$commit"
}

clear_none() {
  load_pr
  if review_requeued; then
    finish_keep_review
    exit 0
  fi
  clear_exclusive
  printf 'state=none\n'
}

docs_only_pr() {
  local files
  files=$(gh api --paginate "repos/{owner}/{repo}/pulls/${number}/files?per_page=100")
  node -e '
    const rows=JSON.parse(require("fs").readFileSync(0,"utf8"));
    const list=Array.isArray(rows)?rows:[];
    const docs=/\.(md|png|jpe?g|gif|webp|svg|ico)$/i;
    if (!list.length) process.exit(1);
    const paths=(f)=>[f.filename, f.previous_filename, f.path].filter(Boolean);
    process.exit(list.every((f)=>paths(f).length && paths(f).every((p)=>docs.test(p)))?0:1);
  ' <<<"$files"
}

set_no_review() {
  load_pr
  docs_only_pr || { printf '文書と画像以外の変更がある\n' >&2; exit 2; }
  if review_requeued; then
    finish_keep_review
    exit 0
  fi
  clear_exclusive "$no_review"
  add_label "$no_review"
  printf 'state=%s\n' "$no_review"
}

list_reviewing() {
  gh api --paginate "repos/{owner}/{repo}/issues?state=open&labels=$(enc "$reviewing")&per_page=100"
}

sweep() {
  local rows n
  rows=$(list_reviewing)
  node -e 'const rows=JSON.parse(require("fs").readFileSync(0,"utf8")); for (const r of (Array.isArray(rows)?rows:[])) if (r && r.number && r.pull_request) console.log(r.number)' <<<"$rows" |
  while IFS= read -r n; do
    [ -n "$n" ] || continue
    number=$n
    load_pr
    if ! has_label "$reviewing"; then
      continue
    fi
    if [ "$(reviewing_age)" -ge "$stale_sec" ]; then
      remove_label "$reviewing"
      printf '%s\n' "$n"
    fi
  done
}

[ $# -ge 1 ] || usage

if [ "$1" = sweep ]; then
  shift
  parse_labels "$@"
  sweep
  exit 0
fi

printf '%s\n' "$1" | LC_ALL=C grep -Eq '^[0-9]+$' || usage
number=$1
shift
[ $# -ge 1 ] || usage

case $1 in
  reviewing)
    shift
    parse_labels "$@"
    start_review
    ;;
  none)
    shift
    parse_labels "$@"
    commit=
    clear_none
    ;;
  no-review)
    shift
    parse_labels "$@"
    commit=
    set_no_review
    ;;
  --commit|--findings|--checks|--unverified|--review|--reviewing|--needs-fix|--reviewed|--no-review|--deep-review|--review-full|--stale)
    commit=
    findings=
    checks=
    unverified=
    while [ $# -gt 0 ]; do
      case $1 in
        --commit) [ $# -ge 2 ] || usage; commit=$2; shift 2 ;;
        --findings) [ $# -ge 2 ] || usage; need_bit "$2"; findings=$2; shift 2 ;;
        --checks) [ $# -ge 2 ] || usage; case $2 in pass|fail) checks=$2 ;; *) usage ;; esac; shift 2 ;;
        --unverified) [ $# -ge 2 ] || usage; need_bit "$2"; unverified=$2; shift 2 ;;
        --review) [ $# -ge 2 ] || usage; review=$2; shift 2 ;;
        --reviewing) [ $# -ge 2 ] || usage; reviewing=$2; shift 2 ;;
        --needs-fix) [ $# -ge 2 ] || usage; needs_fix=$2; shift 2 ;;
        --reviewed) [ $# -ge 2 ] || usage; reviewed=$2; shift 2 ;;
        --no-review) [ $# -ge 2 ] || usage; no_review=$2; shift 2 ;;
        --deep-review) [ $# -ge 2 ] || usage; deep_review=$2; shift 2 ;;
        --review-full) [ $# -ge 2 ] || usage; review_full=$2; shift 2 ;;
        --stale) [ $# -ge 2 ] || usage; need_num "$2"; stale_sec=$2; shift 2 ;;
        *) usage ;;
      esac
    done
    [ -n "$commit" ] && [ -n "$findings" ] && [ -n "$checks" ] && [ -n "$unverified" ] || usage
    finish_review
    ;;
  *) usage ;;
esac
