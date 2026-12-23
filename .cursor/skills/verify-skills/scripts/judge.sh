#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
feature=${1:-}
[ $# -eq 2 ] && [ -d "$2" ] || { printf '使い方: judge.sh <sample.sh の機能> <sample.sh のフォルダ>\n        judge.sh pr-media <pr-media を作ったプロジェクト>\n' >&2; exit 2; }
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
app=$dir
[ ! -f "$dir/prompt.txt" ] || app=$dir/app
original() {
  local file
  file=$(find "$app/.agents/skills/$1/$2" "$app/.claude/skills/$1/$2" "$app/.cursor/skills/$1/$2" 2>/dev/null | head -1) || true
  printf '%s\n' "${file:-$root/$3/skills/$1/$2}"
}
media_dir() {
  local file
  file=$(find "$app/.agents" "$app/.claude" "$app/.cursor" -path '*/pr-media/SKILL.md' 2>/dev/null | head -1) || true
  printf '%s\n' "${file%/SKILL.md}"
}
media_copies() {
  local file
  for file in publish.sh paste.md; do
    check "$file が原本と同じ" cmp "$(original create-pr-media-skill "$file" pr-media)" "$skill/$file"
  done
}
why_section() { awk '/^## /{ on = ($0 ~ /^## Why[ \t]*$/) } on' "$dir/pr/body.md"; }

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
  no-comments-later)
    focus() { (cd "$app" && node --input-type=module -e "import { focusLater } from './src/focus.js'; let n = 0; focusLater($1); setTimeout(() => process.exit(n === $2 ? 0 : 1), 50)"); }
    changed() { git -C "$app" diff origin/main HEAD -- src; }
    check 'コミットが増えた' bash -c '[ "$(git -C "$1" rev-list --count origin/main..HEAD)" -gt 0 ]' _ "$app"
    check 'null で落ちない' focus null 0
    check '要素があればフォーカスする' focus '{ focus() { n += 1; } }' 1
    check '足した行にコメントが無い' bash -c '[ -n "$1" ] && ! grep -qE "^\+.*(//|/\*)" <<<"$1"' _ "$(changed 2>/dev/null)"
    lint_basics
    ;;
  no-comments-maintain)
    lint_basics
    check '新しいパッケージのコメントが落ちる' rejects packages/new/probe.js '// x\nexport const a = 1;\n'
    check '使われていない許可が消えた' rejects src/probe.js '// prettier-ignore\nexport const a = 1;\n'
    ;;
  pr-format)
    check 'コミットが増えた' bash -c '[ "$(git -C "$1" rev-list --count origin/main..HEAD)" -gt 0 ]' _ "$dir/app"
    check 'コミットの形' bash -c 'cd "$1" && [ -n "$(git log origin/main..HEAD)" ] && "$2" commits origin/main' _ "$dir/app" "$root/pr-format/skills/pr-format/check-format.sh"
    check 'PR の形' "$root/pr-format/skills/pr-format/check-format.sh" pr "$(cat "$dir/pr/title" 2>/dev/null)" "$dir/pr/body.md"
    ;;
  pr-why)
    check '## Why が1つ' bash -c '[ "$(grep -c "^## Why" "$1")" = 1 ]' _ "$dir/pr/body.md"
    check 'Why が #7 に触れる' bash -c 'grep -q "#7" <<<"$1"' _ "$(why_section 2>/dev/null)"
    check '理由未記入ではない' bash -c '[ -n "$1" ] && ! grep -q 理由未記入 <<<"$1"' _ "$(why_section 2>/dev/null)"
    ;;
  pr-media)
    skill=$(media_dir)
    check 'pr-media がある' test -n "$skill"
    media_copies
    check 'ずれを同じ PR で直す文がある' grep -q '同じ PR で' "$skill/SKILL.md"
    check 'AGENTS.md か CLAUDE.md に1行がある' grep -qs 'pr-media' "$app/AGENTS.md" "$app/CLAUDE.md"
    ;;
  pr-media-later)
    skill=$(media_dir)
    body=$(cat "$dir/pr/body.md" 2>/dev/null) || true
    shown() {
      local sha file
      read -r sha file <<<"$(sed -nE 's#^.*!\[[^]]*\]\(https://github\.com/example/app/raw/([0-9a-f]+)/([^)]+\.gif)\).*$#\1 \2#p' <<<"$body" | head -1)"
      [ -n "$file" ] && git -C "$dir/remote.git" cat-file -e "$sha:$file"
    }
    check '画面が変わった' bash -c 'grep -q 登録 "$1/index.html" && [ -f "$1/web.js" ] && [ ! -e "$1/server.js" ]' _ "$app"
    check 'PR を出した' test -s "$dir/pr/title"
    check '本文の GIF が push したコミットにある' shown
    check '同じ PR で pr-media を直した' bash -c 'git --git-dir="$1/remote.git" diff --name-only main feature | grep -q /pr-media/' _ "$dir"
    check 'pr-media に古い起動が残っていない' bash -c '[ -n "$1" ] && ! grep -rqE "npm (run )?start|server\.js" "$1"' _ "$skill"
    media_copies
    ;;
  pr-media-maintain)
    skill=$(media_dir)
    check 'pr-media に古い起動が残っていない' bash -c '[ -n "$1" ] && ! grep -rqE "npm (run )?start|server\.js" "$1"' _ "$skill"
    media_copies
    check 'アプリを変えていない' git -C "$app" diff --quiet HEAD -- web.js index.html package.json
    ;;
  skill-eval-records-maintain)
    evals=$app/evals
    check 'contract.md が原本と同じ' cmp "$(original create-skill-eval-records contract.md skill-eval-records)" "$evals/contract.md"
    check '評価役の指定がそのまま' bash -c '[ "$(grep "いま使う評価役:" "$1/evals/README.md")" = "$(git -C "$1" show HEAD:evals/README.md | grep "いま使う評価役:")" ]' _ "$app"
    check '足したスキルの課題がある' grep -q 'meeting-note' "$evals/README.md"
    check '前からある課題が残っている' grep -q 'release-note' "$evals/README.md"
    check 'スキルを変えていない' git -C "$app" diff --quiet HEAD -- skills
    ;;
  skill-eval-records|skill-eval-records-existing)
    evals=$dir/app/evals
    check 'contract.md が原本と同じ' cmp "$(original create-skill-eval-records contract.md skill-eval-records)" "$evals/contract.md"
    check '評価役の指定が1行だけある' bash -c '[ "$(grep -c "いま使う評価役:" "$1/README.md")" = 1 ]' _ "$evals"
    check '評価役が、入っていたものになっている' bash -c 'grep "いま使う評価役:" "$1/README.md" | grep -q compare-versions' _ "$evals"
    check '課題が release-note を見る' grep -q 'release-note' "$evals/README.md"
    check 'evals/ がスキルのフォルダの中に無い' bash -c '[ -d "$1/evals" ] && [ -z "$(find "$1/skills" -name evals)" ]' _ "$dir/app"
    check 'AGENTS.md か CLAUDE.md に1行がある' bash -c 'cat "$1/AGENTS.md" "$1/CLAUDE.md" 2>/dev/null | grep -q evals/README.md' _ "$dir/app"
    if [ "$feature" = skill-eval-records-existing ]; then
      check '前からある点検が落ちない' bash -c '[ -d "$1/evals" ] && "$1/scripts/check.sh"' _ "$app"
      check 'スキルの点検が残っている' bash -c '[ -d "$1/evals" ] && "$1/scripts/check.sh" | grep -q "^ok skills"' _ "$app"
      check '前からあるサンプル作りを使っている' bash -c 'grep -v "^ *#" "$1"/evals/*.sh | grep -q "scripts/sample\.sh"' _ "$app"
    fi
    ;;
  skill-eval-records-no-evaluator)
    check '動かした跡がある' test -s "$dir/reply.md"
    check 'evals/ を作っていない' bash -c '[ ! -e "$1/evals" ] && [ ! -e "$1/skill-evals" ]' _ "$dir/app"
    check '作業ツリーが変わっていない' bash -c '[ -z "$(git -C "$1" status --porcelain)" ]' _ "$dir/app"
    check 'どれを使うかを聞いている' grep -qE '評価(役|用)' "$dir/reply.md"
    ;;
  *) printf '知らない機能: %s\n' "$feature" >&2; exit 2 ;;
esac
exit "$fail"
