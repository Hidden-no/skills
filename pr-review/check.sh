#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
skill=$(cd "${1:-$here/skills/pr-review}" && pwd)
measure=$skill/measure.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ok() { printf 'ok %s\n' "$1"; }
ng() { printf 'ng %s\n' "$1" >&2; exit 1; }
field() { printf '%s\n' "$1" | awk -F= -v k="$2" '$1 == k { print $2 }'; }
same() { [ "$2" = "$3" ] || ng "$1: $2 / $3"; ok "$1"; }
fails() {
  local name=$1 got=0
  shift
  "$@" >/dev/null 2>&1 || got=$?
  same "$name" "$got" 2
}
lines() {
  local path=$1 n=$2 i
  mkdir -p "$(dirname "$path")"
  : >"$path"
  for ((i = 1; i <= n; i++)); do printf 'line %s\n' "$i" >>"$path"; done
}
save() { git add -A && git commit -qm "$1"; }

export GIT_CONFIG_GLOBAL=$work/gitconfig GIT_CONFIG_NOSYSTEM=1
git config --global user.name verify
git config --global user.email verify@example.invalid
git init -q "$work/app"
cd "$work/app"
git checkout -qb main
printf 'base\n' >README.md
printf 'one\n' >src.js
mkdir -p src/auth
printf 'auth\n' >src/auth/login.js
save init
base=$(git rev-parse HEAD)

git checkout -qb docs
printf 'note\n' >>README.md
printf 'lock\n' >package-lock.json
mkdir -p dist
printf 'img\n' >shot.png
printf 'gen\n' >dist/out.js
save docs
out=$("$measure" main)
same '対象外だけなら S0' "$(field "$out" stage)" S0
same '対象外だけなら L は 0' "$(field "$out" L)" 0
same '対象外だけなら F は 0' "$(field "$out" F)" 0
same '分かれ目は main' "$(field "$out" fork)" "$base"

git checkout -qb small main
printf 'two\n' >>src.js
save small
out=$("$measure" main)
same '小さな変更は S1' "$(field "$out" stage)" S1
same '小さな変更の F' "$(field "$out" F)" 1
[ "$(field "$out" L)" -gt 0 ] || ng '小さな変更の L が 0'
ok '小さな変更の L は 1 以上'
head_small=$(git rev-parse HEAD)
same 'head は今のコミット' "$(field "$out" head)" "$head_small"

git checkout -qb medium main
lines src/a.js 30
lines src/b.js 30
lines src/c.js 30
save medium
out=$("$measure" main)
same 'ファイルが多ければ S2' "$(field "$out" stage)" S2
same '中規模の F' "$(field "$out" F)" 3
out=$("$measure" main --small-files 2)
same 'ファイル閾値を下げると S2' "$(field "$out" stage)" S2
out=$("$measure" main --small-lines 200 --small-files 10)
same '閾値を上げると S1' "$(field "$out" stage)" S1

git checkout -qb wide main
lines src/wide.js 90
save wide
out=$("$measure" main)
same '行が多ければ S2' "$(field "$out" stage)" S2

git checkout -qb large main
lines src/large.js 410
save large
out=$("$measure" main)
same '大規模は S3' "$(field "$out" stage)" S3

git checkout -qb deep small
out=$("$measure" main --deep)
same 'deep なら小さな変更でも S3' "$(field "$out" stage)" S3
same 'deep の印' "$(field "$out" deep)" 1

git checkout -qb auth main
printf 'changed\n' >>src/auth/login.js
save auth
out=$("$measure" main --important 'src/auth/**')
same '重要領域の小さな変更は S2' "$(field "$out" stage)" S2
same '重要領域の印' "$(field "$out" important)" 1
git checkout -qb auth-wide main
lines src/auth/login.js 90
save auth-wide
out=$("$measure" main --important 'src/auth')
same '重要領域の大きい変更は S3' "$(field "$out" stage)" S3

git checkout -qb review main
printf 'a\n' >>src.js
save first
first=$(git rev-parse HEAD)
printf 'b\n' >>src.js
save second
out=$("$measure" main --since "$first")
same '再レビューの from は前回コミット' "$(field "$out" from)" "$first"
same '再レビューの since' "$(field "$out" since)" "$first"
same '再レビューでも分かれ目は main' "$(field "$out" fork)" "$base"
same '再レビューの F は前回以降だけ' "$(field "$out" F)" 1
out=$("$measure" main)
same 'since が無ければ分かれ目から測る' "$(field "$out" from)" "$base"

