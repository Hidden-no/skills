#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
skill=$(cd "${1:-$here}" && pwd)
base=$skill/base.sh
chain=$skill/chain.sh
ensure=$skill/ensure.sh
size=$skill/size.sh
restack=$skill/restack.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ok() { printf 'ok %s\n' "$1"; }
ng() { printf 'ng %s\n' "$1" >&2; exit 1; }
field() { printf '%s\n' "$1" | awk -F= -v k="$2" '$1 == k { print $2 }'; }
same() { [ "$2" = "$3" ] || ng "$1: $2 / $3"; ok "$1"; }
fails() {
  local name=$1 want=${2:-2} got=0
  shift 2 || shift
  "$@" >/dev/null 2>&1 || got=$?
  same "$name" "$got" "$want"
}
lines() {
  local path=$1 n=$2 i
  mkdir -p "$(dirname "$path")"
  : >"$path"
  for ((i = 1; i <= n; i++)); do printf 'line %s\n' "$i" >>"$path"; done
}
save() { git add -A && git commit -qm "$1"; }

export GIT_CONFIG_GLOBAL=$work/gitconfig GIT_CONFIG_NOSYSTEM=1
git config --global user.name verify
git config --global user.email verify@example.invalid
git init -q "$work/app"
cd "$work/app"
git checkout -qb main
printf 'base\n' >README.md
printf 'one\n' >src.js
save init
git remote add origin "$work/app"
git update-ref refs/remotes/origin/main HEAD
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main

mkdir -p "$work/bin"
export FAKE_GH_WORK=$work
cat >"$work/gh-mock.js" <<'NODE'
const fs = require("fs");
const statePath = process.argv[2];
const args = process.argv.slice(3);
const state = JSON.parse(fs.readFileSync(statePath, "utf8"));
const save = () => fs.writeFileSync(statePath, JSON.stringify(state));
const fail = (msg, code = 1) => {
  process.stderr.write(msg + "\n");
  process.exit(code);
};
const pr = (n) => state.prs[String(n)];
const pulls = (want) => Object.values(state.prs).filter((p) => {
  const st = p.state || "open";
  if (!want || want === "all") return true;
  return st === want;
}).map((p) => ({
  number: p.number,
  state: p.state || "open",
  base: { ref: p.base },
  head: { ref: p.head },
  baseRefName: p.base,
  headRefName: p.head,
}));
const stackFor = (n) => (state.stacks || []).find((s) => (s.pull_requests || []).some((p) => Number(p.number) === Number(n)));
const stackView = (s) => ({
  id: s.number,
  number: s.number,
  base: { ref: s.base || "main" },
  open: true,
  pull_requests: (s.pull_requests || []).map((n) => {
    const p = pr(n) || { number: n, head: "unknown" };
    return { number: Number(n), state: p.state || "open", draft: false, merged_at: null, head: { ref: p.head, sha: "0".repeat(40) } };
  }),
});

if (args[0] === "pr" && args[1] === "view") {
  if (state.prView === "error") fail("gh: HTTP 401: Bad credentials");
  const branch = state.currentBranch;
  const found = Object.values(state.prs).find((p) => p.head === branch && (p.state || "open") === "open");
  if (!found) fail("no pull requests found for branch \"" + branch + "\"");
  process.stdout.write(JSON.stringify({ baseRefName: found.base, headRefName: found.head, number: found.number }));
  process.exit(0);
}
if (args[0] === "pr" && args[1] === "edit") {
  if (state.prEdit === "error") fail("gh: HTTP 401: Bad credentials");
  const n = args[2];
  const p = pr(n);
  if (!p) fail("gh: Not Found (HTTP 404)");
  let base = "";
  for (let i = 3; i < args.length; i++) {
    if (args[i] === "--base" || args[i] === "-B") base = args[++i] || "";
  }
  if (!base) fail("gh: --base が無い");
  p.base = base;
  save();
  process.stdout.write("https://github.com/example/app/pull/" + n + "\n");
  process.exit(0);
}
if (args[0] === "repo" && args[1] === "view") {
  process.stdout.write(JSON.stringify({ nameWithOwner: "example/app", defaultBranchRef: { name: state.defaultBranch || "main" } }));
  process.exit(0);
}
if (args[0] !== "api") fail("gh: 未対応 " + args.join(" "));

