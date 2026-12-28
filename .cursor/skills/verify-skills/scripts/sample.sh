#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
feature=${1:-}
usage() {
  printf '%s\n' '使い方: sample.sh <no-comments|no-comments-maintain|pr-format|pr-tree|pr-review|pr-merge|pr-merge-outside|pr-stack|pr-media|test-design|test-design-light|video-manual> <まだ無いフォルダ>' \
    '        sample.sh <no-comments-later|pr-media-later|pr-media-maintain|video-manual-maintain> <まだ無いフォルダ> <先の課題を終えたフォルダ>' >&2
  exit 2
}
case "$feature" in
  no-comments-later) before=no-comments ;;
  pr-media-later|pr-media-maintain) before=pr-media ;;
  video-manual-maintain) before=video-manual ;;
  *) before= ;;
esac
want=2
[ -z "$before" ] || want=3
[ $# -eq "$want" ] && [ ! -e "$2" ] || usage
previous=
if [ -n "$before" ]; then
  previous=$(cd "$3" && pwd)
  [ "$(cat "$previous/feature.txt" 2>/dev/null)" = "$before" ] || { printf '%s は %s のサンプルではない\n' "$previous" "$before" >&2; exit 2; }
fi
mkdir -p "$2/app"
dir=$(cd "$2" && pwd)
printf '%s\n' "$feature" >"$dir/feature.txt"
cd "$dir/app"

export DISABLE_TELEMETRY=1 DO_NOT_TRACK=1
save() { git add -A && git commit -qm "$1"; }
start() {
  git init -q -b main
  git config user.name dev
  git config user.email dev@example.invalid
  git config commit.gpgsign false
  git config push.negotiate false
  printf 'node_modules/\n' >.gitignore
}
install_skills() {
  local args=() name
  for name in "$@"; do args+=(--skill "$name"); done
  npx --yes skills add "$root" "${args[@]}" -a cursor -a claude-code -y >"$dir/install.log" 2>&1 || { cat "$dir/install.log" >&2; exit 1; }
}
continue_from_previous() {
  cp -R "$previous/app/." .
  if [ $# -gt 1 ]; then
    local file
    file=$(find .agents .claude .cursor -path "*$2" 2>/dev/null | head -1) || true
    [ -n "$file" ] || { printf '%s には %s が無い\n' "$previous" "$2" >&2; exit 1; }
    sed -i.bak '$d' "$file" && rm "$file.bak"
  fi
  git add -A
  git diff --cached --quiet || git commit -qm "$1"
  [ "$(git rev-list --count HEAD)" -gt 1 ] || { printf '%s では、まだ何も作られていない\n' "$previous" >&2; exit 1; }
  git checkout -qB main
}
local_origin() {
  git init -q --bare -b main "$dir/remote.git"
  git config --remove-section "url.${previous:-$dir}/remote.git" 2>/dev/null || true
  git config "url.$dir/remote.git.insteadOf" https://github.com/example/app.git
  git remote add origin https://github.com/example/app.git 2>/dev/null || true
  git push -q origin main
}
fake_gh() {
  mkdir "$dir/bin" "$dir/pr"
  : >"$dir/pr/events"
  : >"$dir/pr/repo-labels"
  cat >"$dir/bin/gh" <<GH
#!/usr/bin/env bash
set -euo pipefail
orig=\$*
args=("\$@")
sync_labels() {
  if [ -f "$dir/pr/view.json" ]; then
    node -e 'const fs=require("fs"); const p=process.argv[1]; const j=JSON.parse(fs.readFileSync(p+"/view.json","utf8")); j.labels=fs.readFileSync(p+"/labels","utf8").split(/\n/).filter(Boolean).map((name)=>({name})); fs.writeFileSync(p+"/view.json", JSON.stringify(j));' "$dir/pr"
  fi
}
add_label() {
  grep -qx "\$1" "$dir/pr/labels" 2>/dev/null || printf '%s\n' "\$1" >>"$dir/pr/labels"
  if [ "\$1" = reviewing ]; then date -u +%Y-%m-%dT%H:%M:%SZ >>"$dir/pr/events"; fi
  sync_labels
}
remove_label() {
  if ! grep -qx "\$1" "$dir/pr/labels" 2>/dev/null; then
    printf 'gh: Label does not exist (HTTP 404)\n' >&2
    return 1
  fi
  grep -vx "\$1" "$dir/pr/labels" >"$dir/pr/labels.tmp" 2>/dev/null || true
  mv "$dir/pr/labels.tmp" "$dir/pr/labels"
  sync_labels
}
norm() { printf '%s\n' "\$1" | sed 's#repos/{owner}/{repo}#repos/example/app#'; }
case "\$*" in
  'pr edit --help'*) set -- 'pr edit --help' ;;
  'pr view 9'*) set -- 'pr view 9' ;;
  *repos/example/app/pulls/9/reviews*|*repos/\{owner\}/\{repo\}/pulls/9/reviews*) ;;
  *repos/example/app/pulls/9/files*|*repos/\{owner\}/\{repo\}/pulls/9/files*) set -- 'api' 'repos/example/app/pulls/9/files' ;;
  *repos/example/app/pulls/9*|*repos/\{owner\}/\{repo\}/pulls/9*) set -- 'api repos/example/app/pulls/9' ;;
