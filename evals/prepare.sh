#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
[ $# -eq 3 ] || { printf '使い方: prepare.sh <課題> <版（コミット、ブランチ、作業中なら .）> <まだ無いフォルダ>\n' >&2; exit 2; }
sample=$root/.cursor/skills/verify-skills/scripts/sample.sh

[ "$2" != . ] || exec "$sample" "$1" "$3"
version=$(mktemp -d)
trap 'rm -rf "$version"' EXIT
git -C "$root" archive "$2" | tar -x -C "$version"
SKILLS_ROOT=$version "$sample" "$1" "$3"
