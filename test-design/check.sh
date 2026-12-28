#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
skill=$(cd "${1:-$here/skills/test-design}" && pwd)
uncovered=$skill/uncovered.sh
work=$(mktemp -d)
trap 'rm -rf "${work:?}"' EXIT

same() {
  if [ "$2" != "$3" ]; then
    printf 'ng %s\n--- 出たもの\n%s\n--- 期待\n%s\n' "$1" "$2" "$3" >&2
    exit 1
  fi
  printf 'ok %s\n' "$1"
}
exits() {
  local name=$1 want=$2 got=0
  shift 2
  "$@" >"$work/last" 2>&1 || got=$?
  [ "$got" = "$want" ] || cat "$work/last" >&2
  same "$name" "$got" "$want"
}
shows() { same "$1" "$(grep -cF -- "$2" "$work/last" || true)" 1; }
save() { git add -A && git commit -qm "$1"; }

export GIT_CONFIG_GLOBAL=$work/gitconfig GIT_CONFIG_NOSYSTEM=1
git config --global user.name verify
git config --global user.email verify@example.invalid
git init -q "$work/app"
cd "$work/app"
git checkout -qb main
mkdir -p src packages/a/src
printf 'lcov.info\n' >.gitignore
printf 'one\ntwo\nthree\n' | tee src/a.js src/b.js >packages/a/src/a.js
save init
git checkout -qb feature

printf 'SF:src/a.js\nDA:1,0\nDA:2,0\nDA:3,0\nend_of_record\n' >lcov.info
exits '変えていなければ、通らない行があっても出さない' 0 "$uncovered" main lcov.info
same '何も出さない' "$(cat "$work/last")" ''

printf 'one\nTWO\nTHREE\nfour\nfive\nsix\n' >src/a.js
save edit
printf 'SF:src/a.js\nDA:1,0\nDA:2,0\nDA:3,0\nDA:5,4\nDA:6,0\nend_of_record\n' >lcov.info
exits '変えた行で通らないものがある' 1 "$uncovered" main lcov.info
same '変えた行だけを、続きはまとめて出す' "$(cat "$work/last")" 'src/a.js:2-3
src/a.js:6'

printf 'SF:%s/src/a.js\nDA:2,0\nDA:3,1\nDA:6,1\nend_of_record\nSF:src/a.js\nDA:2,1\nend_of_record\nSF:src/new.test.js\nDA:1,0\nend_of_record\n' "$PWD" >lcov.info
exits '絶対パスでも読み、別のテストが通していれば数える' 0 "$uncovered" main lcov.info

printf 'new\n' | tee 'src/新 規.js' src/new.test.js src/note.md >/dev/null
exits 'コミット前の新しいファイル' 1 "$uncovered" main lcov.info
same 'テストと、別の種類のファイルは出さない' "$(cat "$work/last")" 'src/新 規.js: どのテストも読み込んでいない'
save new

printf 'one\nTWO\nthree\n' >packages/a/src/a.js
printf 'SF:src/a.js\nDA:2,0\nend_of_record\n' >packages/a/lcov.info
cd packages/a
"$uncovered" main lcov.info >"$work/last" || true
same 'モノレポでは、lcov を出したフォルダから読む' "$(grep packages "$work/last")" 'packages/a/src/a.js:2'
cd "$work/app"

exits '無い向き先' 2 "$uncovered" origin/none lcov.info
exits 'lcov ではないファイル' 2 "$uncovered" main src/a.js
exits '引数が足りない' 2 "$uncovered" main

if ! "${JAVA:-java}" -version >/dev/null 2>&1; then
  printf 'skip tlc.sh: java が無い\n'
  exit 0
fi
tlc=$skill/tlc.sh
model() { mkdir "$work/$1" && cp -R "$here/fixtures/lease" "$work/$1/lease" && cd "$work/$1/lease"; }
edit() { sed "$1" "$2" >"$work/edited" && cp "$work/edited" "$2"; }

model good
exits '守られていて、守りを外すと破れる' 0 "$tlc" .
shows '外した守りと手順を出す' 'GuardVersion を外すと破れる（two-people: Read → Read → Write → Write）'

model broken
edit 's/GuardVersion = TRUE/GuardVersion = FALSE/' checks/two-people.cfg
exits '約束が破れたら落ちる' 1 "$tlc" .

mv checks/two-people.cfg checks/known-two-people.cfg
cp "$here/fixtures/lease/checks/two-people.cfg" checks/
exits '既知の不具合では落ちない' 0 "$tlc" .
shows '既知の不具合と分かる' 'KNOWN known-two-people'
cp checks/two-people.cfg checks/known-two-people.cfg
exits '既知の不具合が直ったら知らせる' 1 "$tlc" .

model blind
edit 's/^SavedKept == .*/SavedKept == doc.ver >= 0/' Lease.tla
exits '守りを外しても破れない検査は落ちる' 1 "$tlc" .
shows '何も見ていない守りを出す' 'GuardVersion を外しても破れない'

model idle
edit 's/phase\[p\] \\in {"idle", "refused"}/phase[p] = "never"/' Lease.tla
exits '動かない手があれば落ちる' 1 "$tlc" .
shows '動かない手を出す' 'Read は一度も動いていない'

model unguarded
edit '/GuardVersion/d' checks/two-people.cfg
edit 's/People, GuardVersion/People/; s/GuardVersion/TRUE/' Lease.tla
exits '外せる守りが無ければ落ちる' 1 "$tlc" .

model typo
edit 's/^Next == .*/Next == Nope/' Lease.tla
exits 'モデルの間違いは、破れたことにしない' 2 "$tlc" .