let method = "GET";
let path = "";
let input = false;
for (let i = 1; i < args.length; i++) {
  const a = args[i];
  if (a === "-X" || a === "--method") method = args[++i];
  else if (a === "--paginate" || a === "--slurp") continue;
  else if (a === "--input") { input = true; i++; }
  else if (a.startsWith("repos/")) path = a.replace("repos/{owner}/{repo}", "repos/example/app");
}
path = path.replace("repos/{owner}/{repo}", "repos/example/app");

if (path.startsWith("repos/example/app/stacks")) {
  if (state.api === "missing") fail("gh: Not Found (HTTP 404)");
  if (method === "GET" && (path === "repos/example/app/stacks" || path.startsWith("repos/example/app/stacks?"))) {
    const q = path.split("?")[1] || "";
    const params = new URLSearchParams(q);
    const want = params.get("pull_request");
    let stacks = state.stacks || [];
    if (want) stacks = stacks.filter((s) => (s.pull_requests || []).some((n) => Number(n) === Number(want)));
    process.stdout.write(JSON.stringify(stacks.map(stackView)));
    process.exit(0);
  }
  if (method === "POST" && path === "repos/example/app/stacks") {
    const body = JSON.parse(fs.readFileSync(0, "utf8"));
    const nums = body.pull_requests || [];
    if (nums.length < 2) fail("gh: Validation Failed (HTTP 422)");
    for (let i = 1; i < nums.length; i++) {
      const lower = pr(nums[i - 1]);
      const upper = pr(nums[i]);
      if (!lower || !upper) fail("gh: Validation Failed (HTTP 422)");
      if (upper.base !== lower.head) fail("gh: Validation Failed (HTTP 422)");
    }
    const number = (state.nextStack || 1);
    state.nextStack = number + 1;
    const stack = { number, base: pr(nums[0]).base, pull_requests: nums.map(Number) };
    state.stacks = state.stacks || [];
    state.stacks.push(stack);
    save();
    process.stdout.write(JSON.stringify(stackView(stack)));
    process.exit(0);
  }
  const add = path.match(/^repos\/example\/app\/stacks\/(\d+)\/add$/);
  if (method === "POST" && add) {
    const body = JSON.parse(fs.readFileSync(0, "utf8"));
    const stack = (state.stacks || []).find((s) => Number(s.number) === Number(add[1]));
    if (!stack) fail("gh: Not Found (HTTP 404)");
    const nums = body.pull_requests || [];
    const top = pr(stack.pull_requests[stack.pull_requests.length - 1]);
    if (!nums.length || !top || pr(nums[0]).base !== top.head) fail("gh: Validation Failed (HTTP 422)");
    for (let i = 1; i < nums.length; i++) {
      if (pr(nums[i]).base !== pr(nums[i - 1]).head) fail("gh: Validation Failed (HTTP 422)");
    }
    stack.pull_requests.push(...nums.map(Number));
    save();
    process.stdout.write(JSON.stringify(stackView(stack)));
    process.exit(0);
  }
}

