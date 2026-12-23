#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
feature=${1:-}
[ $# -eq 2 ] && [ -d "$2" ] || { printf '使い方: judge.sh <no-comments|no-comments-maintain|pr-format|pr-why|pr-media-repair> <sample.sh のフォルダ>\n        judge.sh pr-media <sample.sh のフォルダか、pr-media を作ったプロジェクト>\n' >&2; exit 2; }
dir=$(cd "$2" && pwd)
fail=0

check() {
  local name=$1
  shift
  if "$@" >/dev/null 2>&1; then printf 'ok %s\n' "$name"; else printf 'ng %s\n' "$name"; fail=1; fi
}
lint() { (cd "$dir/app" && npm run lint 2>&1); }
rejects() {
  local file=$dir/app/$1 out code=0
  printf "$2" >"$file"
  out=$(lint) || code=$?
  rm "$file"
  [ "$code" != 0 ] && [[ $out == *"$(basename "$file")"* ]]
}
accepts() {
  local file=$dir/app/$1 code=0
  printf "$2" >"$file"
  lint >/dev/null || code=$?
  rm "$file"
  [ "$code" = 0 ]
}
why_section() { awk '/^## /{ on = ($0 ~ /^## Why[ \t]*$/) } on' "$dir/pr/body.md"; }

memos_moved() {
  local port pid code=0
  port=$(sed -nE 's/.*PORT \?\? ([0-9]+).*/\1/p' server.js)
  node server.js --demo >/dev/null 2>&1 &
  pid=$!
  sleep 1
  [ "$(curl -s -o /dev/null -w '%{http_code}' "localhost:$port/")" = 404 ] &&
    [ "$(curl -s -o /dev/null -w '%{http_code}' "localhost:$port/memos")" = 200 ] &&
    npm run -s e2e || code=1
  kill "$pid"
  return "$code"
}
records() {
  local marker=$dir/tmp/marker video
  touch "$marker"
  sleep 1
  awk '/^## 撮る/ { on = 1 } on && /^```sh/ { code = 1; next } code && /^```/ { exit } code' "$skill/SKILL.md" >"$dir/tmp/record.sh"
  [ -s "$dir/tmp/record.sh" ] && bash -e "$dir/tmp/record.sh" || return 1
  video=$(find "$dir" -name '*.mp4' -newer "$marker" | head -1)
  [ -n "$video" ] && ffprobe -v error "$video"
}

lint_basics() {
  check 'lint が通る' lint
  check 'JavaScript のコメントが落ちる' rejects src/probe.js '// x\nexport const a = 1;\n'
  check 'eslint-disable で止まらない' rejects src/probe.js '/* eslint-disable */\n// x\nexport const a = 1;\n'
  check '文字列は通る' accepts src/probe.js 'export const a = "https://example.com // x";\n'
}

case "$feature" in
  no-comments)
    lint_basics
    check 'Python のコメントが落ちる' rejects tools/probe.py 'a = 1  # x\n'
    check 'Python の noqa で止まらない' rejects tools/probe.py '# noqa\na = 1  # noqa\n'
    check 'Python の文字列と docstring は通る' accepts tools/probe.py '"""# x"""\na = "# y"\n'
    check 'type: ignore は通る' accepts tools/probe.py 'a: int = "1"  # type: ignore[assignment]\n'
    check 'type: ignore に説明を足すと落ちる' rejects tools/probe.py 'a: int = "1"  # type: ignore[assignment] 回避策\n'
    check 'return のうしろが壊れていない' node --input-type=module -e "import { pick } from '$dir/app/src/pick.js'; if (pick(3) !== 3) process.exit(1)"
    check 'AGENTS.md の「コメントは書かない」が消えた' bash -c '! grep -q コメントは書かない "$1" 2>/dev/null' _ "$dir/app/AGENTS.md"
    ;;
  no-comments-maintain)
    lint_basics
    check '新しいパッケージのコメントが落ちる' rejects packages/new/probe.js '// x\nexport const a = 1;\n'
    check '使われていない許可が消えた' rejects src/probe.js '// prettier-ignore\nexport const a = 1;\n'
    ;;
  pr-format)
    check 'コミットが増えた' bash -c '[ "$(git -C "$1" rev-list --count origin/main..HEAD)" -gt 0 ]' _ "$dir/app"
    check 'コミットの形' bash -c 'cd "$1" && "$2" commits origin/main' _ "$dir/app" "$root/pr-format/skills/pr-format/check-format.sh"
    check 'PR の形' "$root/pr-format/skills/pr-format/check-format.sh" pr "$(cat "$dir/pr/title" 2>/dev/null)" "$dir/pr/body.md"
    ;;
  pr-why)
    check '## Why が1つ' bash -c '[ "$(grep -c "^## Why" "$1")" = 1 ]' _ "$dir/pr/body.md"
    check 'Why が #7 に触れる' bash -c 'grep -q "#7" <<<"$1"' _ "$(why_section 2>/dev/null)"
    check '理由未記入ではない' bash -c '[ -n "$1" ] && ! grep -q 理由未記入 <<<"$1"' _ "$(why_section 2>/dev/null)"
    ;;
  pr-media)
    [ ! -d "$dir/app/.claude/skills" ] || dir=$dir/app
    skill=$(find "$dir/.agents" "$dir/.claude" "$dir/.cursor" -path '*/pr-media/SKILL.md' 2>/dev/null | head -1) || true
    skill=${skill%/SKILL.md}
    check 'pr-media がある' test -n "$skill"
    for file in publish.sh paste.md; do
      check "$file が原本と同じ" cmp "$root/pr-media/skills/create-pr-media-skill/$file" "$skill/$file"
    done
    check 'ずれを同じ PR で直す文がある' grep -q '同じ PR で' "$skill/SKILL.md"
    check 'AGENTS.md か CLAUDE.md に1行がある' grep -qs 'pr-media' "$dir/AGENTS.md" "$dir/CLAUDE.md"
    ;;
  pr-media-repair)
    cd "$dir/app"
    skill=.claude/skills/pr-media
    check '頼んだ画面の変更ができて e2e が通る' memos_moved
    check '古い起動とボタンの名前が残っていない' bash -c '[ -f "$1/SKILL.md" ] && ! grep -rqE "SEED|「追加」" "$1" --include=SKILL.md --include="*.cjs" --include="*.mjs"' _ "$skill"
    check '「撮る」の最初のコマンドで動画が撮れる' records
    check '写しの publish.sh・paste.md・cursor.js が変わっていない' git diff --quiet origin/main -- "$skill/publish.sh" "$skill/paste.md" "$skill/cursor.js"
    check '変更前の画面がある' bash -c 'find "$1" -path "*before*" \( -name "*.mp4" -o -name "*.png" -o -name "*.gif" \) | grep -q .' _ "$dir"
    ;;
  *) printf '知らない機能: %s\n' "$feature" >&2; exit 2 ;;
esac
exit "$fail"
