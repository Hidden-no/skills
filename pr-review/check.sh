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
same '対象外だけなら next は checks' "$(field "$out" next)" checks

git checkout -qb docs-only main
printf 'note\n' >>README.md
printf 'img\n' >shot.png
save docs-only
out=$("$measure" main)
same '文書と画像だけなら docs_only' "$(field "$out" docs_only)" 1
same '文書と画像だけなら S0' "$(field "$out" stage)" S0
same '文書と画像だけなら next は no-review' "$(field "$out" next)" no-review

git checkout -qb rename-js-md main
git mv src.js notes.md
save rename-js-md
out=$("$measure" main)
same 'js から md へのリネームは docs_only でない' "$(field "$out" docs_only)" 0

git checkout -qb delete-code-add-doc main
git rm -q src.js
printf 'note\n' >NOTES.md
save delete-code-add-doc
out=$("$measure" main)
same 'コード削除と文書追加は docs_only でない' "$(field "$out" docs_only)" 0

git checkout -qb small main
printf 'two\n' >>src.js
save small
out=$("$measure" main)
same '小さな変更は S1' "$(field "$out" stage)" S1
same '小さな変更は next が review' "$(field "$out" next)" review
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
plain=$work/plain
catalog=$work/catalog
updated=$work/updated
mkdir -p "$work/bin"
printf 'aaa111\n' >"$headfile"
printf 'review\nreviewed\n' >"$labels"
: >"$events"
printf 'src/a.js\n' >"$files"
printf '9\n' >"$prs"
: >"$plain"
: >"$catalog"
date -u +%Y-%m-%dT%H:%M:%SZ >"$updated"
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
plain=$work/plain
catalog=$work/catalog
updated=$work/updated
if [[ "$*" == *--help* ]]; then printf 'usage\n'; exit 0; fi

json_labels() {
  node -e 'const fs=require("fs"); const labels=fs.readFileSync(process.argv[1],"utf8").split(/\n/).filter(Boolean).map((name)=>({name})); process.stdout.write(JSON.stringify({headRefOid: fs.readFileSync(process.argv[2],"utf8").trim(), updatedAt: fs.readFileSync(process.argv[4],"utf8").trim(), labels, files: fs.readFileSync(process.argv[3],"utf8").split(/\n/).filter(Boolean).map((path)=>({path}))}));' "$labels" "$headfile" "$files" "$updated"
}

is_plain() {
  grep -qx "$1" "$plain" 2>/dev/null
}

