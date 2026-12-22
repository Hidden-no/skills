#!/bin/sh
set -eu

if ! command -v swiftlint >/dev/null 2>&1; then
  echo "swiftlint が PATH に無い" >&2
  exit 1
fi

message="コメントは禁止です。回避策を説明したくなったら、まず症状を再現して根本原因を直してください。"
root=$(cd "$(dirname "$0")" && pwd)
skill=$(cd "${1:-$root/skills/create-no-comments-lint}" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

run() {
  run_output=$(swiftlint lint --config "$1" "$2" --no-cache --quiet 2>&1) && run_status=0 || run_status=$?
}

expect_forbidden() {
  run "$1" "$root/fixtures/forbidden.swift"
  if [ "$run_status" -eq 0 ]; then
    echo "禁止サンプルが通った ($1)" >&2
    printf '%s\n' "$run_output" >&2
    exit 1
  fi
  if ! printf '%s\n' "$run_output" | grep -F -q "$message"; then
    echo "禁止サンプルにエラー文が無い ($1)" >&2
    printf '%s\n' "$run_output" >&2
    exit 1
  fi
}

expect_allowed() {
  run "$1" "$root/fixtures/allowed.swift"
  if printf '%s\n' "$run_output" | grep -F -q "$message"; then
    echo "許可サンプルが落ちた ($1)" >&2
    printf '%s\n' "$run_output" >&2
    exit 1
  fi
  if [ "$run_status" -ne 0 ]; then
    echo "許可サンプルの終了コードが ${run_status} ($1)" >&2
    printf '%s\n' "$run_output" >&2
    exit 1
  fi
}

expect_forbidden "$skill/swiftlint.yml"
expect_allowed "$skill/swiftlint.yml"

{
  echo "only_rules:"
  echo "  - custom_rules"
  cat "$skill/swiftlint.yml"
} > "$tmp/only.yml"

expect_forbidden "$tmp/only.yml"
expect_allowed "$tmp/only.yml"

echo "通った"