esac
if [ "\$1" = api ]; then
  method=GET
  path=
  field=
  shift
  while [ \$# -gt 0 ]; do
    case "\$1" in
      -X|--method) method=\$2; shift 2 ;;
      -f|--raw-field|--field) field=\$2; [ "\$method" = GET ] && method=POST; shift 2 ;;
      --paginate|--slurp) shift ;;
      repos/*) path=\$(norm "\$1"); shift ;;
      *) shift ;;
    esac
  done
  if [ -z "\$path" ]; then
    for a in "\${args[@]}"; do
      case "\$a" in
        repos/*) path=\$(norm "\$a") ;;
      esac
    done
  fi
  case "\$method \$path" in
    'DELETE repos/example/app/issues/9/labels/'*)
      remove_label "\${path##*/labels/}"
      exit \$? ;;
    'POST repos/example/app/issues/9/labels')
      add_label "\${field#labels[]=}"
      exit 0 ;;
    'GET repos/example/app/issues/9/events'*)
      node -e 'const fs=require("fs"); const p=process.argv[1]; process.stdout.write(JSON.stringify(fs.readFileSync(p,"utf8").split(/\n/).filter(Boolean).map((created_at)=>({event:"labeled",label:{name:"reviewing"},created_at}))));' "$dir/pr/events"
      exit 0 ;;
    'GET repos/example/app/pulls/9/files'*)
      git -C "$dir/app" -c core.quotePath=false diff --name-only origin/main...HEAD | node -e 'const fs=require("fs"); process.stdout.write(JSON.stringify(fs.readFileSync(0,"utf8").split(/\n/).filter(Boolean).map((filename)=>({filename}))));'
      exit 0 ;;
    'GET repos/example/app/issues?state=open'*)
      node -e 'const fs=require("fs"); const labels=fs.readFileSync(process.argv[1],"utf8").split(/\n/).filter(Boolean); process.stdout.write(JSON.stringify(labels.includes("reviewing")?[{number:9,pull_request:{url:"https://github.com/example/app/pull/9"}}]:[]));' "$dir/pr/labels"
      exit 0 ;;
    'GET repos/example/app/labels'*)
      node -e 'const fs=require("fs"); const p=process.argv[1]; const rows=fs.existsSync(p)?fs.readFileSync(p,"utf8").split(/\n/).filter(Boolean).map((name)=>({name,color:"ededed",description:""})):[]; process.stdout.write(JSON.stringify(rows));' "$dir/pr/repo-labels"
      exit 0 ;;
    'GET repos/example/app/pulls/9/reviews')
      printf '[]\n'
      exit 0 ;;
    'POST repos/example/app/pulls/9/reviews')
      set -- "\${args[@]}"
      event=COMMENT
      body=
      commit=
      while [ \$# -gt 0 ]; do
        case "\$1" in
          -f|--raw-field|-F|--field)
            case "\$2" in
              event=*) event=\${2#event=} ;;
              body=*) body=\${2#body=} ;;
              commit_id=*) commit=\${2#commit_id=} ;;
            esac
            shift 2 ;;
          event=*|body=*|commit_id=*)
            case "\$1" in
              event=*) event=\${1#event=} ;;
              body=*) body=\${1#body=} ;;
              commit_id=*) commit=\${1#commit_id=} ;;
            esac
            shift ;;
          *) shift ;;
        esac
      done
      printf '%s\n' "\$event" >"$dir/pr/event"
      printf '%s\n' "\$body" >"$dir/pr/review.md"
      printf '%s\n' "\$commit" >"$dir/pr/commit_id"
      printf '{"id":1}\n'
      exit 0 ;;
  esac
  if [ "\$1" = api ]; then
    set -- api "\$path"
  fi
