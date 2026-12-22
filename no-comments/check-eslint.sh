#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
skill=$(cd "${1:-$here/skills/create-no-comments-lint}" && pwd)
message='コメントは禁止です。回避策を説明したくなったら、まず症状を再現して根本原因を直してください。'
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ng() { printf 'ng %s\n%s\n' "$1" "${out:-}" >&2; exit 1; }
lint() { out=$(npx --no-install eslint "$@" 2>&1); }
rejects() { if lint "$2"; then ng "$1: 通った"; fi; [[ $out == *"$message"* ]] || ng "$1: エラー文が無い"; printf 'ok %s\n' "$1"; }
accepts() { lint "${@:2}" || ng "$1: 落ちた"; printf 'ok %s\n' "$1"; }

for version in 9 10; do
  mkdir "$work/$version"
  cd "$work/$version"
  printf '{"private":true}\n' >package.json
  npm install --silent --no-audit --no-fund "eslint@$version"
  cp "$skill/no-comments.mjs" .
  printf '%s\n' 'import noComments from "./no-comments.mjs";' 'export default [noComments.configs.recommended];' >eslint.config.mjs
  printf '%s\n' '// 残った' 'const value = 1;' '/* 残った */' >commented.js
  printf '%s\n' '/* eslint-disable */' '// 残った' 'const value = 1;' >disabled.js
  printf '%s\n' 'const text = "// コメント";' 'const block = "/* も */";' >clean.js
  rejects "ESLint $version はコメントを落とす" commented.js
  rejects "ESLint $version は eslint-disable で止まらない" disabled.js
  accepts "ESLint $version は文字列を通す" clean.js
  accepts "ESLint $version の --fix が通る" --fix commented.js
  [ "$(cat commented.js)" = 'const value = 1;' ] || ng "ESLint $version の --fix の結果"
done
