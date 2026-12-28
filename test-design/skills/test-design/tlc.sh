#!/usr/bin/env bash
set -euo pipefail

version=1.7.4
sha=936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88

die() { printf '%s\n' "$*" >&2; exit 2; }
[ $# -eq 1 ] && [ -d "$1" ] || die '使い方: tlc.sh <モデルのフォルダ>'
dir=$(cd "$1" && pwd)
shopt -s nullglob
specs=("$dir"/*.tla)
configs=("$dir"/checks/*.cfg)
[ ${#specs[@]} -gt 0 ] || die "$1 に .tla が無い"
[ ${#configs[@]} -gt 0 ] || die "$1/checks に .cfg が無い"
if [ ${#specs[@]} -eq 1 ]; then spec=${specs[0]}; else spec=$dir/$(basename "$dir").tla; fi
[ -f "$spec" ] || die ".tla が2つ以上あるときは、走らせるものをフォルダと同じ名前にする: $(basename "$spec")"
module=$(basename "$spec" .tla)

java=${JAVA:-java}
"$java" -version >/dev/null 2>&1 || die 'java が動かない。Java 11 以上を入れるか、JAVA に場所を渡す'

sum() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d ' ' -f 1; }
jar=${TLA2TOOLS:-$HOME/.cache/tla2tools/$version/tla2tools.jar}
if [ ! -f "$jar" ]; then
  [ -z "${TLA2TOOLS:-}" ] || die "$jar が無い"
  mkdir -p "$(dirname "$jar")"
  curl -fsSL -o "$jar.$$" "https://github.com/tlaplus/tlaplus/releases/download/v$version/tla2tools.jar" ||
    die 'TLC を落とせない。落とした tla2tools.jar の場所を TLA2TOOLS に渡す'
  mv "$jar.$$" "$jar"
fi
[ "$(sum "$jar")" = "$sha" ] || die "TLC が $version ではない。消してからやり直す: $jar"

out=$(mktemp -d)
fail=0
ng() { printf 'NG    %s\n' "$*"; fail=1; }
ok() { printf 'OK    %s\n' "$*"; }

run() {
  local label=$1 config=$2 code=0
  mkdir "$out/$label"
  cp "$dir"/*.tla "$out/$label/"
  cp "$config" "$out/$label/$module.cfg"
  (cd "$out/$label" && "$java" -XX:+UseParallelGC "-Djava.io.tmpdir=$out/$label" -cp "$jar" tlc2.TLC \
    -coverage 1 -workers auto -metadir states "$module.tla") >"$out/$label/tlc.out" 2>&1 || code=$?
  rm -rf "${out:?}/${label:?}/states"
  case "$code" in
    0) return 0 ;;
    11|12|13) return 1 ;;
  esac
  grep -m 1 -A 12 -E '^Error|rror:|\*\*\*' "$out/$label/tlc.out" >&2 || true
  die "$label: TLC が検査できずに止まった（終了コード $code）: $out/$label/tlc.out"
}
states() { sed -nE 's/^[0-9,]+ states generated, ([0-9,]+) distinct states found.*/\1/p' "$out/$1/tlc.out" | tail -1; }
steps() {
  sed -nE 's/^State [0-9]+: <([A-Za-z0-9_]+).*/\1/p' "$out/$1/tlc.out" | grep -vx Initial |
    awk '{ printf "%s%s", (NR > 1 ? " → " : ""), $0 }' || true
}

checked=()
for config in "${configs[@]}"; do
  name=$(basename "$config" .cfg)
  known=
  case "$name" in known-*) known=1 ;; *) checked+=("$config") ;; esac
  grep -qE '^[[:space:]]*(INVARIANTS?|PROPERT(Y|IES))([[:space:]]|$)' "$config" ||
    { ng "$name: INVARIANT も PROPERTY も無く、何も確かめていない"; continue; }
  if run "$name" "$config"; then
    if [ -n "$known" ]; then ng "$name: 既知の不具合が出なくなった（直ったなら known- を外す）"
    else ok "$name: 守られている（$(states "$name") 状態）"; fi
  elif [ -n "$known" ]; then printf 'KNOWN %s: 既知の不具合（%s）\n' "$name" "$(steps "$name")"
  else ng "$name: 破れた（$(steps "$name")）"; fi
done
[ ${#checked[@]} -gt 0 ] || die 'known- のほかに .cfg が無い'

if [ "$fail" = 0 ]; then
  guards=$(sed -nE 's/^[[:space:]]*(Guard[A-Za-z0-9_]*)[[:space:]]*=[[:space:]]*TRUE[[:space:]]*$/\1/p' "${checked[@]}" | sort -u)
  [ -n "$guards" ] || ng '.cfg に「Guard… = TRUE」の行が無く、破れうる検査かが分からない'
  for guard in $guards; do
    on="^([[:space:]]*$guard[[:space:]]*=[[:space:]]*)TRUE[[:space:]]*$"
    caught=
    for config in "${checked[@]}"; do
      grep -qE "$on" "$config" || continue
      name=$(basename "$config" .cfg)
      sed -E "s/$on/\1FALSE/" "$config" >"$out/$name-without-$guard.cfg"
      run "$name-without-$guard" "$out/$name-without-$guard.cfg" || { caught=$name; break; }
    done
    if [ -n "$caught" ]; then ok "$guard を外すと破れる（$caught: $(steps "$caught-without-$guard")）"
    else ng "$guard を外しても破れない"; fi
  done

  for config in "${checked[@]}"; do cat "$out/$(basename "$config" .cfg)/tlc.out"; done |
    sed -nE 's/^<([A-Za-z0-9_]+) line [^>]*>: [0-9]+:([0-9]+)$/\1 \2/p' |
    awk '{ all[$1]; if ($2 > 0) ran[$1] } END { for (name in all) if (!(name in ran)) print name }' | sort >"$out/idle"
  while IFS= read -r action; do ng "$action は一度も動いていない"; done <"$out/idle"
fi

printf '出力: %s\n' "$out"
exit "$fail"
