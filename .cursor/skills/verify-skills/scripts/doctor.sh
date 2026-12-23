#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
fail=0

has() { command -v "$1" >/dev/null 2>&1; }
need() {
  if has "$1"; then printf 'ok %s %s\n' "$1" "$(command -v "$1")"; else printf 'missing %s: %s\n' "$1" "$2"; fail=1; fi
}
optional() {
  if has "$1"; then printf 'ok %s %s\n' "$1" "$(command -v "$1")"; else printf 'optional %s: %s\n' "$1" "$2"; fi
}

need git '全部に要る'
need node '導入と no-comments に要る'
need npx '導入に要る'
optional swiftlint 'no-comments の Swift が未確認になる'
optional swift 'Linux では swiftlint が SourceKit を読むのに要る'
optional python3 'no-comments のスキルを動かす確認に要る'
optional ffprobe 'pr-media のスキルを動かす確認に要る'
optional ffmpeg 'pr-media のスキルを動かす確認に要る'

for readme in "$root"/*/README.md; do
  dir=$(dirname "$readme")
  [ "$dir" != "$root/evals" ] || continue
  if ls "$dir"/skills/*/SKILL.md >/dev/null 2>&1; then
    printf 'ok %s\n' "${dir#"$root"/}"
  else
    printf 'missing %s: skills/*/SKILL.md が無い\n' "${dir#"$root"/}"
    fail=1
  fi
done
for dir in "$root"/*/skills; do
  name=$(basename "$(dirname "$dir")")
  [ -f "$root/.cursor/skills/verify-skills/features/$name.md" ] || { printf 'missing features/%s.md\n' "$name"; fail=1; }
done

printf 'root %s\n' "$root"
exit "$fail"
