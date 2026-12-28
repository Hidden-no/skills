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
optional java 'test-design が未確認になる'
optional ffprobe 'pr-media のスキルを動かす確認と、video-manual に要る'
optional ffmpeg 'video-manual が未確認になる'
if NODE_PATH="${NODE_PATH:-}:$(npm root -g)" node -e 'require.resolve("playwright")' 2>/dev/null; then printf 'ok playwright\n'; else printf 'optional playwright: video-manual が未確認になる\n'; fi

for readme in "$root"/*/README.md; do
  dir=$(dirname "$readme")
  if ls "$dir"/skills/*/SKILL.md >/dev/null 2>&1; then
    printf 'ok %s\n' "${dir#"$root"/}"
  else
    printf 'missing %s: skills/*/SKILL.md が無い\n' "${dir#"$root"/}"
    fail=1
  fi
done
features=$root/.cursor/skills/verify-skills/features
headings='## Sub-features
## How to get to it (user POV)
## Driving it with shell
## Gotchas'
for dir in "$root"/*/skills; do
  name=$(basename "$(dirname "$dir")")
  [ -f "$features/$name.md" ] || { printf 'missing features/%s.md\n' "$name"; fail=1; continue; }
  grep -qF "($name.md)" "$features/README.md" || { printf 'missing features/README.md: %s.md へのリンクが無い\n' "$name"; fail=1; }
  [ "$(grep '^## ' "$features/$name.md")" = "$headings" ] || { printf 'missing features/%s.md: ## の見出しを次の4つにして、この順に置く\n%s\n' "$name" "$headings"; fail=1; }
done

printf 'root %s\n' "$root"
exit "$fail"