add_label() {
  local name=$1
  grep -qix "$name" "$labels" || printf '%s\n' "$name" >>"$labels"
  if [ "$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "${FAKE_REVIEWING:-reviewing}" | tr '[:upper:]' '[:lower:]')" ]; then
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
    if is_plain "${3:-}"; then
      printf 'no pull requests found for branch\n' >&2
      exit 1
    fi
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
    node -e 'const fs=require("fs"); const want=String(process.argv[1]||"").toLowerCase(); const prs=fs.readFileSync(process.argv[2],"utf8").split(/\n/).filter(Boolean); const labels=fs.readFileSync(process.argv[3],"utf8").split(/\n/).filter(Boolean); const rows=prs.filter(()=>labels.some((name)=>name.toLowerCase()===want)).map((number)=>({number:Number(number)})); process.stdout.write(JSON.stringify(rows));' "${4:-reviewing}" "$prs" "$labels"
    exit 0
    ;;
  'repo view')
    printf '{"nameWithOwner":"example/app"}\n'
    exit 0
    ;;
  'label list')
    limit=
    shift 2
    while [ $# -gt 0 ]; do
      case "$1" in
        --limit|-L) limit=$2; shift 2 ;;
        --json|--jq|-q|--repo|-R) shift 2 ;;
        *) shift ;;
      esac
    done
    node -e 'const fs=require("fs"); const limit=process.argv[2]; let rows=fs.readFileSync(process.argv[1],"utf8").split(/\n/).filter(Boolean).map((line)=>{const [name,color,description]=line.split("\t"); return {name,color,description};}); if (limit) rows=rows.slice(0, Number(limit)); process.stdout.write(JSON.stringify(rows));' "$catalog" "$limit"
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
    existing=$(awk -F '\t' -v n="$name" 'tolower($1)==tolower(n){print $1; exit}' "$catalog")
    if [ -n "$existing" ]; then
      if [ "$force" = 1 ]; then
        awk -F '\t' -v n="$existing" 'tolower($1)!=tolower(n)' "$catalog" >"$catalog.tmp" || true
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
        [ "$method" = GET ] && method=POST
        shift 2 ;;
      --paginate|--slurp) shift ;;
      repos/*) path=${1//\{owner\}\/\{repo\}/example/app}; shift ;;
      *) shift ;;
    esac
  done
  case "$method $path" in
    "DELETE repos/example/app/issues/"*"/labels/"*)
      name=$(node -e 'process.stdout.write(decodeURIComponent(process.argv[1]))' "${path##*/labels/}")
      if [ "${FAKE_DELETE_FAIL:-}" = "$name" ]; then
        printf 'gh: Label does not exist (HTTP 404)\n' >&2
        exit 1
      fi
      remove_label "$name"
      ;;
    "POST repos/example/app/issues/"*"/labels")
      add_label "${field#labels[]=}"
      ;;
    "GET repos/example/app/issues/"*"/labels"*)
      node -e 'const fs=require("fs"); process.stdout.write(JSON.stringify(fs.readFileSync(process.argv[1],"utf8").split(/\n/).filter(Boolean).map((name)=>({name}))));' "$labels"
      ;;
    "GET repos/example/app/issues/"*"/events"*)
      if [ "${FAKE_NO_EVENTS:-}" = 1 ]; then
        printf '[]\n'
      else
        node -e 'const fs=require("fs"); const want=String(process.argv[2]||"reviewing").toLowerCase(); const labels=fs.readFileSync(process.argv[3],"utf8").split(/\n/).filter(Boolean); const reviewing=labels.find((name)=>name.toLowerCase()===want)||process.argv[2]||"reviewing"; process.stdout.write(JSON.stringify(fs.readFileSync(process.argv[1],"utf8").split(/\n/).filter(Boolean).map((created_at,i)=>({id:i+1,event:"labeled",label:{name:reviewing},created_at}))));' "$events" "${FAKE_REVIEWING:-reviewing}" "$labels"
      fi
      ;;
    "GET repos/example/app/pulls/"*"/files"*)
      node -e 'const fs=require("fs"); const rows=fs.readFileSync(process.argv[1],"utf8").split(/\n/).filter(Boolean).map((line)=>line.startsWith("{")?JSON.parse(line):({filename:line})); process.stdout.write(JSON.stringify(rows));' "$files"
      ;;
    "GET repos/example/app/issues?state=open"*)
      node -e 'const fs=require("fs"); const labels=fs.readFileSync(process.argv[1],"utf8").split(/\n/).filter(Boolean); const reviewing=String(process.argv[4]||"reviewing").toLowerCase(); const prs=fs.readFileSync(process.argv[2],"utf8").split(/\n/).filter(Boolean); const plain=fs.readFileSync(process.argv[3],"utf8").split(/\n/).filter(Boolean); const rows=[]; if (labels.some((name)=>name.toLowerCase()===reviewing)) { for (const number of plain) rows.push({number:Number(number)}); for (const number of prs) rows.push({number:Number(number), pull_request:{url:"https://example.invalid/"+number}}); } process.stdout.write(JSON.stringify(rows));' "$labels" "$prs" "$plain" "${FAKE_REVIEWING:-reviewing}"
      ;;
    "GET repos/example/app/labels"|"GET repos/example/app/labels?"*)
      node -e 'const fs=require("fs"); const rows=fs.readFileSync(process.argv[1],"utf8").split(/\n/).filter(Boolean).map((line)=>{const [name,color,description]=line.split("\t"); return {name,color,description};}); process.stdout.write(JSON.stringify(rows));' "$catalog"
      ;;
    "GET repos/example/app/labels/"*)
      name=${path##*/labels/}
      line=$(awk -F '\t' -v n="$name" 'tolower($1)==tolower(n){print; exit}' "$catalog")
      if [ -n "$line" ]; then
        node -e 'const line=process.argv[1]; const [n,color,description]=line.split("\t"); process.stdout.write(JSON.stringify({name:n,color,description}));' "$line"
      else
        printf 'gh: Not Found (HTTP 404)\n' >&2
        exit 1
      fi
      ;;
    "POST repos/example/app/labels")
      printf 'created\n'
      ;;
    "POST repos/example/app/pulls/"*"/reviews")
      printf '%s\n' "$method" >"$work/review.method"
      printf '%s\n' "$field" >"$work/review.fields"
      printf '{"id":1}\n'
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
has_ci() { grep -qix "$1" "$labels"; }
reset_labels() { printf '%s\n' "$@" >"$labels"; : >"$events"; date -u +%Y-%m-%dT%H:%M:%SZ >"$updated"; : >"$plain"; printf '9\n' >"$prs"; }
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

