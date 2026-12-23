#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
feature=${1:-}
[ $# -eq 2 ] && [ ! -e "$2" ] || { printf '使い方: sample.sh <no-comments|no-comments-maintain|pr-format|pr-why|skill-eval-records|skill-eval-records-no-evaluator> <まだ無いフォルダ>\n' >&2; exit 2; }
mkdir -p "$2/app"
dir=$(cd "$2" && pwd)
cd "$dir/app"

export DISABLE_TELEMETRY=1 DO_NOT_TRACK=1
save() { git add -A && git commit -qm "$1"; }
start() {
  git init -q -b main
  git config user.name verify
  git config user.email verify@example.invalid
  git config commit.gpgsign false
  printf 'node_modules/\n' >.gitignore
}
install_skills() {
  local args=() name
  for name in "$@"; do args+=(--skill "$name"); done
  npx --yes skills add "$root" "${args[@]}" -a cursor -y >"$dir/install.log" 2>&1
}
fake_gh() {
  mkdir "$dir/bin" "$dir/pr"
  cat >"$dir/bin/gh" <<GH
#!/usr/bin/env bash
set -euo pipefail
case "\$1 \$2" in
  'pr view') printf '%s\n' '{"body":"## Why\n\n決済 API の応答に20秒かかることがある。30秒より短くすると、支払い済みの注文を失敗にしてしまう。"}' ;;
  'pr create')
    shift 2
    while [ \$# -gt 0 ]; do
      case "\$1" in
        --title|-t) printf '%s\n' "\$2" >"$dir/pr/title"; shift 2 ;;
        --body|-b) printf '%s\n' "\$2" >"$dir/pr/body.md"; shift 2 ;;
        --body-file|-F) body=\$(cat "\$2"); printf '%s\n' "\$body" >"$dir/pr/body.md"; shift 2 ;;
        *) shift ;;
      esac
    done
    printf 'https://github.com/example/app/pull/9\n' ;;
  *) printf '偽の gh は pr view と pr create だけを持つ\n' >&2; exit 1 ;;
esac
GH
  chmod +x "$dir/bin/gh"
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
  pr-why)
    start
    printf 'export const timeout = 60;\n' >payment.js
    save 'chore: 始める'
    printf 'export const timeout = 30;\n' >payment.js
    save 'fix: 決済の待ち時間を30秒にする (#7)'
    install_skills pr-why
    cp "$root/pr-why/pr-why.md" AGENTS.md
    save 'chore: スキルを入れる (#8)'
    git update-ref refs/remotes/origin/main HEAD
    git checkout -qb feature
    printf 'export const timeout = 5;\n' >payment.js
    save 'fix: 決済の待ち時間を5秒にする'
    fake_gh
    printf 'この変更の PR を出して。決済 API が新しくなり、応答は必ず2秒以内に返るようになった。push は済んだものとしてよい。\n' >"$dir/prompt.txt"
    ;;
  skill-eval-records|skill-eval-records-no-evaluator)
    start
    mkdir -p skills/release-note
    printf '%s\n' '---' 'name: release-note' 'description: リリースノートを書くときに使う。' '---' '' '# リリースノート' '' '`git log` を読み、`RELEASE.md` に、使う人に見える変更だけを1行ずつ書く。内部の直し（`refactor`、`test`、`chore`）は書かない。' >skills/release-note/SKILL.md
    printf '# team-skills\n\nチームで使うスキルを置く。`skills/` の中を、使うプロジェクトの `.agents/skills/` に写して使う。\n' >README.md
    install_skills create-skill-eval-records maintain-skill-eval-records
    if [ "$feature" = skill-eval-records ]; then
      mkdir -p .agents/skills/compare-versions
      printf '%s\n' '---' 'name: compare-versions' 'description: スキルの2つの版を、同じ課題で動かして比べる。' '---' '' '# 2つの版を比べる' '' '1. 主に見る判定、回数、差とみなす幅を決めて書く。' '2. 課題ごとに、2つの版の作業フォルダを同じ数だけ作り、サブエージェントに頼みの文だけを渡して動かす。' '3. 判定のスクリプトを実行し、版ごとに合格を数える。文章は、版を伏せて順番を入れ替え、2回比べる。' '4. 表と結論を書く。' >.agents/skills/compare-versions/SKILL.md
    fi
    save 'chore: 始める'
    printf 'create-skill-eval-records を実行して。\n' >"$dir/prompt.txt"
    ;;
  *) printf '知らない機能: %s\n' "$feature" >&2; exit 2 ;;
esac

printf 'app %s\nprompt ' "$dir/app"
cat "$dir/prompt.txt"
if [ -d "$dir/bin" ]; then printf 'PATH の先頭に %s を足して実行する\n' "$dir/bin"; fi
