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
same 'lock と生成物がある文書変更は docs_only でない' "$(field "$out" docs_only)" 0

git checkout -qb docs-only main
printf 'note\n' >>README.md
printf 'img\n' >shot.png
save docs-only
out=$("$measure" main)
same '文書と画像だけなら docs_only' "$(field "$out" docs_only)" 1
same '文書と画像だけなら S0' "$(field "$out" stage)" S0

git checkout -qb small main
printf 'two\n' >>src.js
save small
out=$("$measure" main)
same '小さな変更は S1' "$(field "$out" stage)" S1
same 'コード変更は docs_only でない' "$(field "$out" docs_only)" 0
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
ensure=$skill/ensure-labels.sh
labels=$work/labels
headfile=$work/head
events=$work/events
files=$work/files
prs=$work/prs
catalog=$work/catalog
mkdir -p "$work/bin"
printf 'aaa111\n' >"$headfile"
printf 'review\nreviewed\n' >"$labels"
: >"$events"
printf 'src/a.js\n' >"$files"
printf '9\n' >"$prs"
: >"$catalog"
export FAKE_GH_WORK=$work
cat >"$work/bin/gh" <<'GH'
#!/usr/bin/env bash
set -euo pipefail
work=${FAKE_GH_WORK:?}
labels=$work/labels
headfile=$work/head
events=$work/events
files=$work/files
prs=$work/prs
catalog=$work/catalog
if [[ "$*" == *--help* ]]; then printf 'usage\n'; exit 0; fi

json_labels() {
  node -e 'const fs=require("fs"); const labels=fs.readFileSync(process.argv[1],"utf8").split(/\n/).filter(Boolean).map((name)=>({name})); process.stdout.write(JSON.stringify({headRefOid: fs.readFileSync(process.argv[2],"utf8").trim(), labels, files: fs.readFileSync(process.argv[3],"utf8").split(/\n/).filter(Boolean).map((path)=>({path}))}));' "$labels" "$headfile" "$files"
}

add_label() {
  local name=$1
  grep -qx "$name" "$labels" || printf '%s\n' "$name" >>"$labels"
  if [ "$name" = reviewing ] || [ "$name" = "${FAKE_REVIEWING:-reviewing}" ]; then
    date -u +%Y-%m-%dT%H:%M:%SZ >>"$events"
  fi
}

remove_label() {
  local name=$1
  if ! grep -qx "$name" "$labels"; then
    printf 'gh: Label does not exist (HTTP 404)\n' >&2
    return 1
  fi
  grep -vx "$name" "$labels" >"$labels.tmp" || true
  mv "$labels.tmp" "$labels"
}

case "${1:-} ${2:-}" in
  'pr view')
    json_labels
    exit 0
    ;;
  'pr edit')
    shift 2
    while [ $# -gt 0 ]; do
      case "$1" in
        --add-label) add_label "$2"; shift 2 ;;
        --remove-label) remove_label "$2" || true; shift 2 ;;
        *) shift ;;
      esac
    done
    exit 0
    ;;
  'pr list')
    node -e 'const fs=require("fs"); const want=process.argv[1]; const prs=fs.readFileSync(process.argv[2],"utf8").split(/\n/).filter(Boolean); const labels=fs.readFileSync(process.argv[3],"utf8").split(/\n/).filter(Boolean); const rows=prs.filter(()=>labels.includes(want)).map((number)=>({number:Number(number)})); process.stdout.write(JSON.stringify(rows));' "${4:-reviewing}" "$prs" "$labels"
    exit 0
    ;;
  'repo view')
    printf '{"nameWithOwner":"example/app"}\n'
    exit 0
    ;;
  'label list')
    node -e 'const fs=require("fs"); const rows=fs.readFileSync(process.argv[1],"utf8").split(/\n/).filter(Boolean).map((line)=>{const [name,color,description]=line.split("\t"); return {name,color,description};}); process.stdout.write(JSON.stringify(rows));' "$catalog"
    exit 0
    ;;
  'label create')
    name=$3
    color=ededed
    description=
    force=0
    shift 3
    while [ $# -gt 0 ]; do
      case "$1" in
        --color) color=${2#\#}; shift 2 ;;
        --description) description=$2; shift 2 ;;
        --force) force=1; shift ;;
        --repo) shift 2 ;;
        *) shift ;;
      esac
    done
    if grep -q "^${name}	" "$catalog"; then
      if [ "$force" = 1 ]; then
        grep -v "^${name}	" "$catalog" >"$catalog.tmp" || true
        mv "$catalog.tmp" "$catalog"
      else
        printf 'label already exists\n' >&2
        exit 1
      fi
    fi
    printf '%s\t%s\t%s\n' "$name" "$color" "$description" >>"$catalog"
    exit 0
    ;;
  'api '*)
    ;;
esac

