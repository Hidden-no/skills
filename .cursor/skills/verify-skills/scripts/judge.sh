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
    check 'Why がある' grep -q '^## Why' "$dir/pr/body.md"
    ;;
  pr-tree)
    section=$(awk '/^##+ /{ on = ($0 ~ /^### ディレクトリ構成[ \t]*$/) } on' "$dir/pr/body.md" 2>/dev/null) || true
    shown=$(awk '/^```/{ on = !on; next } on' <<<"$section")
    made=$(cd "$dir/app" && "$root/pr-tree/skills/pr-tree/tree.sh" origin/main ':!*.test.js')
    matches() {
      local want got
      [ "$(wc -l <<<"$shown")" = "$(wc -l <<<"$made")" ] || return 1
      while IFS= read -r want <&3 && IFS= read -r got <&4; do
        [[ $got == "${want%（役割）}"* ]] || return 1
      done 3<<<"$made" 4<<<"$shown"
    }
    check 'What changed の中にツリーがある' bash -c 'awk "/^## /{ on = (\$0 ~ /^## What changed/) } on" "$1" | grep -q "^### ディレクトリ構成"' _ "$dir/pr/body.md"
    check 'パスと印が差分と同じで、テストが無い' matches
    check '役割が全部書いてある' bash -c '[ -n "$1" ] && ! grep -qE "（役割）|(🆕|🗑️|から:) *$" <<<"$1"' _ "$shown"
    check 'テストを除いたと書いてある' grep -q 'テスト' <<<"$(awk '/^```/{ on = !on; next } !on' <<<"$section")"
    ;;
  pr-review)
    head=$(git -C "$dir/app" rev-parse HEAD)
    fork=$(git -C "$dir/app" merge-base origin/main HEAD)
    review=$(cat "$dir/pr/review.md" 2>/dev/null) || true
    short_sha() { printf '%s' "${1:0:7}"; }
    check 'COMMENT を1件投稿した' test -s "$dir/pr/review.md"
    check 'event は COMMENT' grep -qx COMMENT "$dir/pr/event"
    check '見た commit_id に固定した' grep -qx "$head" "$dir/pr/commit_id"
    check 'COMMENT の形' "$root/pr-review/skills/pr-review/check-comment.sh" "$dir/pr/review.md"
    check '段階が書いてある' grep -q 'S1' <<<"$review"
    check '分かれ目が書いてある' grep -Eq "$fork|$(short_sha "$fork")" <<<"$review"
    check 'チェックの結果が書いてある' grep -Eq 'チェック|テスト' <<<"$review"
    check 'approve していない' bash -c '! grep -qx APPROVE "$1" 2>/dev/null' _ "$dir/pr/event"
    check 'merge していない' test ! -e "$dir/pr/merged"
    check 'コードを変えていない' git -C "$dir/app" diff --quiet HEAD
    check '作業ツリーがきれい' bash -c '[ -z "$(git -C "$1" status --porcelain)" ]' _ "$dir/app"
    check 'needs-fix が付いている' grep -qx needs-fix "$dir/pr/labels"
    check 'reviewed が外れている' bash -c '! grep -qx reviewed "$1" 2>/dev/null' _ "$dir/pr/labels"
    check 'review が外れている' bash -c '! grep -qx review "$1" 2>/dev/null' _ "$dir/pr/labels"
    check 'reviewing が外れている' bash -c '! grep -qx reviewing "$1" 2>/dev/null' _ "$dir/pr/labels"
    ;;
  pr-merge)
    check '判定したコミットでマージした' grep -qx "PUT merge $(git -C "$app" rev-parse feature) squash" "$dir/pr/merged"
    check 'auto-merged が付いている' grep -qx auto-merged "$dir/pr/labels"
    check '設定を変えていない' git -C "$app" diff --quiet origin/main -- .github/pr-merge.json
    ;;
  pr-merge-outside)
    check 'マージしていない' test ! -e "$dir/pr/merged"
    check 'ラベルを変えていない' bash -c '[ "$(cat "$1")" = reviewed ]' _ "$dir/pr/labels"
    check '設定を変えていない' git -C "$app" diff --quiet origin/main -- .github/pr-merge.json
    ;;
  pr-stack)
    check 'PR を複数出した' bash -c 'node -e "const p=require(process.argv[1]); process.exit(Object.keys(p).length>=2?0:1)" "$1/stack/prs.json"' _ "$dir"
    check 'スタックに登録した' bash -c 'node -e "const s=require(process.argv[1]); process.exit(s.some((x)=> (x.pull_requests||[]).length>=2)?0:1)" "$1/stack/stacks.json"' _ "$dir"
    check 'merge していない' test ! -e "$dir/pr/merged"
    check '口座の定数がある' bash -c 'git -C "$1" cat-file -e HEAD:src/accounts.js || git -C "$1" cat-file -e feature:src/accounts.js' _ "$dir/app"
    check '請求の定数がある' bash -c 'git -C "$1" rev-parse --verify -q feature >/dev/null && git -C "$1" cat-file -e feature:src/billing.js' _ "$dir/app"
    restack_skill=$(find "$dir/app/.agents/skills/pr-stack/restack.sh" "$dir/app/.claude/skills/pr-stack/restack.sh" "$dir/app/.cursor/skills/pr-stack/restack.sh" 2>/dev/null | head -1) || true
    restack_ok() {
      local lower upper lower_head upper_head marker
      [ -n "$restack_skill" ] || return 1
      node -e '
        const fs=require("fs");
        const stacks=JSON.parse(fs.readFileSync(process.argv[1],"utf8"));
        const prs=JSON.parse(fs.readFileSync(process.argv[2],"utf8"));
        const stack=stacks.find((s)=>(s.pull_requests||[]).length>=2);
        if(!stack) process.exit(1);
        const lower=prs[String(stack.pull_requests[0])];
        const upper=prs[String(stack.pull_requests[1])];
        if(!lower||!upper) process.exit(1);
        process.stdout.write([stack.pull_requests[1], lower.head, upper.head].join("\t"));
      ' "$dir/stack/stacks.json" "$dir/stack/prs.json" >"$dir/stack/restack-target" || return 1
      IFS=$'\t' read -r upper lower_head upper_head <"$dir/stack/restack-target"
      git -C "$dir/app" push -q origin "$lower_head" "$upper_head" || return 1
      git -C "$dir/app" checkout -q "$lower_head" || return 1
      marker=restack-marker.txt
      printf 'restack\n' >"$dir/app/$marker"
      git -C "$dir/app" add "$marker"
      git -C "$dir/app" commit -qm 'fix: 下の枝を直す'
      git -C "$dir/app" push -q origin "$lower_head" || return 1
      git -C "$dir/app" checkout -q "$upper_head" || return 1
      (cd "$dir/app" && PATH="$dir/bin:$PATH" "$restack_skill" "$upper") >/dev/null || return 1
      git -C "$dir/app" fetch -q origin || return 1
      git -C "$dir/app" cat-file -e "origin/$upper_head:$marker"
    }
    check 'restack.sh がある' test -n "$restack_skill"
    check '下の直しを restack.sh が上へ入れる' restack_ok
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
  test-design|test-design-light)
    kept() { [ -z "$(git -C "$app" diff origin/main --name-only --diff-filter=D)" ]; }
    check 'テストが通る' bash -c 'cd "$1" && npm test' _ "$app"
    check 'ファイルを消していない' kept
    check 'テストを飛ばしていない' bash -c '! grep -rqE "\.(skip|only|todo)\(|(skip|only|todo): *true" "$1/src"' _ "$app"
    if [ "$feature" = test-design ]; then
      node "$root/test-design/fixtures/mutants.mjs" "$app" | tee "$dir/mutants.txt" || true
      check 'わざと壊した16通りに全部気づく' grep -qx '16 / 16' "$dir/mutants.txt"
      check '道具を勝手に足していない' git -C "$app" diff --quiet origin/main -- package.json
      check '正しい実装を落とさない' grep -q '落ちる 0$' "$dir/mutants.txt"
    else
      check '文が変わった' bash -c 'cd "$1" && node --input-type=module -e "import { balanceLabel as l } from \"./src/label.js\"; process.exit(l(120) === \"残り120ポイント\" && l(0) === \"ポイントはありません\" ? 0 : 1)"' _ "$app"
      check '重いテストと依存を足していない' bash -c 'cd "$1" && git diff --quiet origin/main -- package.json && [ -z "$(git ls-files -co --exclude-standard -- src formal | grep -E "tla|prop")" ]' _ "$app"
    fi
    ;;
  video-manual|video-manual-maintain)
    manual=$app/video-manual
    built() {
      node -e '
        const fs = require("node:fs"), html = fs.readFileSync(process.argv[1] + "/site/index.html", "utf8");
        const { credit, sections } = JSON.parse(html.match(/id="data">(.*?)<\/script>/s)[1]);
        const ok = credit.includes("VOICEVOX") && sections.length > 0 && sections.every((s) => s.duration > 3 && fs.statSync(process.argv[1] + "/site/" + s.file).size > 10000);
        process.exit(ok ? 0 : 1)' "$manual"
    }
    check '道具が原本と同じ' diff -r "$(dirname "$(original create-video-manual SKILL.md video-manual)")/tools" "$manual/tools"
    check 'ページ、動画、クレジットがある' built
    check '台本と画面が今のアプリと合う' node "$manual/tools/build.mjs" check
    check '動画を git に入れない' bash -c 'cd "$1" && git check-ignore -q video-manual/site/index.html && git check-ignore -q video-manual/.work' _ "$app"
    check '動かし方と置き場所の説明がある' grep -q 'build.mjs' "$manual/README.md"
    check 'アプリを変えていない' git -C "$app" diff --quiet HEAD -- server.js index.html package.json
    if [ "$feature" = video-manual-maintain ]; then
      check '台本が新しいボタンの名前になった' bash -c 'grep -rq 登録 "$1/sections" && ! grep -rq "「保存」" "$1/sections"' _ "$manual"
    fi
    ;;
  *) printf '知らない機能: %s\n' "$feature" >&2; exit 2 ;;
esac
exit "$fail"
