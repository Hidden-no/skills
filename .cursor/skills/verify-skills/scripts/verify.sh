#!/bin/bash
set -euo pipefail

export DISABLE_TELEMETRY=1
export DO_NOT_TRACK=1
export GIT_TERMINAL_PROMPT=0

SOURCE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$SOURCE_DIR/../../../.." && pwd)
RUN_ID=${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-$$}
EVIDENCE=${EVIDENCE:-$ROOT/.cursor/skills/verify-skills/evidence/$RUN_ID}
SAMPLE=${SAMPLE:-/tmp/verify-skills-$RUN_ID}
MESSAGE='コメントは禁止です。回避策を説明したくなったら、まず症状を再現して根本原因を直してください。'
SKILL_SOURCE='Hidden-no/skills'

fail=0

cleanup() {
  if [ -n "${SAMPLE:-}" ] && [ -d "$SAMPLE" ]; then
    rm -rf "$SAMPLE"
  fi
}
trap cleanup EXIT

mkdir -p "$EVIDENCE"
: >"$EVIDENCE/summary.txt"

note() {
  printf '%s\n' "$*" | tee -a "$EVIDENCE/summary.txt"
}

mark_pass() {
  note "PASS $*"
}

mark_fail() {
  note "FAIL $*"
  fail=1
}

record() {
  local name=$1
  shift
  {
    printf 'cwd %q\n' "$PWD"
    printf '%q ' "$@"
    printf '\n'
  } >"$EVIDENCE/$name.command"
  set +e
  "$@" >"$EVIDENCE/$name.stdout" 2>"$EVIDENCE/$name.stderr"
  local status=$?
  set -e
  printf '%s\n' "$status" >"$EVIDENCE/$name.exit"
}

exit_of() {
  tr -d '[:space:]' <"$EVIDENCE/$1.exit"
}

outputs_have_message() {
  cat "$EVIDENCE/$1.stdout" "$EVIDENCE/$1.stderr" | grep -F -q -- "$MESSAGE"
}

require_exit() {
  local name=$1
  local expected=$2
  local code
  code=$(exit_of "$name")
  if [ "$code" = "$expected" ]; then
    mark_pass "$name exit $code"
  else
    mark_fail "$name exit $code expected $expected"
  fi
}

require_forbidden() {
  local name=$1
  local code
  code=$(exit_of "$name")
  if [ "$code" = 0 ]; then
    mark_fail "$name exit 0"
  else
    mark_pass "$name exit $code"
  fi
  if outputs_have_message "$name"; then
    mark_pass "$name message"
  else
    mark_fail "$name message missing"
  fi
}

require_clean() {
  local name=$1
  local code
  code=$(exit_of "$name")
  if [ "$code" = 0 ]; then
    mark_pass "$name exit 0"
  else
    mark_fail "$name exit $code"
  fi
  if outputs_have_message "$name"; then
    mark_fail "$name message present"
  else
    mark_pass "$name no message"
  fi
}

write_js_package() {
  local name=$1
  cat >package.json <<EOF
{
  "name": "$name",
  "private": true
}
EOF
  cp package.json "$EVIDENCE/$name-package.json"
  cat >eslint.config.mjs <<'EOF'
import noComments from "./tools/eslint/no-comments.mjs";

export default [noComments.configs.recommended];
EOF
  mkdir -p src tools/eslint
  cp "$LINT_SKILL/no-comments.mjs" tools/eslint/no-comments.mjs
  cat >src/commented.js <<'EOF'
// 残った
const value = 1;
/* 残った */
EOF
  cp src/commented.js src/fixed.js
  cat >src/disabled.js <<'EOF'
/* eslint-disable */
// 残った
const value = 1;
EOF
  cat >src/clean.js <<'EOF'
const value = 1;
const text = "// コメント";
const block = "/* も */";
EOF
  cp eslint.config.mjs "$EVIDENCE/$name-eslint.config.mjs"
  cp src/commented.js "$EVIDENCE/$name-commented.js"
  cp src/disabled.js "$EVIDENCE/$name-disabled.js"
  cp src/clean.js "$EVIDENCE/$name-clean.js"
}