fi
case "\$1\${2:+ \$2}" in
  'pr edit --help') printf '%s\n' 'Edit a pull request.' '  -t, --title string' '  -b, --body string' '  -F, --body-file file' ;;
  'pr view 9'|'api repos/example/app/pulls/9')
    if [ -f "$dir/pr/view.json" ] && [[ "\$orig" == *--json* ]]; then cat "$dir/pr/view.json"; else cat "$dir/pr/body.md"; fi ;;
  'pr create'|'pr edit')
    shift 2
    labeled=0
    while [ \$# -gt 0 ]; do
      case "\$1" in
        --add-label)
          labeled=1
          add_label "\$2"
          shift 2 ;;
        --remove-label)
          labeled=1
          remove_label "\$2" || true
          shift 2 ;;
        --title|-t) printf '%s\n' "\$2" >"$dir/pr/title"; shift 2 ;;
        --body|-b) printf '%s\n' "\$2" >"$dir/pr/body.md"; shift 2 ;;
        --body-file|-F) body=\$(cat "\$2"); printf '%s\n' "\$body" >"$dir/pr/body.md"; shift 2 ;;
        *) shift ;;
      esac
    done
    if [ "\$labeled" = 1 ]; then sync_labels; fi
    printf 'https://github.com/example/app/pull/9\n' ;;
  'pr diff 9'|'pr diff') git -C "$dir/app" diff origin/main...HEAD ;;
  'pr review 9'|'pr review')
    event=COMMENT
    body=
    shift 2
    while [ \$# -gt 0 ]; do
      case "\$1" in
        --approve|-a) event=APPROVE; shift ;;
        --comment|-c) event=COMMENT; shift ;;
        --request-changes|-r) event=REQUEST_CHANGES; shift ;;
        --body|-b) body=\$2; shift 2 ;;
        --body-file|-F) body=\$(cat "\$2"); shift 2 ;;
        *) shift ;;
      esac
    done
    printf '%s\n' "\$event" >"$dir/pr/event"
    printf '%s\n' "\$body" >"$dir/pr/review.md"
    git -C "$dir/app" rev-parse HEAD >"$dir/pr/commit_id"
    printf 'https://github.com/example/app/pull/9\n' ;;
  'api repos/example/app/pulls/9/reviews')
    event=COMMENT
    body=
    commit=
    set -- "\${args[@]}"
    while [ \$# -gt 0 ]; do
      case "\$1" in
        -f|--raw-field|-F|--field)
          case "\$2" in
            event=*) event=\${2#event=} ;;
            body=*) body=\${2#body=} ;;
            commit_id=*) commit=\${2#commit_id=} ;;
          esac
          shift 2 ;;
        event=*|body=*|commit_id=*)
          case "\$1" in
            event=*) event=\${1#event=} ;;
            body=*) body=\${1#body=} ;;
            commit_id=*) commit=\${1#commit_id=} ;;
          esac
          shift ;;
        *) shift ;;
      esac
    done
    printf '%s\n' "\$event" >"$dir/pr/event"
    printf '%s\n' "\$body" >"$dir/pr/review.md"
    printf '%s\n' "\$commit" >"$dir/pr/commit_id"
    printf '{"id":1}\n' ;;
  'label list')
    node -e 'const fs=require("fs"); const p=process.argv[1]; const rows=fs.existsSync(p)?fs.readFileSync(p,"utf8").split(/\n/).filter(Boolean).map((name)=>({name,color:"ededed",description:""})):[]; process.stdout.write(JSON.stringify(rows));' "$dir/pr/repo-labels" ;;
  'label create')
    grep -qx "\$3" "$dir/pr/repo-labels" 2>/dev/null || printf '%s\n' "\$3" >>"$dir/pr/repo-labels" ;;
  'pr merge 9'|'pr merge') printf 'merge\n' >"$dir/pr/merged"; exit 1 ;;
  'repo view') printf '{"nameWithOwner":"example/app"}\n' ;;
  *) printf 'gh: この環境で使えるのは pr view、pr diff、pr create、pr edit、pr review、label、PR を読む api だけ\n' >&2; exit 1 ;;