if (method === "GET" && path.startsWith("repos/example/app/pulls?")) {
  const q = path.split("?")[1] || "";
  const want = new URLSearchParams(q).get("state") || "open";
  process.stdout.write(JSON.stringify(pulls(want)));
  process.exit(0);
}
const one = path.match(/^repos\/example\/app\/pulls\/(\d+)$/);
if (method === "GET" && one) {
  const p = pr(one[1]);
  if (!p) fail("gh: Not Found (HTTP 404)");
  process.stdout.write(JSON.stringify({
    number: p.number,
    state: p.state || "open",
    merged: Boolean(p.merged) || p.state === "merged",
    merged_at: p.merged || p.state === "merged" ? "2026-01-01T00:00:00Z" : null,
    base: { ref: p.base },
    head: { ref: p.head },
    baseRefName: p.base,
    headRefName: p.head,
  }));
  process.exit(0);
}
fail("gh: 未対応の api " + method + " " + path);
NODE
cat >"$work/bin/gh" <<GH
#!/usr/bin/env bash
set -euo pipefail
work=\${FAKE_GH_WORK:?}
state=\$work/gh-state.json
[ -f "\$state" ] || printf '%s\n' '{"defaultBranch":"main","currentBranch":"main","api":"ok","prs":{},"stacks":[]}' >"\$state"
exec node "\$work/gh-mock.js" "\$state" "\$@"
GH
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH"

write_state() { printf '%s\n' "$1" >"$work/gh-state.json"; }
reset_state() {
  write_state '{"defaultBranch":"main","currentBranch":"feature","api":"ok","nextStack":7,"prs":{"11":{"number":11,"base":"main","head":"feat-a"},"12":{"number":12,"base":"feat-a","head":"feat-b"},"13":{"number":13,"base":"feat-b","head":"feat-c"},"21":{"number":21,"base":"main","head":"other"}},"stacks":[]}'
}

reset_state
git checkout -qb feature
same 'PR が無ければデフォルトブランチ' "$("$base")" main
write_state '{"defaultBranch":"develop","currentBranch":"feature","api":"ok","prs":{},"stacks":[]}'
same 'デフォルトブランチ名を返す' "$("$base")" develop
reset_state
same '既存 PR があればその base.ref' "$("$base")" main
write_state '{"defaultBranch":"main","currentBranch":"feat-b","api":"ok","prs":{"12":{"number":12,"base":"feat-a","head":"feat-b"}},"stacks":[]}'
same '重ねた PR の base.ref' "$("$base")" feat-a
fails 'base の余分な引数' 2 "$base" extra

reset_state
write_state '{"defaultBranch":"main","currentBranch":"feat-c","api":"ok","nextStack":7,"prs":{"11":{"number":11,"base":"main","head":"feat-a"},"12":{"number":12,"base":"feat-a","head":"feat-b"},"13":{"number":13,"base":"feat-b","head":"feat-c"}},"stacks":[{"number":7,"base":"main","pull_requests":[11,12,13]}]}'
same 'API のスタックを下から出す' "$("$chain" 12)" $'11\n12\n13'
same 'API は先頭でも同じ並び' "$("$chain" 11)" $'11\n12\n13'
same 'API は末尾でも同じ並び' "$("$chain" 13)" $'11\n12\n13'

reset_state
same '未登録なら base/head を辿る' "$("$chain" 12)" $'11\n12\n13'
same 'フォールバックは下から' "$("$chain" 11)" $'11\n12\n13'
same '単独 PR は自分だけ' "$("$chain" 21)" 21

write_state '{"defaultBranch":"main","currentBranch":"feat-b","api":"missing","prs":{"11":{"number":11,"base":"main","head":"feat-a"},"12":{"number":12,"base":"feat-a","head":"feat-b"},"13":{"number":13,"base":"feat-b","head":"feat-c"}},"stacks":[]}'
same 'API 非対応でもフォールバックする' "$("$chain" 13)" $'11\n12\n13'
fails '無い PR' 2 "$chain" 99
fails 'chain の引数が無い' 2 "$chain"
fails '数字でない PR' 2 "$chain" x

reset_state
out=$("$ensure" --dry-run 11 12 13)
same 'dry-run は create' "$(field "$out" action)" create
same 'dry-run の印' "$(field "$out" dry_run)" 1
same 'dry-run ではスタックを作らない' "$(node -e 'const s=require(process.argv[1]); process.stdout.write(String((s.stacks||[]).length))' "$work/gh-state.json")" 0

out=$("$ensure" 11 12)
same '未登録なら create' "$(field "$out" action)" create
same '作ったスタック番号' "$(field "$out" stack)" 7
same 'create の並び' "$("$chain" 11)" $'11\n12'

