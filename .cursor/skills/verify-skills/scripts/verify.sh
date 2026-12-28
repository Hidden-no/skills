#!/usr/bin/env bash
set -euo pipefail

export DISABLE_TELEMETRY=1 DO_NOT_TRACK=1 GIT_TERMINAL_PROMPT=0
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../../../.." && pwd)
run=${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-$$}
evidence=${EVIDENCE:-$here/../evidence/$run}
sample=$(mktemp -d)
trap 'rm -rf "$sample"' EXIT
mkdir -p "$evidence"
evidence=$(cd "$evidence" && pwd)
result=pass

note() { printf '%s\n' "$*" | tee -a "$evidence/summary.txt"; }
record() {
  local name=$1 code=0
  shift
  { printf 'cwd %q\n' "$PWD"; printf '%q ' "$@"; printf '\n'; } >"$evidence/$name.command"
  "$@" >"$evidence/$name.stdout" 2>"$evidence/$name.stderr" || code=$?
  printf '%s\n' "$code" >"$evidence/$name.exit"
  if [ "$code" = 0 ]; then note "pass $name"; else note "fail $name (exit $code)"; result=fail; fi
}
skip() {
  note "skip $1: $2"
  [ "$result" = fail ] || result=incomplete
}

: >"$evidence/summary.txt"
record doctor "$here/doctor.sh"
[ "$result" = pass ] || { note "result: $result"; exit 1; }

if git -C "$root" diff --quiet origin/main -- 2>/dev/null; then source=Hidden-no/skills; else source=$root; fi
printf 'source=%s\nhead=%s\n' "$source" "$(git -C "$root" rev-parse HEAD)" >"$evidence/source.txt"
note "source $source"

cd "$sample"
record install npx --yes skills add "$source" --skill '*' -a cursor -y
installed=$sample/.agents/skills
for dir in "$root"/*/skills/*/; do
  name=$(basename "$dir")
  record "install-$name" diff -r "$dir" "$installed/$name"
done
record install-internal test ! -e "$installed/verify-skills"

for name in pr-format pr-review pr-stack pr-tree; do
  record "dogfood-$name" diff -r "$root/$name/skills/$name" "$root/.agents/skills/$name"
done
record dogfood-lock test -f "$root/skills-lock.json"

record no-comments-eslint "$root/no-comments/check-eslint.sh" "$installed/create-no-comments-lint"
if command -v swiftlint >/dev/null 2>&1; then
  record no-comments-swift "$root/no-comments/check-swift.sh" "$installed/create-no-comments-lint"
else
  skip no-comments-swift 'swiftlint が無い'
fi
record pr-format "$root/pr-format/check.sh" "$installed/pr-format"
record pr-tree "$root/pr-tree/check.sh" "$installed/pr-tree"
record pr-review "$root/pr-review/check.sh" "$installed/pr-review"
record pr-merge "$root/pr-merge/check.sh" "$installed/pr-merge"
record pr-stack "$root/pr-stack/check.sh" "$installed/pr-stack"
record pr-media "$root/pr-media/check.sh" "$installed/create-pr-media-skill"
if "${JAVA:-java}" -version >/dev/null 2>&1; then
  record test-design "$root/test-design/check.sh" "$installed/test-design"
else
  skip test-design 'java が無い'
fi
if ! command -v ffmpeg >/dev/null 2>&1; then
  skip video-manual 'ffmpeg が無い'
elif ! NODE_PATH="${NODE_PATH:-}:$(npm root -g)" node -e 'require.resolve("playwright")' 2>/dev/null; then
  skip video-manual 'playwright が無い'
else
  record video-manual "$root/video-manual/check.sh" "$installed/create-video-manual"
  record video-manual-page env SHOTS="$evidence/video-manual-page" "$root/video-manual/check-page.sh" "$installed/create-video-manual"
fi

note "result: $result"
printf 'evidence %s\n' "$evidence"
[ "$result" = pass ]