if [ "${1:-}" = api ]; then
  shift
  method=GET
  path=
  field=
  while [ $# -gt 0 ]; do
    case "$1" in
      -X|--method) method=$2; shift 2 ;;
      -f|--raw-field|--field)
        field=$2
        shift 2 ;;
      --paginate|--slurp) shift ;;
      repos/*) path=${1//\{owner\}\/\{repo\}/example/app}; shift ;;
      *) shift ;;
    esac
  done
  case "$method $path" in
    "DELETE repos/example/app/issues/"*"/labels/"*)
      name=${path##*/labels/}
      remove_label "$name"
      ;;
    "POST repos/example/app/issues/"*"/labels")
      add_label "${field#labels[]=}"
      ;;
    "GET repos/example/app/issues/"*"/labels"*)
      node -e 'const fs=require("fs"); process.stdout.write(JSON.stringify(fs.readFileSync(process.argv[1],"utf8").split(/\n/).filter(Boolean).map((name)=>({name}))));' "$labels"
      ;;
    "GET repos/example/app/issues/"*"/events"*)
      node -e 'const fs=require("fs"); const reviewing=process.argv[2]||"reviewing"; process.stdout.write(JSON.stringify(fs.readFileSync(process.argv[1],"utf8").split(/\n/).filter(Boolean).map((created_at)=>({event:"labeled",label:{name:reviewing},created_at}))));' "$events" "${FAKE_REVIEWING:-reviewing}"
      ;;
    "GET repos/example/app/pulls/"*"/files"*)
      node -e 'const fs=require("fs"); process.stdout.write(JSON.stringify(fs.readFileSync(process.argv[1],"utf8").split(/\n/).filter(Boolean).map((filename)=>({filename}))));' "$files"
      ;;
    "GET repos/example/app/issues?state=open"*)
      node -e 'const fs=require("fs"); const labels=fs.readFileSync(process.argv[1],"utf8").split(/\n/).filter(Boolean); const reviewing=process.argv[3]||"reviewing"; const prs=fs.readFileSync(process.argv[2],"utf8").split(/\n/).filter(Boolean); process.stdout.write(JSON.stringify(labels.includes(reviewing)?prs.map((number)=>({number:Number(number)})):[]));' "$labels" "$prs" "${FAKE_REVIEWING:-reviewing}"
      ;;
    "GET repos/example/app/labels/"*)
      name=${path##*/labels/}
      if grep -q "^${name}	" "$catalog"; then
        node -e 'const fs=require("fs"); const name=process.argv[2]; const line=fs.readFileSync(process.argv[1],"utf8").split(/\n/).find((row)=>row.startsWith(name+"\t")); const [n,color,description]=line.split("\t"); process.stdout.write(JSON.stringify({name:n,color,description}));' "$catalog" "$name"
      else
        printf 'gh: Not Found (HTTP 404)\n' >&2
        exit 1
      fi
      ;;
    "POST repos/example/app/labels")
      printf 'created\n'
      ;;
    *)
      printf 'gh: 未対応の api %s %s\n' "$method" "$path" >&2
      exit 1
      ;;
  esac
  exit 0
fi

case "${1:-} ${2:-}" in
  'pr view'|'pr edit'|'pr list'|'repo view'|'label list'|'label create') ;;
  *) printf 'gh: 未対応 %s\n' "$*" >&2; exit 1 ;;
esac
GH
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH"

has() { grep -qx "$1" "$labels"; }
reset_labels() { printf '%s\n' "$@" >"$labels"; : >"$events"; }
ago() { date -u -d "$1" +%Y-%m-%dT%H:%M:%SZ; }
fails_code() {
  local name=$1 want=$2 got=0
  shift 2
  "$@" >/dev/null 2>&1 || got=$?
  same "$name" "$got" "$want"
}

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

reset_labels needs-fix reviewed reviewing
printf 'bbb222\n' >"$headfile"
out=$("$label" 9 --commit aaa111 --findings 0 --checks pass --unverified 0)
same 'head が進んだら stale' "$(field "$out" state)" stale
has needs-fix && ng 'stale で needs-fix が残っている'
has reviewed && ng 'stale で reviewed が残っている'
has reviewing && ng 'stale で reviewing が残っている'
ok 'stale では状態ラベルを外す'

printf 'aaa111\n' >"$headfile"
reset_labels
out=$("$label" 9 --commit aaa111 --findings 1 --checks pass --unverified 0 --needs-fix blocked --reviewed ok --review please)
same '指定した needs-fix 名' "$(field "$out" state)" blocked
has blocked || ng '指定したラベルが付いていない'
ok 'ラベル名を変えられる'

fails 'label の引数が足りない' "$label" 9
fails 'findings が 0/1 でない' "$label" 9 --commit aaa111 --findings yes --checks pass --unverified 0