out=$("$ensure" 11 12)
same '同じ create は冪等' "$(field "$out" action)" exists
same '冪等でも同じスタック' "$(field "$out" stack)" 7

out=$("$ensure" 11 12 13)
same '既存スタックへ add' "$(field "$out" action)" add
same 'add した番号' "$(field "$out" added)" 13
same 'add 後の並び' "$("$chain" 13)" $'11\n12\n13'

out=$("$ensure" 11 12 13)
same '同じ add は冪等' "$(field "$out" action)" exists

reset_state
fails 'base 不一致は拒否' 1 "$ensure" 11 13
err=$("$ensure" 11 13 2>&1 || true)
printf '%s\n' "$err" | grep -q 'base.ref' || ng "不一致の理由が無い: $err"
ok '不一致の理由を出す'

reset_state
"$ensure" 11 12 >/dev/null
node -e '
  const fs=require("fs");
  const p=process.argv[1];
  const s=JSON.parse(fs.readFileSync(p,"utf8"));
  s.prs["14"]={number:14,base:"feat-a",head:"other-b"};
  fs.writeFileSync(p, JSON.stringify(s));
' "$work/gh-state.json"
fails '既存と違う上は拒否' 1 "$ensure" 11 14

fails 'ensure の引数が足りない' 2 "$ensure" 11
fails 'ensure の数字でない引数' 2 "$ensure" 11 x

git checkout -q main
git checkout -qb size-small
printf 'two\n' >>src.js
save small
out=$("$size" main) && code=0 || code=$?
same '小さな変更は over 0' "$(field "$out" over)" 0
same '小さな変更の終了コード' "$code" 0
[ "$(field "$out" L)" -gt 0 ] || ng '小さな変更の L が 0'
ok '小さな変更の L は 1 以上'

git checkout -qb size-docs main
printf 'note\n' >>README.md
printf 'lock\n' >package-lock.json
mkdir -p dist
printf 'img\n' >shot.png
printf 'gen\n' >dist/out.js
save docs
out=$("$size" main)
same '対象外だけなら L は 0' "$(field "$out" L)" 0
same '対象外だけなら over 0' "$(field "$out" over)" 0

git checkout -qb size-400 main
lines src/limit.js 400
save limit
out=$("$size" main)
same '400 行は超えない' "$(field "$out" L)" 400
same '400 行は over 0' "$(field "$out" over)" 0

git checkout -qb size-401 main
lines src/over.js 401
save over
set +e
out=$("$size" main)
code=$?
set -e
same '401 行は over 1' "$(field "$out" over)" 1
same '401 行の L' "$(field "$out" L)" 401
same '401 行の終了コード' "$code" 1
same 'limit は 400' "$(field "$out" limit)" 400

git checkout -qb size-default main
printf 'x\n' >>src.js
save default
reset_state
write_state '{"defaultBranch":"main","currentBranch":"size-default","api":"ok","prs":{},"stacks":[]}'
out=$("$size")
same 'base 省略時は base.sh の結果' "$(field "$out" base)" main
same 'base 省略でも測れる' "$(field "$out" over)" 0

fails '無い base' 2 "$size" origin/none
fails 'size の余分な引数' 2 "$size" main extra

# 1. stale local main must not win over origin/main
git checkout -q main
git checkout -qb stale-mid main
lines src/stale.js 50
save stale-mid
stale_tip=$(git rev-parse HEAD)
git checkout -qb stale-feature
lines src/fresh.js 10
save stale-feature
git update-ref refs/remotes/origin/main "$stale_tip"
out=$("$size" main)
same '古いローカル main より origin/main で測る' "$(field "$out" L)" 10
same 'origin/main 基準なら over 0' "$(field "$out" over)" 0
git update-ref refs/remotes/origin/main "$(git rev-parse main)"