require_fixed() {
  local name=$1
  require_clean "$name"
  if [ "$(cat "$EVIDENCE/$name.js")" = 'const value = 1;' ]; then
    mark_pass "$name content"
  else
    mark_fail "$name content"
  fi
}

write_swift_sources() {
  cat >Forbidden.swift <<'EOF'
// 残った
let value = 1
EOF
  cat >Clean.swift <<'EOF'
let value = 1
let url = "https://example.com/a"

func greet(name: String) -> String {
    return name
}
EOF
}

record doctor "$SOURCE_DIR/doctor.sh"
require_exit doctor 0
if [ "$(exit_of doctor)" != 0 ]; then
  note "result: fail"
  printf 'evidence %s\n' "$EVIDENCE"
  exit 1
fi

if git -C "$ROOT" diff --quiet origin/main -- no-comments pr-why pr-media pr-format; then
  SOURCE=readme
else
  SOURCE=checkout
fi
{
  printf 'source=%s\n' "$SOURCE"
  printf 'head=%s\n' "$(git -C "$ROOT" rev-parse HEAD)"
  git -C "$ROOT" diff --stat origin/main -- no-comments pr-why pr-media pr-format || true
} >"$EVIDENCE/source.txt"
note "source $SOURCE"

mkdir -p "$SAMPLE/no-comments-skills" "$SAMPLE/no-comments-eslint9" "$SAMPLE/no-comments-eslint10" "$SAMPLE/swift" "$SAMPLE/pr-why" "$SAMPLE/pr-media" "$SAMPLE/pr-format"

pushd "$SAMPLE/no-comments-skills" >/dev/null
if [ "$SOURCE" = readme ]; then
  record no-comments-skills npx --yes skills add "$SKILL_SOURCE" --skill create-no-comments-lint --skill maintain-no-comments-lint -a cursor -y
else
  record no-comments-skills npx --yes skills add "$ROOT" --skill create-no-comments-lint --skill maintain-no-comments-lint -a cursor -y
fi
popd >/dev/null
LINT_SKILL=$SAMPLE/no-comments-skills/.agents/skills/create-no-comments-lint
require_exit no-comments-skills 0
if [ -f "$SAMPLE/no-comments-skills/.agents/skills/maintain-no-comments-lint/SKILL.md" ]; then
  mark_pass "no-comments maintain installed"
else
  mark_fail "no-comments maintain installed"
fi

for version in 9 10; do
  name=no-comments-eslint$version
  pushd "$SAMPLE/$name" >/dev/null
  write_js_package "$name"
  record "$name-add" pnpm add -D "eslint@$version"
  record "$name-forbidden" pnpm exec eslint src/commented.js
  record "$name-disabled" pnpm exec eslint src/disabled.js
  record "$name-clean" pnpm exec eslint src/clean.js
  record "$name-fixed" pnpm exec eslint --fix src/fixed.js
  cp src/fixed.js "$EVIDENCE/$name-fixed.js"
  popd >/dev/null
  require_exit "$name-add" 0
  require_forbidden "$name-forbidden"
  require_forbidden "$name-disabled"
  require_clean "$name-clean"
  require_fixed "$name-fixed"
done

pushd "$SAMPLE/swift" >/dev/null
write_swift_sources
cp "$LINT_SKILL/swiftlint.yml" .swiftlint.yml
cp .swiftlint.yml "$EVIDENCE/swift.swiftlint.yml"
cp Forbidden.swift "$EVIDENCE/swift-Forbidden.swift"
cp Clean.swift "$EVIDENCE/swift-Clean.swift"
record swift-forbidden swiftlint lint --config .swiftlint.yml Forbidden.swift --no-cache
record swift-clean swiftlint lint --config .swiftlint.yml Clean.swift --no-cache
record swift-check "$ROOT/no-comments/check-swift.sh" "$LINT_SKILL"
popd >/dev/null
require_forbidden swift-forbidden
require_clean swift-clean
require_exit swift-check 0

