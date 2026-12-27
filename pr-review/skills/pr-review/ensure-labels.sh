#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' \
    '使い方: ensure-labels.sh [--repo <owner/name>] [--dry-run] [--force] [ラベル名...]' >&2
  exit 2
}

review=review
reviewing=reviewing
needs_fix=needs-fix
reviewed=reviewed
no_review=no-review
deep_review=deep-review
review_full=review-full
repo=
dry=0
force=0

while [ $# -gt 0 ]; do
  case $1 in
    --repo) [ $# -ge 2 ] || usage; repo=$2; shift 2 ;;
    --dry-run) dry=1; shift ;;
    --force) force=1; shift ;;
    --review) [ $# -ge 2 ] || usage; review=$2; shift 2 ;;
    --reviewing) [ $# -ge 2 ] || usage; reviewing=$2; shift 2 ;;
    --needs-fix) [ $# -ge 2 ] || usage; needs_fix=$2; shift 2 ;;
    --reviewed) [ $# -ge 2 ] || usage; reviewed=$2; shift 2 ;;
    --no-review) [ $# -ge 2 ] || usage; no_review=$2; shift 2 ;;
    --deep-review) [ $# -ge 2 ] || usage; deep_review=$2; shift 2 ;;
    --review-full) [ $# -ge 2 ] || usage; review_full=$2; shift 2 ;;
    *) usage ;;
  esac
done

gh_args=()
[ -z "$repo" ] || gh_args+=(--repo "$repo")

list_json() {
  gh label list "${gh_args[@]}" --json name,color,description --limit 1000
}

has_name() {
  local name=$1 json=$2
  node -e 'const rows=JSON.parse(require("fs").readFileSync(0,"utf8")); const n=process.argv[1]; process.exit(rows.some((r)=>r.name===n)?0:1)' "$name" <<<"$json"
}

ensure_one() {
  local name=$1 color=$2 description=$3 json=$4
  if has_name "$name" "$json"; then
    if [ "$force" -eq 1 ]; then
      if [ "$dry" -eq 1 ]; then
        printf 'dry-run update %s\n' "$name"
      else
        gh label create "$name" "${gh_args[@]}" --color "$color" --description "$description" --force >/dev/null
        printf 'updated %s\n' "$name"
      fi
    else
      printf 'exists %s\n' "$name"
    fi
    return
  fi
  if [ "$dry" -eq 1 ]; then
    printf 'dry-run create %s\n' "$name"
  else
    gh label create "$name" "${gh_args[@]}" --color "$color" --description "$description" >/dev/null
    printf 'created %s\n' "$name"
  fi
}

json=$(list_json)
ensure_one "$review" 1D76DB 'レビュー待ち' "$json"
ensure_one "$reviewing" FBCA04 'レビュー中' "$json"
ensure_one "$needs_fix" D93F0B '指摘あり、修正待ち' "$json"
ensure_one "$reviewed" 0E8A16 '直す指摘なし' "$json"
ensure_one "$no_review" C5DEF5 '文書と画像だけなのでレビューしない' "$json"
ensure_one "$deep_review" B60205 '重いレビューを強制する' "$json"
ensure_one "$review_full" 5319E7 '再レビューでも全差分を見る' "$json"