# local-only fallback when origin/main is absent
git update-ref -d refs/remotes/origin/main
git checkout -qb local-only main
printf 'local\n' >>src.js
save local-only
out=$("$size" main)
[ "$(field "$out" L)" -gt 0 ] || ng 'origin が無くてもローカル main で測れない'
ok 'リモートが無ければローカル ref に落ちる'
git update-ref refs/remotes/origin/main "$(git rev-parse main)"

# 2. closed PR reusing a head name must not break fallback
write_state '{"defaultBranch":"main","currentBranch":"feat-b","api":"missing","prs":{"5":{"number":5,"base":"main","head":"feat-a","state":"closed"},"11":{"number":11,"base":"main","head":"feat-a","state":"open"},"12":{"number":12,"base":"feat-a","head":"feat-b","state":"open"},"14":{"number":14,"base":"feat-a","head":"old-b","state":"closed"}},"stacks":[]}'
same '閉じた同名 head があっても開いている PR を辿る' "$("$chain" 12)" $'11\n12'
same '閉じた同名 base があっても上を辿る' "$("$chain" 11)" $'11\n12'

# 3. gh pr view errors other than missing PR must fail
write_state '{"defaultBranch":"main","currentBranch":"feat-b","api":"ok","prView":"error","prs":{"12":{"number":12,"base":"feat-a","head":"feat-b"}},"stacks":[]}'
fails 'pr view の認証エラーは失敗' 2 "$base"
write_state '{"defaultBranch":"main","currentBranch":"feature","api":"ok","prs":{},"stacks":[]}'
same 'PR が無いときだけデフォルトへ落ちる' "$("$base")" main

# 4. missing PRs must not register
reset_state
fails '無い PR では ensure が落ちる' 2 "$ensure" 11 99
same '無い PR ではスタックを作らない' "$(node -e 'const s=require(process.argv[1]); process.stdout.write(String((s.stacks||[]).length))' "$work/gh-state.json")" 0
fails '無い PR の dry-run も落ちる' 2 "$ensure" --dry-run 98 99

# 5. stacked upper branch without a PR must not measure against default
git checkout -q main
git checkout -qb stack-accounts
lines src/accounts.js 220
save stack-accounts
git checkout -qb stack-billing
lines src/billing.js 220
save stack-billing
write_state '{"defaultBranch":"main","currentBranch":"stack-billing","api":"ok","prs":{},"stacks":[]}'
set +e
out=$("$size")
code=$?
set -e
same 'PR 前の上枝は下の枝を向き先にする' "$(field "$out" base)" stack-accounts
same 'PR 前の上枝の L は上の差分だけ' "$(field "$out" L)" 220
same 'PR 前の上枝は over 0' "$(field "$out" over)" 0
same 'PR 前の上枝の終了コード' "$code" 0
out=$("$size" stack-accounts)
same '明示した下枝でも同じ L' "$(field "$out" L)" 220

rs_state() { printf '%s\n' "$1" >"$work/gh-state.json"; }
rs_pr_base() {
  node -e 'const s=require(process.argv[1]); process.stdout.write(String((s.prs[process.argv[2]]||{}).base||""))' "$work/gh-state.json" "$1"
}
rs_has() { git -C "$work/rs" merge-base --is-ancestor "$1" "$2"; }
rs_setup() {
  rm -rf "$work/rs.git" "$work/rs"
  git init -q --bare -b main "$work/rs.git"
  git clone -q "$work/rs.git" "$work/rs" 2>/dev/null
  git -C "$work/rs" checkout -qb main
  printf 'base\n' >"$work/rs/README.md"
  git -C "$work/rs" add README.md
  git -C "$work/rs" commit -qm init
  git -C "$work/rs" push -q origin main
  git -C "$work/rs" checkout -qb feat-a
  printf 'a\n' >"$work/rs/a.txt"
  git -C "$work/rs" add a.txt
  git -C "$work/rs" commit -qm feat-a
  git -C "$work/rs" push -q -u origin feat-a
  git -C "$work/rs" checkout -qb feat-b
  printf 'b\n' >"$work/rs/b.txt"
  git -C "$work/rs" add b.txt
  git -C "$work/rs" commit -qm feat-b
  git -C "$work/rs" push -q -u origin feat-b
  git -C "$work/rs" checkout -qb feat-c
  printf 'c\n' >"$work/rs/c.txt"
  git -C "$work/rs" add c.txt
  git -C "$work/rs" commit -qm feat-c
  git -C "$work/rs" push -q -u origin feat-c
  git -C "$work/rs" checkout -q feat-b
}
rs_fix_lower() {
  git -C "$work/rs" checkout -q feat-a
  printf 'a2\n' >>"$work/rs/a.txt"
  git -C "$work/rs" add a.txt
  git -C "$work/rs" commit -qm 'fix feat-a'
  git -C "$work/rs" push -q origin feat-a
  git -C "$work/rs" checkout -q feat-b
}
rs_merge_lower() {
  git -C "$work/rs" checkout -q main
  git -C "$work/rs" merge -q --no-edit feat-a
  git -C "$work/rs" push -q origin main
  git -C "$work/rs" checkout -q feat-b
}

