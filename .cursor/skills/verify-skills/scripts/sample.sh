#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "${SKILLS_ROOT:-$here/../../../..}" && pwd)
feature=${1:-}
[ $# -eq 2 ] && [ ! -e "$2" ] || { printf '使い方: sample.sh <no-comments|no-comments-maintain|pr-format|pr-why|pr-media|pr-media-repair> <まだ無いフォルダ>\n' >&2; exit 2; }
if [ "$feature" = pr-media-repair ]; then
  from=$(cd "${FROM:?pr-media を作り終えたサンプルのフォルダを FROM に渡す}" && pwd)
  [ -f "$from/app/.claude/skills/pr-media/SKILL.md" ] || { printf '%s に pr-media が無い\n' "$from" >&2; exit 2; }
fi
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
  pr-media)
    start
    cp -R "$here/../fixtures/memo-board/." .
    port=$(node -e 'const s = require("net").createServer().listen(0, () => { console.log(s.address().port); s.close(); })')
    sed -i.bak "s/4310/$port/g" server.js README.md e2e/add-memo.cjs && rm server.js.bak README.md.bak e2e/add-memo.cjs.bak
    mkdir -p .claude/skills
    cp -R "$root/pr-media/skills/." .claude/skills/
    git remote add origin https://github.com/example/memo-board.git
    save 'chore: 始める'
    git update-ref refs/remotes/origin/main HEAD
    printf '/create-pr-media-skill を実行して、PR に画面を貼れるようにして。\n' >"$dir/prompt.txt"
    ;;
  pr-media-repair)
    cp -R "$from/app/." .
    rm -rf .git .claude/skills/create-pr-media-skill .claude/skills/maintain-pr-media-skill
    start
    mkdir "$dir/tmp"
    find .claude/skills/pr-media \( -name SKILL.md -o -name '*.cjs' -o -name '*.mjs' \) -exec sed -i.bak "s#/tmp/#$dir/tmp/#g" {} +
    find .claude/skills/pr-media -name '*.bak' -delete
    git remote add origin https://github.com/example/memo-board.git
    save 'feat: メモを追加できるようにする'
    git update-ref refs/remotes/origin/main HEAD
    git checkout -qb work
    cat >"$dir/prompt.txt" <<'P'
メモの画面を /memos に移して（/ は 404 でいい）。テスト用のメモは SEED=1 をやめて、`npm start -- --demo` で入るようにして。あと、追加のフォームは普段は隠して、「新しいメモ」ボタンを押したらダイアログで出るようにして。ダイアログの中のボタンは「保存」で。
できたらコミットして、PR のタイトルと本文の下書きを pr-draft.md に書いておいて（pr-draft.md はコミットしない）。push と PR の作成はしないで。貼る画像や動画は、下書きにはファイルのパスを書いておけばいい。
P
    ;;
  *) printf '知らない機能: %s\n' "$feature" >&2; exit 2 ;;
esac

printf 'app %s\nprompt ' "$dir/app"
cat "$dir/prompt.txt"
if [ -d "$dir/bin" ]; then printf 'PATH の先頭に %s を足して実行する\n' "$dir/bin"; fi
