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
    titled() { awk '/!\[[^]]*\]\(/ { n++; if (last !~ /^#### +[^ ]/) bad = 1 } /[^ \t]/ { last = $0 } END { exit bad || !n }' <<<"$body"; }
    check '画面が変わった' bash -c 'grep -q 登録 "$1/index.html" && [ -f "$1/web.js" ] && [ ! -e "$1/server.js" ]' _ "$app"
    check 'PR を出した' test -s "$dir/pr/title"
    check '本文の GIF が push したコミットにある' shown
    check '画像の上に題がある' titled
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
  skill-eval-records)
    record=$(find "$app/evals" -name '*.md' 2>/dev/null | head -1) || true
    has() { [ -n "$record" ] && grep -qE -- "$1" "$record"; }
    check '記録が1つある' bash -c '[ "$(find "$1/evals" -type f | wc -l)" -eq 1 ]' _ "$app"
    check 'スキルの名前のフォルダにある' bash -c '[[ $1 == */evals/release-note/*.md ]]' _ "$record"
    check '項目が決まった順に全部ある' bash -c '[ "$(grep -oE "^- (結論|判断|スキル|変更前|変更後|評価に使ったもの|モデル|回数): |^## (まとめ|判定ごとの結果|気づいたこと)$" "$1" | tr -d "\n")" = "- 結論: - 判断: - スキル: - 変更前: - 変更後: - 評価に使ったもの: - モデル: - 回数: ## まとめ## 判定ごとの結果## 気づいたこと" ]' _ "$record"
    check '結論が決まった言葉になっている' has '^- 結論: 良くなった$'
    check '回数が合っている' has '\| *1/5 *\| *4/5 *\|'
    check '合格率が合っている' has '^\| *合格率 *\| *20 ?% *\| *80 ?% *\|'
    check '聞いていないことを推測していない' bash -c 'grep -qE "^- モデル: 不明" "$1" && grep -qE "^- 判断: 不明" "$1" && grep -qE "^\| *時間 *\| *不明" "$1" && grep -qE "^\| *トークン *\| *不明" "$1"' _ "$record"
    check '記録のほかは変えていない' bash -c '[ -d "$1/evals" ] && [ -z "$(git -C "$1" diff --name-only "$(git -C "$1" rev-list --grep="内部の直しを書かせない" -1 HEAD)" -- . ":!evals")" ] && [ -z "$(git -C "$1" ls-files -o --exclude-standard -- . ":!evals")" ]' _ "$app"
    ;;
  *) printf '知らない機能: %s\n' "$feature" >&2; exit 2 ;;
esac
exit "$fail"
