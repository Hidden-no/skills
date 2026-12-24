#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
skill=$(cd "${1:-$here/skills/create-video-manual}" && pwd)
playwright=$(NODE_PATH="${NODE_PATH:-}:$(npm root -g)" node -p 'require.resolve("playwright")' 2>/dev/null) || { printf 'playwright が無い: npm install -g playwright\n' >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
shots=${SHOTS:-$work/shots}
mkdir -p "$work/site/videos" "$shots"

for n in 0 1 2; do
  ffmpeg -v error -f lavfi -i "testsrc2=s=1280x720:r=30:d=4,hue=h=$((n * 120))" -f lavfi -i "sine=$((300 + n * 200)):d=4" -c:v libx264 -preset ultrafast -pix_fmt yuv420p -g 30 -c:a aac -movflags +faststart "$work/site/videos/$n.mp4"
  ffmpeg -v error -ss 1 -i "$work/site/videos/$n.mp4" -frames:v 1 -vf scale=320:-2 "$work/site/videos/$n.jpg"
done

node "$here/check-page.cjs" "$playwright" "$skill/tools/page.html" "$work/site" "$shots"