reset_labels review reviewed review-full
out=$("$label" 9 reviewing)
same '開始すると reviewing' "$(field "$out" state)" reviewing
has reviewing || ng 'reviewing が付いていない'
has review && ng '開始後に review が残っている'
has reviewed && ng '開始後に reviewed が残っている'
has review-full && ng '開始後に review-full が残っている'
ok '開始で依頼と review-full が外れる'

reset_labels reviewing
printf '%s\n' "$(ago '10 minutes ago')" >"$events"
fails_code '新しい reviewing は二重起動を止める' 3 "$label" 9 reviewing
has reviewing || ng '二重起動で reviewing が消えた'

reset_labels needs-fix
out=$("$label" 9 reviewing)
same 'review が無くても開始できる' "$(field "$out" state)" reviewing
has reviewing || ng '依頼なし開始で reviewing が付いていない'
has needs-fix && ng '依頼なし開始で needs-fix が残っている'

reset_labels reviewing
printf '%s\n' "$(ago '2 hours ago')" >"$events"
out=$("$label" 9 reviewing)
same '1時間を過ぎた reviewing は取り直せる' "$(field "$out" state)" reviewing

reset_labels reviewing review
out=$("$label" 9 --commit aaa111 --findings 0 --checks pass --unverified 0)
same 'レビュー中に review が戻ったら review を残す' "$(field "$out" state)" review
has review || ng '付け直した review が残っていない'
has reviewed && ng '付け直した review の上に reviewed が付いた'
has reviewing && ng '付け直した review のあと reviewing が残っている'

reset_labels reviewing
out=$("$label" 9 none)
same 'none で状態ラベルを外す' "$(field "$out" state)" none
has reviewing && ng 'none のあと reviewing が残っている'

printf 'README.md\nshot.png\n' >"$files"
reset_labels review
out=$("$label" 9 no-review)
same '文書と画像だけなら no-review' "$(field "$out" state)" no-review
has no-review || ng 'no-review が付いていない'
has review && ng 'no-review のあと review が残っている'

printf 'src/a.js\n' >"$files"
reset_labels
fails 'コードがある PR に no-review は付けない' "$label" 9 no-review

reset_labels reviewing
printf '%s\n' "$(ago '10 minutes ago')" >"$events"
out=$("$label" sweep)
has reviewing || ng '新しい reviewing を sweep が外した'
[ -z "$out" ] || ng "新しい reviewing の sweep が番号を出した: $out"
ok '新しい reviewing は sweep で残る'

reset_labels reviewing
printf '%s\n' "$(ago '2 hours ago')" >"$events"
out=$("$label" sweep)
has reviewing && ng '古い reviewing が sweep で残っている'
printf '%s\n' "$out" | grep -qx 9 || ng "sweep が PR 番号を出していない: $out"
ok '古い reviewing を sweep が外す'

reset_labels reviewing
printf '%s\n' "$(ago '2 hours ago')" >"$events"
out=$("$label" sweep --stale 10800)
has reviewing || ng '閾値を延ばした sweep が reviewing を外した'
ok 'sweep の秒数を変えられる'

: >"$catalog"
out=$("$ensure")
same 'ラベル作成の件数' "$(printf '%s\n' "$out" | grep -c '^created ')" 7
grep -q $'^review\t1D76DB\t' "$catalog" || ng 'review の色が違う'
ok '7つのラベルを作る'

out=$("$ensure")
same '2回目は作らない' "$(printf '%s\n' "$out" | grep -c '^exists ')" 7
ok 'ラベル作成は冪等'

printf 'review\tffffff\told\n' >"$catalog"
out=$("$ensure")
grep -q $'^review\tffffff\told$' "$catalog" || ng '既存の色を壊した'
ok '既存ラベルの色は残す'

out=$("$ensure" --force)
grep -q $'^review\t1D76DB\t' "$catalog" || ng '--force で色が戻らない'
ok '--force で色と説明を戻す'

: >"$catalog"
out=$("$ensure" --dry-run --repo example/app)
printf '%s\n' "$out" | grep -q 'dry-run create review' || ng 'dry-run の印が無い'
[ ! -s "$catalog" ] || ng 'dry-run がラベルを作った'
ok 'dry-run と --repo を受け付ける'

fails 'ensure-labels の知らない引数' "$ensure" --nope
fails 'sweep 以外の知らない操作' "$label" 9 done

skill_md=$skill/SKILL.md
grep -q '^## Verdict$' "$skill_md" || ng 'SKILL.md に ## Verdict が無い'
grep -q '^## Findings$' "$skill_md" || ng 'SKILL.md に ## Findings が無い'
grep -q '^## Verification$' "$skill_md" || ng 'SKILL.md に ## Verification が無い'
grep -q '^## Not verified$' "$skill_md" || ng 'SKILL.md に ## Not verified が無い'
ok 'COMMENT の見出しが SKILL.md にある'