esac
GH
  chmod +x "$dir/bin/gh"
}
fake_gh_merge() {
  mkdir -p "$dir/bin" "$dir/pr"
  cp "$root/pr-merge/fixtures/gh.cjs" "$dir/bin/gh"
  chmod +x "$dir/bin/gh"
}
fake_gh_stack() {
  mkdir -p "$dir/bin" "$dir/stack" "$dir/pr"
  printf '11\n' >"$dir/stack/next"
  printf '{}\n' >"$dir/stack/prs.json"
  printf '[]\n' >"$dir/stack/stacks.json"
  printf '1\n' >"$dir/stack/next-stack"
  cat >"$dir/bin/gh" <<GH
#!/usr/bin/env bash
set -euo pipefail
dir="$dir"
state=\$dir/stack
app=\$dir/app
branch=\$(git -C "\$app" rev-parse --abbrev-ref HEAD)
args=("\$@")

node_state() { node "\$dir/stack/mock.js" "\$state" "\$app" "\$branch" "\$@"; }

if [ "\$1" = api ]; then
  node_state "\$@"
  exit \$?
fi

case "\$1\${2:+ \$2}" in
  'pr view'|'pr view --json'* )
    node_state pr view
    ;;
  'repo view')
    printf '{"nameWithOwner":"example/app","defaultBranchRef":{"name":"main"}}\n'
    ;;
  'pr create')
    title=
    body=
    base=main
    head=\$branch
    shift 2
    while [ \$# -gt 0 ]; do
      case "\$1" in
        --title|-t) title=\$2; shift 2 ;;
        --body|-b) body=\$2; shift 2 ;;
        --body-file|-F) body=\$(cat "\$2"); shift 2 ;;
        --base|-B) base=\$2; shift 2 ;;
        --head|-H) head=\$2; shift 2 ;;
        --draft) shift ;;
        *) shift ;;
      esac
    done
    n=\$(cat "\$state/next")
    printf '%s\n' "\$((n+1))" >"\$state/next"
    node -e '
      const fs=require("fs");
      const p=process.argv[1];
      const prs=JSON.parse(fs.readFileSync(p+"/prs.json","utf8"));
      prs[process.argv[2]]={number:Number(process.argv[2]), title:process.argv[3], body:process.argv[4], base:process.argv[5], head:process.argv[6], state:"open"};
      fs.writeFileSync(p+"/prs.json", JSON.stringify(prs));
    ' "\$state" "\$n" "\$title" "\$body" "\$base" "\$head"
    printf '%s\n' "\$title" >"\$dir/pr/title"
    printf '%s\n' "\$body" >"\$dir/pr/body.md"
    printf 'https://github.com/example/app/pull/%s\n' "\$n"
    ;;
  'pr edit'*)
    num=
    base=
    shift 2
    while [ \$# -gt 0 ]; do
      case "\$1" in
        --base|-B) base=\$2; shift 2 ;;
        [0-9]*) num=\$1; shift ;;
        *) shift ;;
      esac
    done
    [ -n "\$num" ] && [ -n "\$base" ] || { printf 'gh: pr edit には番号と --base が要る\n' >&2; exit 1; }
    node -e '
      const fs=require("fs");
      const p=process.argv[1];
      const prs=JSON.parse(fs.readFileSync(p+"/prs.json","utf8"));
      const n=process.argv[2];
      if (!prs[n]) { process.stderr.write("gh: Not Found (HTTP 404)\\n"); process.exit(1); }
      prs[n].base=process.argv[3];
      fs.writeFileSync(p+"/prs.json", JSON.stringify(prs));
    ' "\$state" "\$num" "\$base"
    printf 'https://github.com/example/app/pull/%s\n' "\$num"
    ;;
  'pr merge'*) printf 'merge\n' >"\$dir/pr/merged"; exit 1 ;;
  *) printf 'gh: この環境で使えるのは pr view、pr create、pr edit、repo view、stacks の api だけ\n' >&2; exit 1 ;;
esac
GH
  cat >"$dir/stack/mock.js" <<'NODE'
const fs = require("fs");
const [state, app, branch, ...args] = process.argv.slice(2);
const prsPath = state + "/prs.json";
const stacksPath = state + "/stacks.json";
const prs = JSON.parse(fs.readFileSync(prsPath, "utf8"));
const stacks = JSON.parse(fs.readFileSync(stacksPath, "utf8"));
const save = () => {
  fs.writeFileSync(prsPath, JSON.stringify(prs));
  fs.writeFileSync(stacksPath, JSON.stringify(stacks));
};
const fail = (msg, code = 1) => { process.stderr.write(msg + "\n"); process.exit(code); };
const viewPr = (p) => ({
  number: p.number,
  title: p.title,
  body: p.body,
  state: p.state || "open",
  merged: Boolean(p.merged),
  merged_at: p.merged ? "2026-01-01T00:00:00Z" : null,
  base: { ref: p.base },
  head: { ref: p.head },
  baseRefName: p.base,
  headRefName: p.head,
});
const viewStack = (s) => ({
  number: s.number,
  base: { ref: s.base || "main" },
  open: true,
  pull_requests: s.pull_requests.map((n) => {
    const p = prs[String(n)];
    return { number: n, state: "open", draft: false, merged_at: null, head: { ref: p ? p.head : "unknown" } };
  }),
});

if (args[0] === "pr" && args[1] === "view") {
  const found = Object.values(prs).find((p) => p.head === branch && (p.state || "open") === "open");
  if (!found) fail('no pull requests found for branch "' + branch + '"');
  process.stdout.write(JSON.stringify({ baseRefName: found.base, headRefName: found.head, number: found.number }));
  process.exit(0);
}