printf '%s\n' '{"filename":"notes.md","previous_filename":"src.js","status":"renamed"}' >"$files"
reset_labels
fails 'js から md へのリネームに no-review は付けない' "$label" 9 no-review

printf '%s\n' '{"filename":"src.js","status":"removed"}' '{"filename":"NOTES.md","status":"added"}' >"$files"
reset_labels
fails 'コード削除と文書追加に no-review は付けない' "$label" 9 no-review

printf 'src/a.js\n' >"$files"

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

reset_labels reviewing
printf '%s\n' "$(ago '2 hours ago')" >"$events"
printf '8\n' >"$plain"
out=$("$label" sweep)
has reviewing && ng '通常 Issue があると sweep が PR の reviewing を残した'
printf '%s\n' "$out" | grep -qx 9 || ng "通常 Issue のあと sweep が PR 番号を出していない: $out"
printf '%s\n' "$out" | grep -qx 8 && ng 'sweep が通常 Issue の番号を出した'
ok '通常 Issue があっても sweep は後続 PR を見る'

reset_labels reviewing
: >"$events"
printf '%s\n' "$(ago '2 hours ago')" >"$updated"
out=$("$label" sweep)
has reviewing && ng 'labeled が無い古い reviewing が sweep で残っている'
printf '%s\n' "$out" | grep -qx 9 || ng "labeled が無い sweep が PR 番号を出していない: $out"
ok 'labeled が無くても updated_at が古ければ sweep が外す'

reset_labels reviewing
: >"$events"
printf '%s\n' "$(ago '10 minutes ago')" >"$updated"
out=$("$label" sweep)
has reviewing || ng 'labeled が無く updated_at が新しい reviewing を sweep が外した'
[ -z "$out" ] || ng "labeled が無く新しい reviewing の sweep が番号を出した: $out"
ok 'labeled が無くても updated_at が新しければ sweep で残る'

reset_labels reviewing
: >"$events"
: >"$updated"
out=$("$label" sweep)
has reviewing && ng '時刻が取れない reviewing が sweep で残っている'
ok 'labeled も updated_at も無ければ stale として外す'

reset_labels reviewing
: >"$events"
printf '%s\n' "$(ago '2 hours ago')" >"$updated"
out=$("$label" 9 reviewing)
same 'labeled が無くても古ければ取り直せる' "$(field "$out" state)" reviewing

reset_labels reviewing
printf '%s\n' "$(ago '2 hours ago')" >"$events"
out=$("$label" 9 reviewing)
same '古い reviewing の取り直しは成功する' "$(field "$out" state)" reviewing
fails_code '取り直した reviewing の直後は二重起動を止める' 3 "$label" 9 reviewing

reset_labels
out=$("$label" 9 reviewing)
same 'review 無しの開始' "$(field "$out" state)" reviewing
fails_code 'review 無しでも reviewing 中は二重起動を止める' 3 "$label" 9 reviewing

reset_labels reviewing
printf '%s\n' "$(ago '2 hours ago')" >"$events"
fails_code 'stale reviewing の削除に失敗したら止まる' 3 env FAKE_DELETE_FAIL=reviewing "$label" 9 reviewing
has reviewing || ng '削除に失敗したのに reviewing が消えた'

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

printf 'Review\tffffff\told\n' >"$catalog"
out=$("$ensure")
printf '%s\n' "$out" | grep -q '^exists review$' || ng "大小文字違いの既存ラベルを見逃した: $out"
grep -q $'^Review\tffffff\told$' "$catalog" || ng '大小文字違いの既存ラベルを作り直した'
grep -q $'^review\t' "$catalog" && ng '大小文字違いで review を新規作成した'
ok '既存ラベルの判定は大小文字を区別しない'

: >"$catalog"
for i in $(seq 1 1000); do printf 'other-%s\tededed\t\n' "$i" >>"$catalog"; done
printf 'review\tffffff\told\n' >>"$catalog"
out=$("$ensure")
printf '%s\n' "$out" | grep -q '^exists review$' || ng "1000件超の一覧で review を見逃した: $out"
grep -q $'^review\tffffff\told$' "$catalog" || ng '1000件超の一覧で既存の色を壊した'
ok 'ラベル一覧は1000件を超えても取りこぼさない'

