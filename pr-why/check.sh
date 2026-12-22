#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
related=$(cd "${1:-$here/skills/pr-why}" && pwd)/related-prs.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ng() { printf 'ng %s\n' "$1" >&2; exit 1; }
same() { [ "$2" = "$3" ] || ng "$1: 「$2」 / 「$3」"; printf 'ok %s\n' "$1"; }
subjects() { "$related" origin/main | cut -d' ' -f2-; }

export GIT_CONFIG_GLOBAL=$work/gitconfig GIT_CONFIG_NOSYSTEM=1
git config --global user.name verify
git config --global user.email verify@example.invalid
git config --global init.defaultBranch main
git init -q "$work/app"
cd "$work/app"
printf 'seed\n' >README.md
git add . && git commit -qm init
git checkout -qb old-decision
printf 'keep this decision\n' >decision.txt
git add .
GIT_AUTHOR_DATE=2020-01-15T00:00:00Z GIT_COMMITTER_DATE=2020-01-15T00:00:00Z git commit -qm 'record the old decision'
git checkout -q main
git merge -q --no-ff old-decision -m 'Merge pull request #7 from example/old-decision'
git update-ref refs/remotes/origin/main HEAD

git checkout -qb add-only
printf 'added only\n' >>decision.txt
git commit -qam 'add a line'
same '足しただけなら何も出さない' "$(subjects)" ''

git checkout -qb rewrite main
printf 'replaced the decision\n' >decision.txt
git commit -qam 'change the old decision'
want='Merge pull request #7 from example/old-decision'
same '書き換えた行を入れた PR を、古くても出す' "$(subjects)" "$want"
same '下のフォルダからでも同じ' "$(mkdir -p sub && cd sub && subjects)" "$want"

git checkout -q main
printf 'one\ntwo\nthree\nkeep this decision\n' >decision.txt
git commit -qam 'docs: add lines above (#8)'
git update-ref refs/remotes/origin/main HEAD
git checkout -q rewrite
same 'main が先に進んでも同じ' "$(subjects)" "$want"

git checkout -qb squashed main
printf 'one\ntwo\n3\nkeep this decision\n' >decision.txt
git commit -qam 'change a squashed line'
same 'squash でマージした PR も出す' "$(subjects)" 'docs: add lines above (#8)'