fails 'restack の数字でない引数' 2 "$restack" x
fails 'restack の余分な引数' 2 "$restack" 12 13

rs_setup
rs_state '{"defaultBranch":"main","currentBranch":"feat-b","api":"ok","prs":{"11":{"number":11,"base":"main","head":"feat-a","state":"open"},"12":{"number":12,"base":"feat-a","head":"feat-b","state":"open"}},"stacks":[{"number":7,"base":"main","pull_requests":[11,12]}]}'
rs_fix_lower
before=$(git -C "$work/rs" rev-parse feat-b)
(cd "$work/rs" && "$restack" 12) >/dev/null
git -C "$work/rs" fetch -q origin
rs_has origin/feat-a origin/feat-b || ng '下の直しが上に入っていない'
ok '下 PR 修正後に上 PR が取り込む'
same '取り込み後も上の向き先は下の枝' "$(rs_pr_base 12)" feat-a
[ "$(git -C "$work/rs" rev-parse feat-b)" != "$before" ] || ng '上の枝が進んでいない'
ok '上の枝が進む'
same '終了後は元の枝' "$(git -C "$work/rs" rev-parse --abbrev-ref HEAD)" feat-b
[ -z "$(git -C "$work/rs" status --porcelain)" ] || ng '取り込み後に作業ツリーが汚れた'
ok '取り込み後も作業ツリーはきれい'

after=$(git -C "$work/rs" rev-parse origin/feat-b)
(cd "$work/rs" && "$restack" 12) >/dev/null
git -C "$work/rs" fetch -q origin
same 'すでに最新なら上の枝は動かない' "$(git -C "$work/rs" rev-parse origin/feat-b)" "$after"
ok 'すでに最新なら冪等'

rs_setup
rs_state '{"defaultBranch":"main","currentBranch":"feat-b","api":"ok","prs":{"11":{"number":11,"base":"main","head":"feat-a","state":"closed","merged":true},"12":{"number":12,"base":"feat-a","head":"feat-b","state":"open"}},"stacks":[{"number":7,"base":"main","pull_requests":[11,12]}]}'
rs_merge_lower
(cd "$work/rs" && "$restack") >/dev/null
git -C "$work/rs" fetch -q origin
same '下のマージ後は上の向き先を main にする' "$(rs_pr_base 12)" main
rs_has origin/main origin/feat-b || ng '下のマージ後に main が入っていない'
ok '下 PR マージ後に base 付け替えと main 取り込み'
same '省略時も元の枝へ戻る' "$(git -C "$work/rs" rev-parse --abbrev-ref HEAD)" feat-b