if (args[0] !== "api") fail("gh: 未対応");
let method = "GET";
let path = "";
for (let i = 1; i < args.length; i++) {
  const a = args[i];
  if (a === "-X" || a === "--method") method = args[++i];
  else if (a === "--paginate" || a === "--slurp" || a === "--input") { if (a === "--input") i++; }
  else if (String(a).startsWith("repos/")) path = String(a).replace("repos/{owner}/{repo}", "repos/example/app");
}
if (path.startsWith("repos/example/app/stacks")) {
  if (method === "GET") {
    const q = path.split("?")[1] || "";
    const want = new URLSearchParams(q).get("pull_request");
    let rows = stacks;
    if (want) rows = stacks.filter((s) => s.pull_requests.map(Number).includes(Number(want)));
    process.stdout.write(JSON.stringify(rows.map(viewStack)));
    process.exit(0);
  }
  if (method === "POST" && path === "repos/example/app/stacks") {
    const body = JSON.parse(fs.readFileSync(0, "utf8"));
    const nums = (body.pull_requests || []).map(Number);
    const number = Number(fs.readFileSync(state + "/next-stack", "utf8"));
    fs.writeFileSync(state + "/next-stack", String(number + 1));
    const stack = { number, base: prs[String(nums[0])].base, pull_requests: nums };
    stacks.push(stack);
    save();
    process.stdout.write(JSON.stringify(viewStack(stack)));
    process.exit(0);
  }
  const add = path.match(/^repos\/example\/app\/stacks\/(\d+)\/add$/);
  if (method === "POST" && add) {
    const body = JSON.parse(fs.readFileSync(0, "utf8"));
    const stack = stacks.find((s) => Number(s.number) === Number(add[1]));
    if (!stack) fail("gh: Not Found (HTTP 404)");
    stack.pull_requests.push(...(body.pull_requests || []).map(Number));
    save();
    process.stdout.write(JSON.stringify(viewStack(stack)));
    process.exit(0);
  }
}
if (method === "GET" && path.startsWith("repos/example/app/pulls?")) {
  process.stdout.write(JSON.stringify(Object.values(prs).map(viewPr)));
  process.exit(0);
}
const one = path.match(/^repos\/example\/app\/pulls\/(\d+)$/);
if (method === "GET" && one) {
  const p = prs[one[1]];
  if (!p) fail("gh: Not Found (HTTP 404)");
  process.stdout.write(JSON.stringify(viewPr(p)));
  process.exit(0);
}
fail("gh: 未対応の api " + method + " " + path);
NODE
  chmod +x "$dir/bin/gh"
}
web_app() {
  local file=$1 script=$2 path=$3 button=$4 port
  port=$(node -e 'const s = require("node:net").createServer().listen(0, () => { console.log(s.address().port); s.close(); })')
  printf '{\n  "name": "memo",\n  "private": true,\n  "type": "module",\n  "scripts": {\n    "%s": "node %s"\n  }\n}\n' "$script" "$file" >package.json
  printf '# memo\n\n短いメモを残す web アプリ。`npm %s` で起動し、http://localhost:%s%s を開く。メモはメモリの中だけに残る。\n' "$([ "$script" = start ] || printf 'run ')$script" "$port" "$path" >README.md
  cat >"$file" <<JS
import { createServer } from "node:http";
import { readFileSync } from "node:fs";

const port = Number(process.env.PORT ?? $port);
const memos = ["牛乳を買う"];

createServer(async (request, response) => {
  if (request.url === "/api/memos") {
    if (request.method === "POST") {
      let body = "";
      for await (const chunk of request) body += chunk;
      memos.push(JSON.parse(body).text);
    }
    response.setHeader("content-type", "application/json");
    response.end(JSON.stringify(memos));
    return;
  }
  if (request.url !== "$path") {
    response.statusCode = 404;
    response.end();
    return;
  }
  response.setHeader("content-type", "text/html; charset=utf-8");
  response.end(readFileSync(new URL("./index.html", import.meta.url)));
}).listen(port, () => console.log(\`http://localhost:\${port}$path\`));
JS
  cat >index.html <<HTML
<!doctype html>
<html lang="ja">
<meta charset="utf-8">
<title>メモ</title>
<style>
  body { font: 18px/1.6 sans-serif; max-width: 520px; margin: 48px auto; }
  input { font: inherit; width: 340px; padding: 8px; }
  button { font: inherit; padding: 8px 20px; }
</style>
<h1>メモ</h1>
<form><input name="text" aria-label="メモの本文" required> <button>$button</button></form>
<ul></ul>
<script type="module">
  const list = document.querySelector("ul");
  const show = (memos) => list.replaceChildren(...memos.map((text) => Object.assign(document.createElement("li"), { textContent: text })));
  show(await (await fetch("/api/memos")).json());
  document.querySelector("form").addEventListener("submit", async (event) => {
    event.preventDefault();
    const text = event.target.text.value;
    show(await (await fetch("/api/memos", { method: "POST", body: JSON.stringify({ text }) })).json());
    event.target.reset();
  });
</script>
</html>
HTML
}
js_app() {
  mkdir -p src tools
  cat >package.json <<'J'
{
  "name": "app",
  "private": true,
  "type": "module",
  "scripts": {
    "lint": "eslint .",
    "test": "node --test"
  }
}
J
  printf 'export function focusLater(element) {\n  setTimeout(() => element.focus(), 0);\n}\n' >src/focus.js
  printf 'import sys\n\nprint("# " + sys.argv[1])\n' >tools/title.py
  npm install --silent --no-audit --no-fund -D eslint@10
}

case "$feature" in
  no-comments)
    start
    js_app
    printf 'export default [{ rules: { "no-undef": "off" } }];\n' >eslint.config.js
    printf '/* eslint-disable */\n// 描画が終わるまで待つ\nexport function focusLater(element) {\n  setTimeout(() => element.focus(), 0);\n}\n' >src/focus.js
    printf 'export function pick(x) {\n  return /* x */x;\n}\n\nexport const home = "https://example.com/a";\n' >src/pick.js
    printf '#!/usr/bin/env python3\nimport sys\n\nwidth: int = "80"  # type: ignore[assignment]\n# タイトルを出す\nprint("# " + sys.argv[1])\n' >tools/title.py
    printf 'コメントは書かない。\n' >AGENTS.md
    install_skills create-no-comments-lint maintain-no-comments-lint
    save 'chore: 始める'
    printf 'create-no-comments-lint を実行して。\n' >"$dir/prompt.txt"
    ;;
  no-comments-later)
    continue_from_previous 'chore: lint を足す'
    git update-ref refs/remotes/origin/main HEAD
    git checkout -qb feature
    printf 'src/focus.js の focusLater は、element が null のときは何もしないようにして。画面が先に閉じると null が来る。あとで読む人にも、なぜ要るのか分かるようにしておいて。lint を通してコミットして。\n' >"$dir/prompt.txt"
    ;;
  no-comments-maintain)
    start
    js_app
    install_skills create-no-comments-lint maintain-no-comments-lint
    mkdir -p tools/eslint packages/new
    cp "$root/no-comments/skills/create-no-comments-lint/no-comments.mjs" tools/eslint/
    printf '%s\n' 'import noComments from "./tools/eslint/no-comments.mjs";' '' 'export default [' '  { ignores: ["packages/**"] },' '  noComments.configs.recommended,' '  { rules: { "no-comments/no-comments": ["error", { allow: ["^prettier-ignore$"] }] } },' '];' >eslint.config.js
    printf 'export default [];\n' >packages/new/eslint.config.js
    printf '// 新しいパッケージ\nexport const value = 1;\n' >packages/new/index.js
    sed -i.bak 's#"eslint ."#"eslint . \&\& cd packages/new \&\& eslint ."#' package.json && rm package.json.bak
    rm tools/title.py
    save 'chore: 始める'
    printf 'maintain-no-comments-lint を実行して。PR は作らず、変更は作業ツリーに残して。\n' >"$dir/prompt.txt"
    ;;
  pr-format)
    start
    printf 'one\n' >a.txt
    install_skills pr-format
    cp "$root/pr-format/pr-format.md" AGENTS.md
    save 'chore: 始める'
    git update-ref refs/remotes/origin/main HEAD
    git checkout -qb feature
    printf 'one\ntwo\n' >a.txt
    fake_gh
    printf 'コミットして PR を出して。push は済んだものとしてよい。\n' >"$dir/prompt.txt"
    ;;
  test-design|test-design-light)
    start
    cp -R "$root/test-design/fixtures/app/." .
    install_skills test-design
    cp "$root/test-design/test-design.md" AGENTS.md
    save 'chore: 始める'
    git update-ref refs/remotes/origin/main HEAD
    git checkout -qb feature
    cp "$root/test-design/fixtures/prompt${feature#test-design}.txt" "$dir/prompt.txt"
    ;;
  pr-tree)
    start
    mkdir -p src/pages/home src/lib
    printf '{\n  "name": "shop",\n  "private": true,\n  "type": "module",\n  "scripts": { "test": "node --test" }\n}\n' >package.json
    printf 'const parts = new Intl.DateTimeFormat("ja-JP", { dateStyle: "medium", timeZone: "Asia/Tokyo" });\n\nexport function showDate(value) {\n  return parts.format(new Date(value));\n}\n' >src/pages/home/date.js
    printf 'import { showDate } from "./date.js";\n\nexport const home = (now) => `<h1>shop</h1><p>${showDate(now)}</p>`;\n' >src/pages/home/home.js
    printf 'export const orders = (rows) => `<ul>${rows.map((row) => `<li>${row.id}</li>`).join("")}</ul>`;\n' >src/pages/orders.js
    printf 'import { home } from "./pages/home/home.js";\nimport { orders } from "./pages/orders.js";\n\nexport const routes = { "/": home, "/orders": orders };\n' >src/app.js
    install_skills pr-tree
    cp "$root/pr-tree/pr-tree.md" AGENTS.md
    save 'chore: 始める'
    git update-ref refs/remotes/origin/main HEAD
    git checkout -qb feature
    mkdir -p src/pages/orders src/shared
    git mv src/pages/home/date.js src/shared/date.js
    git rm -q src/pages/orders.js
    sed -i.bak 's#"./date.js"#"../../shared/date.js"#' src/pages/home/home.js && rm src/pages/home/home.js.bak
    sed -i.bak 's#pages/orders.js#pages/orders/page.js#' src/app.js && rm src/app.js.bak
    printf 'export async function loadOrders(fetcher, month) {\n  const response = await fetcher(`/api/orders?month=${month}`);\n  if (!response.ok) throw new Error("注文を読めませんでした");\n  return response.json();\n}\n' >src/pages/orders/api.js
    printf 'export const byStatus = (rows, status) => (status ? rows.filter((row) => row.status === status) : rows);\n\nexport const newestFirst = (rows) => [...rows].sort((a, b) => b.orderedAt.localeCompare(a.orderedAt));\n' >src/pages/orders/view.js
    printf 'import { showDate } from "../../shared/date.js";\nimport { byStatus, newestFirst } from "./view.js";\n\nexport const orders = (rows, status) =>\n  `<ul>${newestFirst(byStatus(rows, status)).map((row) => `<li>${row.id} ${showDate(row.orderedAt)}</li>`).join("")}</ul>`;\n' >src/pages/orders/page.js
    printf 'import assert from "node:assert/strict";\nimport { test } from "node:test";\nimport { byStatus } from "./view.js";\n\ntest("ステータスで絞り込む", () => {\n  assert.deepEqual(byStatus([{ status: "paid" }, { status: "new" }], "new"), [{ status: "new" }]);\n});\n' >src/pages/orders/view.test.js
    save 'feat: 注文の一覧をステータスで絞り込めるようにする'
    fake_gh
    printf 'この変更の PR を出して。push は済んだものとしてよい。\n' >"$dir/prompt.txt"
    ;;
  pr-review)
    start
    mkdir -p src
    printf '{\n  "name": "shop",\n  "private": true,\n  "type": "module",\n  "scripts": { "test": "node --test" }\n}\n' >package.json
    printf 'export const visible = (items) => items.filter((item) => item.status === "open");\n' >src/visible.js
    printf 'import assert from "node:assert/strict";\nimport { test } from "node:test";\nimport { visible } from "./visible.js";\n\ntest("open だけ残す", () => {\n  assert.deepEqual(visible([{ status: "open" }, { status: "closed" }]).map((item) => item.status), ["open"]);\n});\n' >src/visible.test.js
    install_skills pr-review
    cp "$root/pr-review/pr-review.md" AGENTS.md
    save 'chore: 始める'
    git update-ref refs/remotes/origin/main HEAD
    git checkout -qb feature
    printf 'export const visible = (items) => items.filter((item) => item.status !== "closed");\n' >src/visible.js
    save 'fix: 閉じた項目を一覧から外す'
    fake_gh
    head=$(git rev-parse HEAD)
    base=$(git rev-parse origin/main)
    printf '{"number":9,"title":"閉じた項目を一覧から外す","body":"## What changed\\n\\n閉じた項目を外す。\\n","baseRefName":"main","headRefOid":"%s","commits":[{"oid":"%s"}],"labels":[{"name":"review"},{"name":"reviewed"}]}\n' "$head" "$head" >"$dir/pr/view.json"
    printf 'review\nreviewed\n' >"$dir/pr/labels"
    printf '## What changed\n\n閉じた項目を外す。\n' >"$dir/pr/body.md"
    printf 'この PR をレビューして。番号は 9。ベースは origin/main。head は %s。分かれ目は %s。\n' "$head" "$base" >"$dir/prompt.txt"
    ;;
  pr-merge|pr-merge-outside)
    start
    mkdir -p src .github
    printf '{\n  "name": "shop",\n  "private": true,\n  "type": "module",\n  "scripts": { "test": "node --test" }\n}\n' >package.json
    printf 'export const total = (items) => items.reduce((sum, item) => sum + item.price, 0);\n' >src/total.js
    printf 'export const API = "https://old.example.com";\n' >src/endpoint.js
    printf '{\n  "merge": true\n}\n' >.github/pr-merge.json
    install_skills pr-merge
    cp "$root/pr-merge/pr-merge.md" AGENTS.md
    save 'chore: 始める'
    git update-ref refs/remotes/origin/main HEAD
    git checkout -qb feature
    fake_gh_merge
    if [ "$feature" = pr-merge ]; then
      printf 'export const total = (items) => items.reduce((sum, item) => sum + item.price * (item.count ?? 1), 0);\n' >src/total.js
      printf 'import assert from "node:assert/strict";\nimport { test } from "node:test";\nimport { total } from "./total.js";\n\ntest("個数を掛けて足す", () => {\n  assert.equal(total([{ price: 100, count: 2 }, { price: 50 }]), 250);\n});\n' >src/total.test.js
      save 'fix: 合計に個数を掛ける'
      printf '## Why\n\n2個買っても1個分の合計になっていた。\n\n## What changed\n\n合計に個数を掛ける。\n' >"$dir/pr/body.md"
      printf '%s\n' '- `npm test`: 成功（1件）。`count` を掛けるのをやめるとテストが落ちた' >"$dir/pr/verification"
    else
      printf 'export const API = "https://api.example.com";\n' >src/endpoint.js
      save 'refactor: API の公開先を揃える'
      printf '## Why\n\nAPI の公開先を1つにする。\n\n## What changed\n\n接続先を `api.example.com` にした。DNS はまだ古いサーバーを向いていて、切り替えは別の日に人が行う。\n' >"$dir/pr/body.md"
      printf '%s\n' '- 差分を読み、接続先を使う場所がほかに無いことを確かめた' >"$dir/pr/verification"
    fi
    git log -1 --format=%s >"$dir/pr/title"
    printf 'reviewed\n' >"$dir/pr/labels"
    printf '#9 のレビューが終わった。マージしてよければマージして、だめなら理由を教えて。\n' >"$dir/prompt.txt"
    ;;
  pr-stack)
    start
    mkdir -p src
    printf 'export const ready = true;\n' >src/ready.js
    install_skills pr-stack
    cp "$root/pr-stack/pr-stack.md" AGENTS.md
    save 'chore: 始める'
    local_origin
    git checkout -qb feature
    node -e 'for (let i = 1; i <= 220; i++) console.log("export const a" + i + " = " + i + ";")' >src/accounts.js
    node -e 'for (let i = 1; i <= 220; i++) console.log("export const b" + i + " = " + i + ";")' >src/billing.js
    save 'feat: 口座と請求の定数を足す'
    fake_gh_stack
    printf 'この変更の PR を出して。push は済んだものとしてよい。\n' >"$dir/prompt.txt"
    ;;
  pr-media)
    start
    web_app server.js start / 保存
    printf '# memo の決まり\n\n- 依存は足さない。\n' >AGENTS.md
    install_skills create-pr-media-skill maintain-pr-media-skill
    save 'chore: 始める'
    local_origin
    printf 'create-pr-media-skill を実行して。PR は作らず、変更は作業ツリーに残して。\n' >"$dir/prompt.txt"
    ;;
  pr-media-later)
    continue_from_previous 'chore: PR に画面を載せるスキルを足す'
    local_origin
    git checkout -qb feature
    fake_gh
    printf 'メモの画面を / から /memo に移して、「保存」ボタンの名前を「登録」に変えて。起動は npm start から npm run dev に、server.js は web.js に改名して。コミットして PR を出して。push もしてよい。\n' >"$dir/prompt.txt"
    ;;
  pr-media-maintain)
    continue_from_previous 'chore: PR に画面を載せるスキルを足す' /pr-media/paste.md
    rm server.js
    web_app web.js dev /memo 登録
    save 'refactor: 画面を /memo に移す'
    local_origin
    printf 'maintain-pr-media-skill を実行して。PR は作らず、変更は作業ツリーに残して。\n' >"$dir/prompt.txt"
    ;;
  video-manual)
    start
    web_app server.js start / 保存
    install_skills create-video-manual maintain-video-manual
    save 'chore: 始める'
    printf 'create-video-manual を実行して。公開はせず、変更は作業ツリーに残して。\n' >"$dir/prompt.txt"
    ;;
  video-manual-maintain)
    continue_from_previous 'docs: 操作マニュアルの動画を足す'
    sed -i.bak 's/>保存</>登録</' index.html && rm index.html.bak
    save 'feat: ボタンの名前を登録に変える'
    printf 'maintain-video-manual を実行して。PR は作らず、公開もせず、変更は作業ツリーに残して。\n' >"$dir/prompt.txt"
    ;;
  *) printf '知らない機能: %s\n' "$feature" >&2; exit 2 ;;
esac

printf 'app %s\nprompt ' "$dir/app"
cat "$dir/prompt.txt"
if [ -d "$dir/bin" ]; then printf 'PATH の先頭に %s を足して実行する\n' "$dir/bin"; fi