pushd "$SAMPLE/pr-why" >/dev/null
record pr-why-init git init -b main
record pr-why-config-email git config user.email verify@example.invalid
record pr-why-config-name git config user.name verify
record pr-why-config-sign git config commit.gpgsign false
printf 'seed\n' >README.md
record pr-why-seed git add README.md
record pr-why-seed-commit git commit -m init
record pr-why-branch-old git checkout -b old-decision
printf 'keep this decision\n' >decision.txt
record pr-why-add-decision git add decision.txt
record pr-why-old-commit env GIT_AUTHOR_DATE=2020-01-15T00:00:00Z GIT_COMMITTER_DATE=2020-01-15T00:00:00Z git commit -m "record the old decision"
record pr-why-checkout-main git checkout main
record pr-why-merge git merge --no-ff old-decision -m "Merge pull request #7 from example/old-decision"
record pr-why-origin git update-ref refs/remotes/origin/main HEAD
record pr-why-old-date git log -1 --format=%cI old-decision
record pr-why-branch-add git checkout -b add-only
printf 'added only\n' >>decision.txt
record pr-why-stage-add git add decision.txt
record pr-why-commit-add git commit -m "add a line"
record pr-why-back-main git checkout main
record pr-why-branch-rewrite git checkout -b rewrite
printf 'replaced the decision\n' >decision.txt
record pr-why-stage-rewrite git add decision.txt
record pr-why-commit-rewrite git commit -m "change the old decision"
record pr-why-back-main-2 git checkout main
if [ "$SOURCE" = readme ]; then
  record pr-why-skills npx --yes skills add "$SKILL_SOURCE" --skill pr-why -a cursor -y
else
  record pr-why-skills npx --yes skills add "$ROOT" --skill pr-why -a cursor -y
fi
cp "$ROOT/pr-why/pr-why.md" AGENTS.md
cp AGENTS.md "$EVIDENCE/pr-why-AGENTS.md"
record pr-why-graph git log --oneline --graph --all
record pr-why-use-add git checkout add-only
record pr-why-add-only .agents/skills/pr-why/related-prs.sh origin/main
record pr-why-use-rewrite git checkout rewrite
record pr-why-rewrite .agents/skills/pr-why/related-prs.sh origin/main
mkdir -p sub
pushd sub >/dev/null
record pr-why-subdir ../.agents/skills/pr-why/related-prs.sh origin/main
popd >/dev/null
record pr-why-checkout-main-3 git checkout main
printf 'one\ntwo\nthree\nkeep this decision\n' >decision.txt
record pr-why-stage-ahead git add decision.txt
record pr-why-commit-ahead git commit -m "docs: add lines above (#8)"
record pr-why-origin-ahead git update-ref refs/remotes/origin/main HEAD
record pr-why-use-rewrite-2 git checkout rewrite
record pr-why-base-ahead .agents/skills/pr-why/related-prs.sh origin/main
popd >/dev/null

require_exit pr-why-skills 0
require_exit pr-why-add-only 0
require_exit pr-why-rewrite 0
require_exit pr-why-base-ahead 0
require_exit pr-why-subdir 0
require_exit pr-why-old-commit 0
if [ -x "$SAMPLE/pr-why/.agents/skills/pr-why/related-prs.sh" ]; then
  mark_pass "pr-why script installed"
else
  mark_fail "pr-why script installed"
fi
if cmp -s "$ROOT/pr-why/pr-why.md" "$SAMPLE/pr-why/AGENTS.md"; then
  mark_pass "pr-why AGENTS.md"
else
  mark_fail "pr-why AGENTS.md"
fi
if [ ! -s "$EVIDENCE/pr-why-add-only.stdout" ] && [ ! -s "$EVIDENCE/pr-why-add-only.stderr" ]; then
  mark_pass "pr-why add-only empty"
