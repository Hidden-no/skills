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
coverage() { out=$(node no-comments-coverage.mjs 2>&1); }
covered() { coverage || ng "$1: 落ちた"; printf 'ok %s\n' "$1"; }
uncovered() { if coverage; then ng "$1: 通った"; fi; [[ $out == *"  $2"* ]] || ng "$1: ファイル名が無い"; printf 'ok %s\n' "$1"; }
leaks() { printf '%s\n' "${3:-}" >"$2"; uncovered "$1" "$2"; rm "$2"; }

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

  cp "$skill/no-comments-coverage.mjs" .
  printf '%s\n' '{"eslint":["."],"others":{"tools/**/*.py":"python3 lint.py"},"excluded":{"vendor/**":"外から持ってきた"}}' >no-comments-coverage.json
  printf 'node_modules/\n' >.gitignore
  git init -q
  mkdir -p tools vendor assets packages/new
  touch tools/a.py vendor/a.go assets/logo.svg README.md data.json LICENSE
  printf 'export const a = 1;\n' >packages/new/index.js
  covered "ESLint $version で、対象と、外した範囲と、ソースでないものは通る"
  leaks "ESLint $version で、新しい言語が落ちる" main.go
  leaks "ESLint $version で、設定の無い TypeScript が落ちる" src.ts
  leaks "ESLint $version で、対象の外の Python が落ちる" 'packages/new/日本 語.py'
  leaks "ESLint $version で、拡張子の無いスクリプトが落ちる" run '#!/bin/sh'
  printf '%s\n' 'import noComments from "./no-comments.mjs";' 'export default [{ ignores: ["packages/**"] }, noComments.configs.recommended];' >eslint.config.mjs
  uncovered "ESLint $version で、ignores で外れたパッケージが落ちる" packages/new/index.js
  printf '%s\n' 'import noComments from "../../no-comments.mjs";' 'export default [noComments.configs.recommended];' >packages/new/eslint.config.mjs
  uncovered "ESLint $version で、ルールがあっても ESLint が見ないパッケージが落ちる" packages/new/index.js
  rm packages/new/eslint.config.mjs
  printf '%s\n' 'import noComments from "./no-comments.mjs";' 'export default [noComments.configs.recommended, { files: ["packages/**"], linterOptions: { noInlineConfig: false } }];' >eslint.config.mjs
  uncovered "ESLint $version で、eslint-disable が効くパッケージが落ちる" packages/new/index.js
  printf '%s\n' 'import noComments from "./no-comments.mjs";' 'export default [noComments.configs.recommended];' >eslint.config.mjs
  printf '{"eslint":["packages/old"],"excluded":{"*":"ルートの設定","tools/**":"x","vendor/**":"x"}}\n' >no-comments-coverage.json
  mkdir packages/old
  uncovered "ESLint $version で、ESLint を実行していないパッケージが落ちる" packages/new/index.js
done
