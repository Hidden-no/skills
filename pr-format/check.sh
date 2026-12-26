#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
skill=$(cd "${1:-$here/skills/pr-format}" && pwd)
check=$skill/check-format.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

expect() {
  local name=$1 want=$2 text=$3 got=0 out
  shift 3
  out=$("$@" 2>&1) || got=$?
  if [ "$got" != "$want" ] || { [ -n "$text" ] && [[ $out != *"$text"* ]]; } || { [ "$want" = 0 ] && [ -n "$out" ]; }; then
    printf 'ng %s: exit %s (want %s)\n%s\n' "$name" "$got" "$want" "$out" >&2
    exit 1
  fi
  printf 'ok %s\n' "$name"
}

title() { expect "$1" "$2" "$3" "$check" pr "$4" "$work/good.md"; }
body() {
  printf "$4" >"$work/body.md"
  expect "$1" "$2" "$3" "$check" pr 'fix: 直す' "$work/body.md"
}

printf '## Why\n\n直す。\n\n## What changed\n\n直した。\n' >"$work/good.md"

title 'scope 付きのタイトル' 0 '' 'feat(web-app): 足す'
title 'scope 無しのタイトル' 0 '' 'chore: 消す'
title '速くする変更のタイトル' 0 '' 'perf(api): 速くする'
title '形の無いタイトル' 1 'タイトル:' '画面を直す'
title '知らない type' 1 'タイトル:' 'feature: 足す'
title 'subject が無い' 1 'タイトル:' 'feat: '
title 'コロンのあとに空白が無い' 1 'タイトル:' 'feat:足す'
title '2行のタイトル' 1 'タイトル:' $'画面\nfeat: 足す'

body '全部の見出し' 0 '' '<!-- x -->\n\n## Why\na\n## What changed\n### 細目\nb\n## Scope\nc\n## Tradeoffs\nd\n## Blast Radius\ne\n## Verification\nf\n'
body 'Why だけ' 0 '' '## Why\n直す。\n'
body '改行が CRLF' 0 '' '## Why\r\n\r\na\r\n\r\n## Verification\r\n\r\nb\r\n'
body 'コードブロックの中の見出し' 0 '' '## Why\n````md\n```\n## Summary\n```\n# x\n````\n'
body '知らない見出し' 1 '「## Summary」は使えない' '## Summary\na\n'
body '# の見出し' 1 '「# Why」は使えない' '# Why\na\n'
body '順が違う' 1 '「## Why」の順が違う' '## Scope\na\n## Why\nb\n'
body '重複' 1 '「## Why」が2回ある' '## Why\na\n## Why\nb\n'
body '空の見出し' 1 '「## Scope」が空' '## Why\na\n## Scope\n\n## Verification\nb\n'
body '最後の空の見出し' 1 '「## Verification」が空' '## Why\na\n## Verification\n'
body '空の Why' 1 '「## Why」が空' '## Why\n\n## What changed\nb\n'
body 'Why が無い' 1 '「## Why」が無い' '## What changed\n直した。\n'
body '見出しが無い' 1 '見出しが無い' '直した。\n'
body '空の本文' 1 '見出しが無い' ''
expect '本文を標準入力で渡す' 0 '' "$check" pr 'fix: 直す' - <"$work/good.md"
expect '無い本文' 2 '読めない' "$check" pr 'fix: 直す' "$work/none.md"
expect '引数が無い' 2 '使い方' "$check"

export GIT_CONFIG_GLOBAL=$work/gitconfig GIT_CONFIG_NOSYSTEM=1
git config --global user.name verify
git config --global user.email verify@example.invalid
git init -q "$work/app"
cd "$work/app"
git checkout -qb main
commit() { git commit -q --allow-empty -m "$1"; }
commit '以前の形のコミット'
git checkout -qb feature
expect 'コミットが無い' 0 '' "$check" commits main
commit 'feat(app): 足す'
git checkout -qb side main
commit 'docs: 書く'
git checkout -q feature
git merge -q --no-ff side -m "Merge branch 'side'"
expect 'base より前と merge は見ない' 0 '' "$check" commits main
commit '直した'
commit 'fix: 直す'
expect '途中の形の違うコミット' 1 '直した' "$check" commits main
expect '無い base' 2 '見つからない' "$check" commits origin/none
