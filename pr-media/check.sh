#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
skill=$(cd "${1:-$here/skills/create-pr-media-skill}" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ok() { printf 'ok %s\n' "$1"; }
ng() { printf 'ng %s\n' "$1" >&2; exit 1; }
same() { [ "$2" = "$3" ] || ng "$1: $2 / $3"; ok "$1"; }

printf 'gif' >"$work/flow.gif"
printf 'png' >"$work/after.png"

export GIT_CONFIG_GLOBAL=$work/gitconfig GIT_CONFIG_NOSYSTEM=1
git config --global user.name verify
git config --global user.email verify@example.invalid
git config --global init.defaultBranch main
git config --global "url.$work/remote.git.insteadOf" https://github.com/example/app.git
git init -q --bare "$work/remote.git"
git init -q "$work/app"
cd "$work/app"
git remote add origin https://github.com/example/app.git
printf '*.png\n*.gif\n' >.gitignore
printf 'one\n' >a.txt
git add . && git commit -qm init && git push -q origin main

if "$skill/publish.sh" x "$work/after.png" 2>/dev/null; then ng 'main に載せた'; fi
ok 'main には載せない'

git checkout -qb feature
printf 'two\n' >a.txt
git commit -qam change
printf 'staged\n' >b.txt
git add b.txt
printf 'dirty\n' >a.txt
before=$(git status --porcelain)
tree=$(git rev-parse 'HEAD^{tree}')

if "$skill/publish.sh" x "$work/none.png" 2>/dev/null; then ng '無いファイルで通った'; fi
if "$skill/publish.sh" x "$work/flow.gif=保存するまで" "$work/after.png" 2>/dev/null; then ng '題が無くても通った'; fi
if "$skill/publish.sh" x "$work/after.png= " 2>/dev/null; then ng '空の題で通った'; fi
same '失敗したら push しない' "$(git ls-remote origin refs/heads/feature)" ''

mkdir sub
body=$(cd sub && "$skill/publish.sh" '保存' "$work/flow.gif=保存するまで" "$work/after.png=変更後: [設定] 画面" 2>"$work/push.log") || { cat "$work/push.log" >&2; ng 'publish.sh が失敗した'; }
sha=$(git rev-parse HEAD^)
base=https://github.com/example/app
same '本文に貼る行は、題と、コミットを指す画像' "$body" "#### 保存するまで

![保存するまで]($base/raw/$sha/.github/pr-media/01.gif)

#### 変更後: [設定] 画面

![変更後: 設定 画面]($base/raw/$sha/.github/pr-media/02.png)

[保存]($base/blob/$sha/.github/pr-media/README.md)"
same 'push した' "$(git ls-remote origin refs/heads/feature | cut -f1)" "$(git rev-parse HEAD)"
same '最後の中身は載せる前と同じ' "$(git rev-parse 'HEAD^{tree}')" "$tree"
same '作業中の変更はそのまま' "$(git status --porcelain)" "$before"
same '載せたファイル' "$(git ls-tree -r --name-only "$sha" .github | tr '\n' ' ')" '.github/pr-media/01.gif .github/pr-media/02.png .github/pr-media/README.md '
git show "$sha:.github/pr-media/01.gif" | cmp - "$work/flow.gif" || ng 'GIF の中身が違う'
git show "$sha:.github/pr-media/README.md"

git checkout -qf -b kept "$sha"
if "$skill/publish.sh" x "$work/after.png" 2>/dev/null; then ng '既にある pr-media を上書きした'; fi
ok '既にある pr-media は上書きしない'