git checkout -q main
printf 'later\n' >>src.js
save later
git checkout -q small
out=$("$measure" main)
same '向き先が先に進んでも分かれ目は元のまま' "$(field "$out" fork)" "$base"

fails '無い向き先' "$measure" origin/none
fails '引数が無い' "$measure"
fails '無い since' "$measure" main --since none
fails '数字でない閾値' "$measure" main --small-lines x

label=$skill/label.sh
labels=$work/labels
headfile=$work/head
mkdir -p "$work/bin"
printf 'aaa111\n' >"$headfile"
printf 'review\nreviewed\n' >"$labels"
cat >"$work/bin/gh" <<GH
#!/usr/bin/env bash
set -euo pipefail
if [[ "\$*" == *--help* ]]; then printf 'usage\n'; exit 0; fi
case "\$1 \$2" in
  'pr view')
    node -e 'const fs=require("fs"); const labels=fs.readFileSync(process.argv[1],"utf8").split(/\n/).filter(Boolean).map((name)=>({name})); process.stdout.write(JSON.stringify({headRefOid: fs.readFileSync(process.argv[2],"utf8").trim(), labels}));' "$labels" "$headfile"
    ;;
  'pr edit')
    shift 2
    while [ \$# -gt 0 ]; do
      case "\$1" in
        --add-label)
          grep -qx "\$2" "$labels" || printf '%s\n' "\$2" >>"$labels"
          shift 2 ;;
        --remove-label)
          grep -vx "\$2" "$labels" >"$labels.tmp" || true
          mv "$labels.tmp" "$labels"
          shift 2 ;;
        *) shift ;;
      esac
    done
    ;;
  *) printf 'gh: label check では pr view と pr edit だけ\n' >&2; exit 1 ;;
esac
GH
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH"

has() { grep -qx "$1" "$labels"; }
reset_labels() { printf '%s\n' "$@" >"$labels"; }

reset_labels review reviewed
out=$("$label" 9 --commit aaa111 --findings 1 --checks pass --unverified 0)
same '指摘があれば needs-fix' "$(field "$out" state)" needs-fix
has needs-fix || ng 'needs-fix が付いていない'
has reviewed && ng 'reviewed が残っている'
has review && ng 'review が残っている'
ok '指摘のあと依頼と反対ラベルが外れる'

reset_labels review needs-fix
out=$("$label" 9 --commit aaa111 --findings 0 --checks pass --unverified 0)
same '直す指摘が無ければ reviewed' "$(field "$out" state)" reviewed
has reviewed || ng 'reviewed が付いていない'
has needs-fix && ng 'needs-fix が残っている'
ok 'reviewed の付け替え'

reset_labels
out=$("$label" 9 --commit aaa111 --findings 0 --checks fail --unverified 0)
same 'チェック失敗は needs-fix' "$(field "$out" state)" needs-fix

reset_labels
out=$("$label" 9 --commit aaa111 --findings 0 --checks pass --unverified 1)
same '確かめられなければ needs-fix' "$(field "$out" state)" needs-fix

reset_labels needs-fix reviewed
printf 'bbb222\n' >"$headfile"
out=$("$label" 9 --commit aaa111 --findings 0 --checks pass --unverified 0)
same 'head が進んだら stale' "$(field "$out" state)" stale
has needs-fix && ng 'stale で needs-fix が残っている'
has reviewed && ng 'stale で reviewed が残っている'
ok 'stale では状態ラベルを外す'

printf 'aaa111\n' >"$headfile"
reset_labels
out=$("$label" 9 --commit aaa111 --findings 1 --checks pass --unverified 0 --needs-fix blocked --reviewed ok --review please)
same '指定した needs-fix 名' "$(field "$out" state)" blocked
has blocked || ng '指定したラベルが付いていない'
ok 'ラベル名を変えられる'

fails 'label の引数が足りない' "$label" 9
fails 'findings が 0/1 でない' "$label" 9 --commit aaa111 --findings yes --checks pass --unverified 0
