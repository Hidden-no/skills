#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' '使い方: ensure.sh [--dry-run] <lower_pr> <upper_pr>...' >&2
  exit 2
}

dry=0
prs=()
while [ $# -gt 0 ]; do
  case $1 in
    --dry-run) dry=1; shift ;;
    --) shift; break ;;
    -*) usage ;;
    *) prs+=("$1"); shift ;;
  esac
done
[ ${#prs[@]} -ge 2 ] || usage
for n in "${prs[@]}"; do
  printf '%s\n' "$n" | LC_ALL=C grep -Eq '^[0-9]+$' || usage
done

load_pr() {
  local n=$1 json
  json=$(gh api "repos/{owner}/{repo}/pulls/$n") || {
    printf '%s が読めない\n' "$n" >&2
    return 2
  }
  node -e '
    const j = JSON.parse(require("fs").readFileSync(0, "utf8"));
    const base = (j.base && j.base.ref) || j.baseRefName || "";
    const head = (j.head && j.head.ref) || j.headRefName || "";
    if (!base || !head) {
      process.stderr.write(process.argv[1] + " の base.ref か head.ref が取れない\n");
      process.exit(2);
    }
    process.stdout.write(base + "\t" + head + "\n");
  ' "$n" <<<"$json"
}

bases=()
heads=()
for n in "${prs[@]}"; do
  loaded=$(load_pr "$n") || exit 2
  IFS=$'\t' read -r base head <<<"$loaded"
  [ -n "$base" ] && [ -n "$head" ] || { printf '%s の base.ref か head.ref が取れない\n' "$n" >&2; exit 2; }
  bases+=("$base")
  heads+=("$head")
done

i=0
while [ $i -lt $((${#prs[@]} - 1)) ]; do
  lower=${prs[$i]}
  upper=${prs[$((i + 1))]}
  if [ "${bases[$((i + 1))]}" != "${heads[$i]}" ]; then
    printf '%s の base.ref (%s) が %s の head.ref (%s) と違う\n' \
      "$upper" "${bases[$((i + 1))]}" "$lower" "${heads[$i]}" >&2
    exit 1
  fi
  i=$((i + 1))
done

stack_json=
stack_number=
stack_prs=()
if stack_json=$(gh api "repos/{owner}/{repo}/stacks?pull_request=${prs[0]}" 2>/dev/null); then
  parsed=$(node -e '
    const raw = require("fs").readFileSync(0, "utf8").trim();
    if (!raw) process.exit(0);
    let data;
    try { data = JSON.parse(raw); } catch { process.exit(0); }
    const stacks = Array.isArray(data) ? data : [];
    if (stacks.length === 0) process.exit(0);
    const want = Number(process.argv[1]);
    const stack = stacks.find((s) => (s.pull_requests || []).some((p) => Number(p.number) === want));
    if (!stack) process.exit(0);
    const nums = (stack.pull_requests || []).map((p) => Number(p.number));
    process.stdout.write(String(stack.number) + "\n" + nums.join("\n") + "\n");
  ' "${prs[0]}" <<<"$stack_json") || true
  if [ -n "$parsed" ]; then
    stack_number=$(printf '%s\n' "$parsed" | head -n 1)
    mapfile -t stack_prs < <(printf '%s\n' "$parsed" | tail -n +2)
  fi
fi

wanted=("${prs[@]}")
action=
add=()

same_list() {
  [ ${#stack_prs[@]} -eq ${#wanted[@]} ] || return 1
  local i
  for i in "${!wanted[@]}"; do
    [ "${stack_prs[$i]}" = "${wanted[$i]}" ] || return 1
  done
}

contains() {
  local needle=$1 x
  shift
  for x in "$@"; do
    [ "$x" = "$needle" ] && return 0
  done
  return 1
}

if [ -z "$stack_number" ]; then
  action=create
else
  if same_list; then
    action=exists
  else
    start=-1
    for i in "${!stack_prs[@]}"; do
      if [ "${stack_prs[$i]}" = "${wanted[0]}" ]; then
        start=$i
        break
      fi
    done
    if [ "$start" -lt 0 ]; then
      printf '%s はスタック %s にあるが、指定の先頭と一致しない\n' "${wanted[0]}" "$stack_number" >&2
      exit 1
    fi
    prefix_len=$(( ${#stack_prs[@]} - start ))
    if [ "$prefix_len" -gt ${#wanted[@]} ]; then
      printf '既存スタック %s の並びが指定より長い\n' "$stack_number" >&2
      exit 1
    fi
    i=0
    while [ $i -lt "$prefix_len" ]; do
      if [ "${stack_prs[$((start + i))]}" != "${wanted[$i]}" ]; then
        printf '既存スタック %s の並びが指定と違う\n' "$stack_number" >&2
        exit 1
      fi
      i=$((i + 1))
    done
    if [ "$start" -ne 0 ]; then
      printf '%s はスタック %s の途中にある。下から揃えて指定する\n' "${wanted[0]}" "$stack_number" >&2
      exit 1
    fi
    if [ "$prefix_len" -eq ${#wanted[@]} ]; then
      action=exists
    else
      action=add
      add=("${wanted[@]:$prefix_len}")
      for n in "${add[@]}"; do
        if contains "$n" "${stack_prs[@]}"; then
          printf '%s はすでにスタック %s にある\n' "$n" "$stack_number" >&2
          exit 1
        fi
      done
    fi
  fi
fi

for n in "${wanted[@]}"; do
  other=$(gh api "repos/{owner}/{repo}/stacks?pull_request=$n" 2>/dev/null || true)
  other_number=$(node -e '
    const raw = require("fs").readFileSync(0, "utf8").trim();
    if (!raw) process.exit(0);
    let data;
    try { data = JSON.parse(raw); } catch { process.exit(0); }
    const stacks = Array.isArray(data) ? data : [];
    const want = Number(process.argv[1]);
    const stack = stacks.find((s) => (s.pull_requests || []).some((p) => Number(p.number) === want));
    if (stack) process.stdout.write(String(stack.number));
  ' "$n" <<<"$other")
  if [ -n "$other_number" ] && [ "$other_number" != "$stack_number" ]; then
    printf '%s は別のスタック %s にある\n' "$n" "$other_number" >&2
    exit 1
  fi
done

body=$(node -e 'process.stdout.write(JSON.stringify({pull_requests: process.argv.slice(1).map(Number)}))' "${wanted[@]}")
add_body=
[ ${#add[@]} -eq 0 ] || add_body=$(node -e 'process.stdout.write(JSON.stringify({pull_requests: process.argv.slice(1).map(Number)}))' "${add[@]}")

printf 'action=%s\n' "$action"
printf 'dry_run=%s\n' "$dry"
printf 'lower=%s\n' "${wanted[0]}"
printf 'pull_requests=%s\n' "$(IFS=,; printf '%s' "${wanted[*]}")"

if [ "$action" = exists ]; then
  printf 'stack=%s\n' "$stack_number"
  exit 0
fi

if [ "$dry" -eq 1 ]; then
  [ -z "$stack_number" ] || printf 'stack=%s\n' "$stack_number"
  exit 0
fi

if [ "$action" = create ]; then
  created=$(printf '%s\n' "$body" | gh api --method POST "repos/{owner}/{repo}/stacks" --input -)
  stack_number=$(node -e 'const j=JSON.parse(require("fs").readFileSync(0,"utf8")); process.stdout.write(String(j.number||""))' <<<"$created")
  [ -n "$stack_number" ] || { printf 'スタックを作れなかった\n' >&2; exit 1; }
  printf 'stack=%s\n' "$stack_number"
  exit 0
fi

updated=$(printf '%s\n' "$add_body" | gh api --method POST "repos/{owner}/{repo}/stacks/${stack_number}/add" --input -)
printf 'stack=%s\n' "$stack_number"
printf 'added=%s\n' "$(IFS=,; printf '%s' "${add[*]}")"
: "$updated"
