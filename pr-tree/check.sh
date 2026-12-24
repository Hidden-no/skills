#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tree=$(cd "${1:-$here/skills/pr-tree}" && pwd)/tree.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

same() {
  if [ "$2" != "$3" ]; then
    printf 'ng %s\n--- 出たもの\n%s\n--- 期待\n%s\n' "$1" "$2" "$3" >&2
    exit 1
  fi
  printf 'ok %s\n' "$1"
}
fails() {
  local name=$1 got=0
  shift
  "$@" >/dev/null 2>&1 || got=$?
  same "$name" "$got" 2
}
put() {
  local path
  for path in "$@"; do
    mkdir -p "$(dirname "$path")"
    seq 1 20 | sed "s|^|$path |" >"$path"
  done
}
save() { git add -A && git commit -qm "$1"; }

export GIT_CONFIG_GLOBAL=$work/gitconfig GIT_CONFIG_NOSYSTEM=1
git config --global user.name verify
git config --global user.email verify@example.invalid
git init -q "$work/app"
cd "$work/app"
git checkout -qb main
put README.md src/app.ts src/pages/home/date.ts src/pages/home/home.ts src/pages/old.ts src/lib/a.ts
put legacy/{1,2,3,4,5}.ts parts/{1,2,3,4,5}.ts parts/keep.ts
save init

git checkout -qb edit
printf 'x\n' >>src/app.ts
save edit
same '中身を直しただけなら何も出さない' "$("$tree" main)" ''

git checkout -qb feature main
put src/pages/orders/api.ts src/pages/orders/ui/list.ts src/pages/orders/ui/row.ts src/pages/orders/orders.test.ts
mkdir -p src/shared
git mv src/pages/home/date.ts src/shared/date.ts
git mv src/lib/a.ts src/lib/b.ts
git rm -q src/pages/old.ts
printf 'x\n' >>src/app.ts
save feature
same '足す・動かす・消す' "$("$tree" main)" 'src/
├─ lib/b.ts              lib/a.ts から改名: （役割）
├─ pages/
│  ├─ old.ts             消した: （役割）
│  └─ orders/            足した: （役割）
│     ├─ api.ts          （役割）
│     ├─ orders.test.ts  （役割）
│     └─ ui/
│        ├─ list.ts      （役割）
│        └─ row.ts       （役割）
└─ shared/date.ts        pages/home/ から移動: （役割）'
same '下のフォルダからでも同じ' "$(cd src/lib && "$tree" main)" "$("$tree" main)"
same 'pathspec で除く' "$("$tree" main ':!*.test.ts' ':!src/pages/orders/ui' ':!src/lib')" 'src/
├─ pages/
│  ├─ old.ts         消した: （役割）
│  └─ orders/api.ts  足した: （役割）
└─ shared/date.ts    pages/home/ から移動: （役割）'

git checkout -q main
put src/later.ts
save later
git checkout -q feature
same '向き先が先に進んでも同じ' "$("$tree" main | grep -c later || true)" 0

git checkout -qb folders edit
git rm -rq legacy
mkdir -p lib/parts
git mv parts/{1,2,3,4,5}.ts lib/parts/
save folders
same 'まとめて動かした・消したフォルダは1行' "$("$tree" main)" 'legacy/     消した（5ファイル）: （役割）

lib/parts/  parts/ から移動（5ファイル）: （役割）'

git checkout -qb names edit
put docs/日本語.md docs/ab.md 'docs/a b.md' NOTE.md
save names
same '日本語と空白のある名前も、列が揃う' "$("$tree" main)" 'NOTE.md       足した: （役割）

docs/         足した: （役割）
├─ a b.md     （役割）
├─ ab.md      （役割）
└─ 日本語.md  （役割）'

fails '無い向き先' "$tree" origin/none
fails '引数が無い' "$tree"
