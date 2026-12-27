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
  local path='repos/{owner}/{repo}/labels?per_page=100'
  [ -z "$repo" ] || path="repos/${repo}/labels?per_page=100"
  gh api --paginate "$path"
}

parse_rows='
  const parseRows=(raw)=>{
    const text=String(raw||"").trim();
    if (!text) return [];
    try {
      const parsed=JSON.parse(text);
      return Array.isArray(parsed)?parsed.flat():[];
    } catch {}
    const rows=[];
    let i=0;
    while (i<text.length) {
      while (i<text.length && /\s/.test(text[i])) i++;
      if (i>=text.length) break;
      let depth=0, start=i, inStr=false, esc=false;
      for (; i<text.length; i++) {
        const c=text[i];
        if (inStr) {
          if (esc) esc=false;
          else if (c==="\\") esc=true;
          else if (c==="\"") inStr=false;
          continue;
        }
        if (c==="\"") inStr=true;
        else if (c==="[") depth++;
        else if (c==="]") {
          depth--;
          if (depth===0) {
            rows.push(...JSON.parse(text.slice(start, i+1)));
            i++;
            break;
          }
        }
      }
    }
    return rows;
  };
'

has_name() {
  local name=$1 json=$2
  node -e "$parse_rows"'
    const rows=parseRows(require("fs").readFileSync(0,"utf8"));
    const n=process.argv[1].toLowerCase();
    process.exit(rows.some((r)=>String(r.name||"").toLowerCase()===n)?0:1);
  ' "$name" <<<"$json"
}

found_name() {
  local name=$1 json=$2
  node -e "$parse_rows"'
    const rows=parseRows(require("fs").readFileSync(0,"utf8"));
    const n=process.argv[1].toLowerCase();
    const hit=rows.find((r)=>String(r.name||"").toLowerCase()===n);
    process.stdout.write(hit && hit.name ? hit.name : "");
  ' "$name" <<<"$json"
}

ensure_one() {
  local name=$1 color=$2 description=$3 json=$4 existing
  if has_name "$name" "$json"; then
    existing=$(found_name "$name" "$json")
    [ -n "$existing" ] || existing=$name
    if [ "$force" -eq 1 ]; then
      if [ "$dry" -eq 1 ]; then
        printf 'dry-run update %s\n' "$existing"
      else
        gh label create "$existing" "${gh_args[@]}" --color "$color" --description "$description" --force >/dev/null
        printf 'updated %s\n' "$existing"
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