else
  mark_fail "pr-why add-only empty"
fi
if grep -F -q 'Merge pull request #7 from example/old-decision' "$EVIDENCE/pr-why-rewrite.stdout"; then
  mark_pass "pr-why rewrite prints #7"
else
  mark_fail "pr-why rewrite prints #7"
fi
if cmp -s "$EVIDENCE/pr-why-rewrite.stdout" "$EVIDENCE/pr-why-subdir.stdout"; then
  mark_pass "pr-why subdir prints the same PR"
else
  mark_fail "pr-why subdir prints the same PR"
fi
if cmp -s "$EVIDENCE/pr-why-rewrite.stdout" "$EVIDENCE/pr-why-base-ahead.stdout"; then
  mark_pass "pr-why base ahead prints the same PR"
else
  mark_fail "pr-why base ahead prints the same PR"
fi
if grep -F -q '2020-01-15' "$EVIDENCE/pr-why-old-date.stdout"; then
  mark_pass "pr-why old decision date"
else
  mark_fail "pr-why old decision date"
fi

pushd "$SAMPLE/pr-media" >/dev/null
if [ "$SOURCE" = readme ]; then
  record pr-media-skills npx --yes skills add "$SKILL_SOURCE" --skill create-pr-media-skill --skill maintain-pr-media-skill -a cursor -y
else
  record pr-media-skills npx --yes skills add "$ROOT" --skill create-pr-media-skill --skill maintain-pr-media-skill -a cursor -y
fi
record pr-media-check "$ROOT/pr-media/check.sh" .agents/skills/create-pr-media-skill
popd >/dev/null

require_exit pr-media-skills 0
require_exit pr-media-check 0
if [ -f "$SAMPLE/pr-media/.agents/skills/maintain-pr-media-skill/SKILL.md" ]; then
  mark_pass "pr-media maintain installed"
else
  mark_fail "pr-media maintain installed"
fi

pushd "$SAMPLE/pr-format" >/dev/null
if [ "$SOURCE" = readme ]; then
  record pr-format-skills npx --yes skills add "$SKILL_SOURCE" --skill pr-format -a cursor -y
else
  record pr-format-skills npx --yes skills add "$ROOT" --skill pr-format -a cursor -y
fi
record pr-format-check "$ROOT/pr-format/check.sh" .agents/skills/pr-format
popd >/dev/null

require_exit pr-format-skills 0
require_exit pr-format-check 0

plugin_result() {
  local id=$1
  local pattern=$2
  if grep -E -q "$pattern" "$EVIDENCE/summary.txt"; then
    printf '%s: fail\n' "$id"
  else
    printf '%s: pass\n' "$id"
  fi
}

{
  plugin_result no-comments '^FAIL (no-comments|swift)'
  plugin_result pr-why '^FAIL pr-why'
  plugin_result pr-media '^FAIL pr-media'
  plugin_result pr-format '^FAIL pr-format'
} | tee -a "$EVIDENCE/summary.txt"

if [ "$fail" -eq 0 ]; then
  note "result: pass"
else
  note "result: fail"
fi

cleanup
trap - EXIT
if [ -d "$SAMPLE" ]; then
  note "FAIL cleanup sample remains"
  fail=1
fi
if [ ! -f "$EVIDENCE/summary.txt" ] || [ ! -f "$EVIDENCE/no-comments-eslint10-forbidden.exit" ] || [ ! -f "$EVIDENCE/swift-forbidden.exit" ] || [ ! -f "$EVIDENCE/pr-why-rewrite.exit" ] || [ ! -f "$EVIDENCE/pr-media-check.exit" ] || [ ! -f "$EVIDENCE/pr-format-check.exit" ]; then
  printf 'FAIL evidence missing after cleanup\n' | tee -a "$EVIDENCE/summary.txt"
  fail=1
fi

printf 'evidence %s\n' "$EVIDENCE"
exit "$fail"