rs_setup
rs_state '{"defaultBranch":"main","currentBranch":"feat-c","api":"ok","prs":{"11":{"number":11,"base":"main","head":"feat-a","state":"open"},"12":{"number":12,"base":"feat-a","head":"feat-b","state":"open"},"13":{"number":13,"base":"feat-b","head":"feat-c","state":"open"}},"stacks":[{"number":7,"base":"main","pull_requests":[11,12,13]}]}'
rs_fix_lower
git -C "$work/rs" checkout -q feat-c
(cd "$work/rs" && "$restack" 13) >/dev/null
git -C "$work/rs" fetch -q origin
rs_has origin/feat-a origin/feat-b || ng '3 段の中段に下の直しが無い'
rs_has origin/feat-b origin/feat-c || ng '3 段の上段に中段が入っていない'
rs_has origin/feat-a origin/feat-c || ng '3 段の上段に下の直しが無い'
ok '3 段スタックを下から連鎖して取り込む'
same '3 段の終了後は元の枝' "$(git -C "$work/rs" rev-parse --abbrev-ref HEAD)" feat-c

rs_setup
rs_state '{"defaultBranch":"main","currentBranch":"feat-b","api":"ok","prs":{"11":{"number":11,"base":"main","head":"feat-a","state":"open"},"12":{"number":12,"base":"feat-a","head":"feat-b","state":"open"}},"stacks":[{"number":7,"base":"main","pull_requests":[11,12]}]}'
git -C "$work/rs" checkout -q feat-a
printf 'conflict-a\n' >"$work/rs/conflict.txt"
git -C "$work/rs" add conflict.txt
git -C "$work/rs" commit -qm conflict-a
git -C "$work/rs" push -q origin feat-a
git -C "$work/rs" checkout -q feat-b
printf 'conflict-b\n' >"$work/rs/conflict.txt"
git -C "$work/rs" add conflict.txt
git -C "$work/rs" commit -qm conflict-b
git -C "$work/rs" push -q origin feat-b
before=$(git -C "$work/rs" rev-parse feat-b)
set +e
err=$(cd "$work/rs" && "$restack" 12 2>&1)
code=$?
set -e
same 'コンフリクトは非 0' "$code" 1
printf '%s\n' "$err" | grep -q 'PR 12' || ng "コンフリクトに PR 番号が無い: $err"
printf '%s\n' "$err" | grep -q 'feat-b' || ng "コンフリクトに対象ブランチが無い: $err"
printf '%s\n' "$err" | grep -q 'feat-a' || ng "コンフリクトに base が無い: $err"
ok 'コンフリクト時に PR と枝を出す'
same 'コンフリクト後も上の枝は元のまま' "$(git -C "$work/rs" rev-parse feat-b)" "$before"
same 'コンフリクト後は元の枝' "$(git -C "$work/rs" rev-parse --abbrev-ref HEAD)" feat-b
[ -z "$(git -C "$work/rs" status --porcelain)" ] || ng 'コンフリクト後に作業ツリーが汚れた'
ok 'コンフリクトは abort して作業ツリーを戻す'
[ ! -f "$work/rs/.git/MERGE_HEAD" ] || ng 'MERGE_HEAD が残っている'
ok 'コンフリクト後に merge は残らない'

rs_setup
rs_state '{"defaultBranch":"main","currentBranch":"feat-b","api":"ok","prs":{"11":{"number":11,"base":"main","head":"feat-a","state":"open"},"12":{"number":12,"base":"feat-a","head":"feat-b","state":"open"}},"stacks":[{"number":7,"base":"main","pull_requests":[11,12]}]}'
printf 'dirty\n' >"$work/rs/dirty.txt"
fails 'dirty working tree は拒否' 1 bash -c 'cd "$1" && "$2" 12' _ "$work/rs" "$restack"
[ -f "$work/rs/dirty.txt" ] || ng '拒否したのに dirty ファイルが消えた'
ok 'dirty 拒否は作業ツリーを触らない'
same 'dirty 拒否後も元の枝' "$(git -C "$work/rs" rev-parse --abbrev-ref HEAD)" feat-b
rm -f "$work/rs/dirty.txt"