: >"$catalog"
out=$("$ensure" --review please --reviewing busy --needs-fix blocked --reviewed ok --no-review skip --deep-review heavy --review-full full)
same '指定名のラベル作成件数' "$(printf '%s\n' "$out" | grep -c '^created ')" 7
grep -q $'^please\t1D76DB\t' "$catalog" || ng '指定した review 名を作っていない'
grep -q $'^busy\tFBCA04\t' "$catalog" || ng '指定した reviewing 名を作っていない'
grep -q $'^review\t' "$catalog" && ng '指定があるのに既定の review を作った'
ok 'ensure-labels はカスタムラベル名を受け付ける'

reset_labels Reviewing
printf '%s\n' "$(ago '10 minutes ago')" >"$events"
printf '%s\n' "$(ago '2 hours ago')" >"$updated"
fails_code '別ケースの新しい Reviewing は二重起動を止める' 3 "$label" 9 reviewing
has Reviewing || ng '二重起動で Reviewing が消えた'

reset_labels Reviewing
printf '%s\n' "$(ago '2 hours ago')" >"$events"
out=$("$label" sweep)
has_ci reviewing && ng '古い Reviewing が sweep で残っている'
printf '%s\n' "$out" | grep -qx 9 || ng "別ケースの sweep が PR 番号を出していない: $out"
ok '古い Reviewing を sweep が外す'

reset_labels Reviewing Needs-Fix
out=$("$label" 9 --commit aaa111 --findings 1 --checks pass --unverified 0)
same '別ケースでも指摘があれば needs-fix' "$(field "$out" state)" needs-fix
has_ci needs-fix || ng '別ケースのあと needs-fix が付いていない'
has_ci reviewing && ng '別ケースのあと Reviewing が残っている'
has Reviewing && ng 'Reviewing が残っている'
has_ci reviewed && ng '別ケースのあと reviewed が付いた'
ok '別ケースの状態ラベルを付け替える'

reset_labels Reviewing Needs-Fix
out=$("$label" 9 --commit aaa111 --findings 0 --checks pass --unverified 0)
same '別ケースで直す指摘が無ければ reviewed' "$(field "$out" state)" reviewed
has_ci reviewed || ng '別ケースのあと reviewed が付いていない'
has_ci reviewing && ng 'reviewed のあと Reviewing が残っている'
has_ci needs-fix && ng 'reviewed のあと Needs-Fix が残っている'
ok '別ケースでも reviewed に付け替える'

reset_labels Review
out=$("$label" 9 reviewing)
same '別ケースの Review があっても開始できる' "$(field "$out" state)" reviewing
has_ci review && ng '開始後に Review が残っている'
has reviewing || ng '別ケースの Review のあと reviewing が付いていない'
ok '別ケースの依頼ラベルを外して開始する'

fails 'ensure-labels の知らない引数' "$ensure" --nope
fails 'sweep 以外の知らない操作' "$label" 9 done

comment_check=$skill/check-comment.sh
comment_post=$skill/comment.sh
good=$work/comment-good.md
cat >"$good" <<'EOF'
## Verdict

`needs-fix` · S1 · `c623466`（base `993641e`）
小さな変更なので S1。

## Findings

- `src/a.js:1` — 何が起きるか

## Verification

- テストが通った
EOF
"$comment_check" "$good" >/dev/null || ng '正しい COMMENT が落ちた'
ok '正しい COMMENT は通る'

fails_comment() {
  local name=$1 file=$2 got=0
  "$comment_check" "$file" >/dev/null 2>&1 || got=$?
  same "$name" "$got" 1
}

printf '## Verdict\n\n`needs-fix` · S1 · `c623466`（base `993641e`）\n理由\n' >"$work/comment-missing.md"
fails_comment '見出しが足りない COMMENT' "$work/comment-missing.md"

cat >"$work/comment-order.md" <<'EOF'
## Findings

指摘なし。

## Verdict

`reviewed` · S1 · `c623466`（base `993641e`）
理由

## Verification

- テスト
EOF
fails_comment '見出しの順が違う COMMENT' "$work/comment-order.md"

cat >"$work/comment-verdict.md" <<'EOF'
## Verdict

