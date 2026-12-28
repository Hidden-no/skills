#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
exec "$here/skills/pr-stack/check.sh" "${1:-$here/skills/pr-stack}"
