#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
skill=$(cd "${1:-$here/skills/pr-merge}" && pwd)
exec node "$here/check.mjs" "$skill/pr-merge.mjs"