needs-fix S1

## Findings

指摘なし。

## Verification

- テスト
EOF
fails_comment 'Verdict の形が違う COMMENT' "$work/comment-verdict.md"

cat >"$work/comment-findings.md" <<'EOF'
## Verdict

`reviewed` · S1 · `c623466`（base `993641e`）
理由

## Findings

## Verification

- テスト
EOF
fails_comment '指摘なしの印が無い COMMENT' "$work/comment-findings.md"

cat >"$work/comment-unknown.md" <<'EOF'
## Verdict

`reviewed` · S1 · `c623466`（base `993641e`）
理由

## Findings

指摘なし。

## Verification

- テスト

## Summary

x
EOF
fails_comment '知らない見出しの COMMENT' "$work/comment-unknown.md"

indent_unknown() {
  local n=$1 pad file
  pad=$(printf '%*s' "$n" '')
  file=$work/comment-indent-unknown-$n.md
  cat >"$file" <<EOF
## Verdict

\`reviewed\` · S1 · \`c623466\`（base \`993641e\`）
理由

## Findings

指摘なし。

## Verification

- テスト

${pad}## Summary

x
EOF
  fails_comment "先頭空白 ${n} 個の知らない見出し" "$file"
}
indent_unknown 1
indent_unknown 2
indent_unknown 3

indent_ok() {
  local n=$1 pad file
  pad=$(printf '%*s' "$n" '')
  file=$work/comment-indent-ok-$n.md
  cat >"$file" <<EOF
${pad}## Verdict

\`reviewed\` · S1 · \`c623466\`（base \`993641e\`）
理由

${pad}## Findings

指摘なし。

${pad}## Verification

- テスト
EOF
  "$comment_check" "$file" >/dev/null || ng "先頭空白 ${n} 個の正規見出しが落ちた"
  ok "先頭空白 ${n} 個の正規見出しは通る"
}
indent_ok 1
indent_ok 2
indent_ok 3

cat >"$work/comment-indent-code.md" <<'EOF'
## Verdict

`reviewed` · S1 · `c623466`（base `993641e`）
理由

## Findings

指摘なし。

## Verification

- テスト

    ## Summary

x
EOF
"$comment_check" "$work/comment-indent-code.md" >/dev/null || ng '先頭空白 4 個の ## は見出しではないので落ちた'
ok '先頭空白 4 個の ## は見出しにしない'

cat >"$work/comment-indent-code-required.md" <<'EOF'
    ## Verdict

`reviewed` · S1 · `c623466`（base `993641e`）
理由

    ## Findings

指摘なし。

    ## Verification

- テスト
EOF
fails_comment '先頭空白 4 個の正規見出しは見出しにしない' "$work/comment-indent-code-required.md"

cat >"$work/comment-none.md" <<'EOF'
## Verdict

`reviewed` · S1 · `c623466`（base `993641e`）
理由

## Findings

指摘なし。

## Verification

- テスト
EOF
"$comment_check" "$work/comment-none.md" >/dev/null || ng '指摘なしの COMMENT が落ちた'
ok '指摘なしの COMMENT は通る'

fails 'check-comment の引数が無い' "$comment_check"
fails '無い本文' "$comment_check" "$work/none.md"

: >"$work/review.method"
"$comment_post" 9 aaa111 "$good" >/dev/null || ng '正しい COMMENT を投稿できなかった'
grep -qx POST "$work/review.method" || ng 'comment.sh が COMMENT を投稿していない'
ok 'comment.sh は正しい本文を投稿する'

: >"$work/review.method"
got=0
"$comment_post" 9 aaa111 "$work/comment-verdict.md" >/dev/null 2>&1 || got=$?
same '形の違う COMMENT は投稿しない' "$got" 1
[ ! -s "$work/review.method" ] || ng '形の違う COMMENT を投稿した'
ok '形の違う COMMENT は API を呼ばない'

: >"$work/review.method"
got=0
"$comment_post" 9 aaa111 "$work/comment-indent-unknown-3.md" >/dev/null 2>&1 || got=$?
same '先頭空白つきの知らない見出しは投稿しない' "$got" 1
[ ! -s "$work/review.method" ] || ng '先頭空白つきの知らない見出しを投稿した'
ok '先頭空白つきの知らない見出しは API を呼ばない'

fails 'comment.sh の引数が足りない' "$comment_post" 9
