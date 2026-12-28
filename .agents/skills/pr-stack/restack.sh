#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' '使い方: restack.sh [--dry-run] [PR]' >&2
  exit 2
}

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dry=0
pr=

while [ $# -gt 0 ]; do
  case $1 in
    --dry-run) dry=1; shift ;;
    --) shift; break ;;
    -*) usage ;;
    *)
      [ -z "$pr" ] || usage
      pr=$1
      shift
      ;;
  esac
done
[ $# -eq 0 ] || usage
if [ -n "$pr" ]; then
  printf '%s\n' "$pr" | LC_ALL=C grep -Eq '^[0-9]+$' || usage
fi

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { printf 'git リポジトリではない\n' >&2; exit 2; }
cd "$(git rev-parse --show-toplevel)"

if [ -n "$(git status --porcelain)" ]; then
  printf '作業ツリーに未コミットの変更がある\n' >&2
  exit 1
fi

orig_branch=$(git rev-parse --abbrev-ref HEAD)
orig_head=$(git rev-parse HEAD)
restore() {
  if [ -f "$(git rev-parse --git-path MERGE_HEAD 2>/dev/null)" ]; then
    git merge --abort >/dev/null 2>&1 || true
  fi
  if [ "$orig_branch" = HEAD ]; then
    git checkout -q "$orig_head" >/dev/null 2>&1 || true
  else
    git checkout -q "$orig_branch" >/dev/null 2>&1 || true
  fi
}
trap restore EXIT

no_pr() {
  printf '%s\n' "$1" | LC_ALL=C grep -Eqi 'no pull requests found|no open pull requests|Could not find pull request'
}

if [ -z "$pr" ]; then
  err=$(mktemp)
  if json=$(gh pr view --json number 2>"$err"); then
    pr=$(node -e 'const j=JSON.parse(require("fs").readFileSync(0,"utf8")); process.stdout.write(String(j.number||""))' <<<"$json")
    rm -f "$err"
    [ -n "$pr" ] || { printf '今のブランチの PR 番号が取れない\n' >&2; exit 2; }
  else
    if no_pr "$(cat "$err")"; then
      cat "$err" >&2
      rm -f "$err"
      printf '今のブランチに PR が無い\n' >&2
      exit 2
    fi
    cat "$err" >&2
    rm -f "$err"
    printf '今のブランチの PR が取れない\n' >&2
    exit 2
  fi
fi

default=$(gh repo view --json defaultBranchRef) || { printf 'デフォルトブランチが取れない\n' >&2; exit 2; }
default=$(node -e 'const j=JSON.parse(require("fs").readFileSync(0,"utf8")); process.stdout.write((j.defaultBranchRef&&j.defaultBranchRef.name)||"")' <<<"$default")
[ -n "$default" ] || { printf 'デフォルトブランチが取れない\n' >&2; exit 2; }

chain=$("$here/chain.sh" "$pr") || exit $?
[ -n "$chain" ] || { printf 'スタックが取れない\n' >&2; exit 2; }

load_pr() {
  local n=$1 json
  json=$(gh api "repos/{owner}/{repo}/pulls/$n") || {
    printf '%s が読めない\n' "$n" >&2
    return 2
  }
  node -e '
    const j = JSON.parse(require("fs").readFileSync(0, "utf8"));
    const n = Number(j.number || process.argv[1]);
    const state = String(j.state || "open");
    const merged = j.merged === true || Boolean(j.merged_at);
    const base = (j.base && j.base.ref) || j.baseRefName || "";
    const head = (j.head && j.head.ref) || j.headRefName || "";
    if (!base || !head) {
      process.stderr.write(n + " の base.ref か head.ref が取れない\n");
      process.exit(2);
    }
    process.stdout.write([n, state, merged ? "1" : "0", base, head].join("\t") + "\n");
  ' "$n" <<<"$json"
}

nums=()
states=()
merged=()
bases=()
heads=()
while IFS= read -r n; do
  [ -n "$n" ] || continue
  loaded=$(load_pr "$n") || exit 2
  IFS=$'\t' read -r num state is_merged base head <<<"$loaded"
  nums+=("$num")
  states+=("$state")
  merged+=("$is_merged")
  bases+=("$base")
  heads+=("$head")
done <<<"$chain"

is_open() {
  local i=$1
  [ "${states[$i]}" = open ] && [ "${merged[$i]}" = 0 ]
}

expected_base() {
  local i=$1 j
  j=$((i - 1))
  while [ "$j" -ge 0 ]; do
    if is_open "$j"; then
      printf '%s\n' "${heads[$j]}"
      return 0
    fi
    j=$((j - 1))
  done
  printf '%s\n' "$default"
}

contains_base() {
  local head=$1 base=$2
  git rev-parse --verify --quiet "origin/$head^{commit}" >/dev/null || return 1
  git rev-parse --verify --quiet "origin/$base^{commit}" >/dev/null || return 1
  git merge-base --is-ancestor "origin/$base" "origin/$head"
}

ahead_of_origin() {
  local head=$1
  git rev-parse --verify --quiet "refs/heads/$head" >/dev/null || return 1
  git rev-parse --verify --quiet "origin/$head^{commit}" >/dev/null || return 1
  [ "$(git rev-parse "$head")" != "$(git rev-parse "origin/$head")" ] || return 1
  git merge-base --is-ancestor "origin/$head" "$head"
}

checkout_head() {
  local head=$1
  git rev-parse --verify --quiet "origin/$head^{commit}" >/dev/null || {
    printf 'origin/%s が無い\n' "$head" >&2
    return 2
  }
  if ahead_of_origin "$head"; then
    printf '%s に origin/%s へ未 push のコミットがある\n' "$head" "$head" >&2
    return 1
  fi
  if git rev-parse --verify --quiet "refs/heads/$head" >/dev/null; then
    git checkout -q "$head"
    if ! git merge --ff-only "origin/$head" >/dev/null; then
      printf '%s が origin/%s と分岐している\n' "$head" "$head" >&2
      return 1
    fi
  else
    git checkout -q -b "$head" "origin/$head"
  fi
}

printf 'dry_run=%s\n' "$dry"
printf 'pr=%s\n' "$pr"
printf 'pull_requests=%s\n' "$(IFS=,; printf '%s' "${nums[*]}")"
printf 'default=%s\n' "$default"

i=0
while [ $i -lt ${#nums[@]} ]; do
  n=${nums[$i]}
  head=${heads[$i]}
  base=${bases[$i]}
  if ! is_open "$i"; then
    printf 'skip=%s\n' "$n"
    i=$((i + 1))
    continue
  fi

  want=$(expected_base "$i")
  git fetch origin >/dev/null || { printf 'origin を取れない\n' >&2; exit 2; }
  git rev-parse --verify --quiet "origin/$want^{commit}" >/dev/null || {
    printf 'origin/%s が無い\n' "$want" >&2
    exit 2
  }

  retarget=0
  merge=0
  [ "$base" = "$want" ] || retarget=1
  contains_base "$head" "$want" || merge=1

  printf 'open=%s\n' "$n"
  printf 'head=%s\n' "$head"
  printf 'base=%s\n' "$base"
  printf 'expected=%s\n' "$want"
  printf 'retarget=%s\n' "$retarget"
  printf 'merge=%s\n' "$merge"

  if [ "$dry" -eq 1 ]; then
    i=$((i + 1))
    continue
  fi

  if [ "$merge" -eq 1 ] && ahead_of_origin "$head"; then
    printf '%s に origin/%s へ未 push のコミットがある\n' "$head" "$head" >&2
    exit 1
  fi

  if [ "$retarget" -eq 1 ]; then
    gh pr edit "$n" --base "$want" || { printf '%s の向き先を %s に付け替えられない\n' "$n" "$want" >&2; exit 2; }
    bases[$i]=$want
  fi

  if [ "$merge" -eq 1 ]; then
    checkout_head "$head" || exit $?
    if ! git merge --no-edit "origin/$want" >/dev/null; then
      git merge --abort >/dev/null 2>&1 || true
      printf 'PR %s の %s へ %s を取り込めない\n' "$n" "$head" "$want" >&2
      exit 1
    fi
    if [ "$(git rev-parse HEAD)" != "$(git rev-parse "origin/$head")" ]; then
      git push -q origin "$head" || { printf '%s を push できない\n' "$head" >&2; exit 2; }
    fi
    git fetch origin >/dev/null || { printf 'origin を取れない\n' >&2; exit 2; }
  fi

  i=$((i + 1))
done