rs_setup
rs_state '{"defaultBranch":"main","currentBranch":"feat-b","api":"ok","prView":"error","prs":{"12":{"number":12,"base":"feat-a","head":"feat-b","state":"open"}},"stacks":[]}'
fails 'gh の失敗は非 0' 2 bash -c 'cd "$1" && "$2"' _ "$work/rs" "$restack"
rs_state '{"defaultBranch":"main","currentBranch":"feat-b","api":"ok","prEdit":"error","prs":{"11":{"number":11,"base":"main","head":"feat-a","state":"closed","merged":true},"12":{"number":12,"base":"feat-a","head":"feat-b","state":"open"}},"stacks":[{"number":7,"base":"main","pull_requests":[11,12]}]}'
rs_merge_lower
fails 'base 付け替えの gh 失敗は非 0' 2 bash -c 'cd "$1" && "$2" 12' _ "$work/rs" "$restack"
same '付け替え失敗でも向き先は元のまま' "$(rs_pr_base 12)" feat-a

rs_setup
rs_state '{"defaultBranch":"main","currentBranch":"feat-b","api":"ok","prs":{"11":{"number":11,"base":"main","head":"feat-a","state":"open"},"12":{"number":12,"base":"feat-a","head":"feat-b","state":"open"}},"stacks":[{"number":7,"base":"main","pull_requests":[11,12]}]}'
rs_fix_lower
before=$(git -C "$work/rs" rev-parse origin/feat-b)
out=$(cd "$work/rs" && "$restack" --dry-run 12)
same 'dry-run の印' "$(field "$out" dry_run)" 1
same 'dry-run は merge 予定を出す' "$(printf '%s\n' "$out" | awk 'BEGIN{p=0} /^open=12$/{p=1} p && /^merge=/{print $0; exit}' | awk -F= '{print $2}')" 1
git -C "$work/rs" fetch -q origin
same 'dry-run は上の枝を動かさない' "$(git -C "$work/rs" rev-parse origin/feat-b)" "$before"
same 'dry-run は向き先を変えない' "$(rs_pr_base 12)" feat-a

rs_setup
rs_state '{"defaultBranch":"main","currentBranch":"feat-b","api":"ok","prs":{"11":{"number":11,"base":"main","head":"feat-a","state":"open"},"12":{"number":12,"base":"feat-a","head":"feat-b","state":"open"}},"stacks":[{"number":7,"base":"main","pull_requests":[11,12]}]}'
rs_fix_lower
git -C "$work/rs" checkout -q feat-b
printf 'local only unpushed\n' >"$work/rs/local-only.txt"
git -C "$work/rs" add local-only.txt
git -C "$work/rs" commit -qm 'local only unpushed'
remote_before=$(git -C "$work/rs" rev-parse origin/feat-b)
local_tip=$(git -C "$work/rs" rev-parse feat-b)
set +e
err=$(cd "$work/rs" && "$restack" 12 2>&1)
code=$?
set -e
same '未 push のローカルコミットは非 0' "$code" 1
printf '%s\n' "$err" | grep -q 'feat-b' || ng "未 push の理由に枝が無い: $err"
printf '%s\n' "$err" | grep -Eq '未 push|未公開' || ng "未 push の理由が無い: $err"
ok '未 push の理由を出す'
git -C "$work/rs" fetch -q origin
same '未 push では origin/feat-b を動かさない' "$(git -C "$work/rs" rev-parse origin/feat-b)" "$remote_before"
if git -C "$work/rs" cat-file -e origin/feat-b:local-only.txt 2>/dev/null; then
  ng '未 push のコミットが origin/feat-b に載った'
fi
ok '未 push のコミットはリモートに載らない'
same '未 push 拒否後もローカル先端は残る' "$(git -C "$work/rs" rev-parse feat-b)" "$local_tip"
same '未 push 拒否後は元の枝' "$(git -C "$work/rs" rev-parse --abbrev-ref HEAD)" feat-b
[ -z "$(git -C "$work/rs" status --porcelain)" ] || ng '未 push 拒否後に作業ツリーが汚れた'
ok '未 push 拒否後も作業ツリーはきれい'

ok 'check.sh を完了'
