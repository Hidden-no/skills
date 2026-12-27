#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' '使い方: chain.sh <PR>' >&2
  exit 2
}

[ $# -eq 1 ] || usage
printf '%s\n' "$1" | LC_ALL=C grep -Eq '^[0-9]+$' || usage
pr=$1

from_api() {
  local json
  json=$(gh api "repos/{owner}/{repo}/stacks?pull_request=$pr" 2>/dev/null) || return 1
  node -e '
    const raw = require("fs").readFileSync(0, "utf8").trim();
    if (!raw) process.exit(1);
    let data;
    try { data = JSON.parse(raw); } catch { process.exit(1); }
    const stacks = Array.isArray(data) ? data : (data && Array.isArray(data.stacks) ? data.stacks : null);
    if (!stacks || stacks.length === 0) process.exit(1);
    const want = Number(process.argv[1]);
    const stack = stacks.find((s) => (s.pull_requests || []).some((p) => Number(p.number) === want)) || stacks[0];
    const nums = (stack.pull_requests || []).map((p) => Number(p.number)).filter((n) => n > 0);
    if (nums.length === 0) process.exit(1);
    process.stdout.write(nums.join("\n") + "\n");
  ' "$pr" <<<"$json"
}

from_refs() {
  local pulls
  pulls=$(gh api --paginate "repos/{owner}/{repo}/pulls?state=open&per_page=100") || {
    printf 'PR の一覧が取れない\n' >&2
    exit 2
  }
  if ! node -e '
    const want = Number(process.argv[1]);
    const pulls = JSON.parse(require("fs").readFileSync(0, "utf8"));
    process.exit(Array.isArray(pulls) && pulls.some((p) => Number(p.number) === want) ? 0 : 1);
  ' "$pr" <<<"$pulls"; then
    pulls=$(gh api --paginate "repos/{owner}/{repo}/pulls?state=all&per_page=100") || {
      printf 'PR の一覧が取れない\n' >&2
      exit 2
    }
  fi
  node -e '
    const want = Number(process.argv[1]);
    const pulls = JSON.parse(require("fs").readFileSync(0, "utf8"));
    if (!Array.isArray(pulls)) {
      process.stderr.write("PR の一覧が配列ではない\n");
      process.exit(2);
    }
    const byNumber = new Map(pulls.map((p) => [Number(p.number), p]));
    if (!byNumber.has(want)) {
      process.stderr.write(want + " が見つからない\n");
      process.exit(2);
    }
    const headOf = (p) => (p.head && (p.head.ref || p.headRefName)) || "";
    const baseOf = (p) => (p.base && (p.base.ref || p.baseRefName)) || "";
    const isOpen = (p) => String(p.state || "open") === "open";
    const preferOpen = (nums) => {
      const uniq = [...new Set(nums)];
      const open = uniq.filter((n) => isOpen(byNumber.get(n) || {}));
      return open.length > 0 ? open : uniq;
    };
    const byHead = new Map();
    const byBase = new Map();
    for (const p of pulls) {
      const n = Number(p.number);
      const h = headOf(p);
      const b = baseOf(p);
      if (h) {
        if (!byHead.has(h)) byHead.set(h, []);
        byHead.get(h).push(n);
      }
      if (b) {
        if (!byBase.has(b)) byBase.set(b, []);
        byBase.get(b).push(n);
      }
    }
    const pick = (list, label) => {
      const uniq = preferOpen(list);
      if (uniq.length > 1) {
        process.stderr.write(label + " が複数ある: " + uniq.join(",") + "\n");
        process.exit(2);
      }
      return uniq[0];
    };
    const down = [];
    const seen = new Set([want]);
    let cur = byNumber.get(want);
    while (true) {
      const base = baseOf(cur);
      const cands = (byHead.get(base) || []).filter((n) => n !== Number(cur.number));
      if (cands.length === 0) break;
      const prev = pick(cands, base + " を head にする PR");
      if (seen.has(prev)) {
        process.stderr.write("スタックが循環している\n");
        process.exit(2);
      }
      seen.add(prev);
      down.push(prev);
      cur = byNumber.get(prev);
    }
    const up = [];
    cur = byNumber.get(want);
    while (true) {
      const head = headOf(cur);
      const cands = (byBase.get(head) || []).filter((n) => n !== Number(cur.number));
      if (cands.length === 0) break;
      const next = pick(cands, head + " を base にする PR");
      if (seen.has(next)) {
        process.stderr.write("スタックが循環している\n");
        process.exit(2);
      }
      seen.add(next);
      up.push(next);
      cur = byNumber.get(next);
    }
    process.stdout.write([...down.reverse(), want, ...up].join("\n") + "\n");
  ' "$pr" <<<"$pulls"
}

if from_api; then
  exit 0
fi
from_refs
