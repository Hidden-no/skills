#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
skill=$(cd "${1:-$here/skills/create-video-manual}" && pwd)
playwright=$(NODE_PATH="${NODE_PATH:-}:$(npm root -g)" node -p 'require.resolve("playwright")' 2>/dev/null) || { printf 'playwright が無い: npm install -g playwright\n' >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export VIDEO_MANUAL_VOICE=$work/voice

ok() { printf 'ok %s\n' "$1"; }
ng() { printf 'ng %s\n' "$1" >&2; cat "$work/log" >&2 2>/dev/null || true; exit 1; }
run() {
  local want=$1 name=$2 code=0
  shift 2
  node video-manual/tools/build.mjs "$@" >"$work/log" 2>&1 || code=$?
  [ "$code" = "$want" ] || ng "$name (終了コード $code)"
  ok "$name"
}
says() { grep -qF "$2" "$work/log" || ng "$1"; ok "$1"; }

mkdir -p "$work/voice/venv/bin" "$work/voice/vvms" "$work/app/video-manual/sections"
: >"$work/voice/vvms/0.vvm"
cat >"$work/voice/venv/bin/python" <<'SH'
#!/usr/bin/env node
const fs = require('node:fs'), { execFileSync } = require('node:child_process'), { createHash } = require('node:crypto');
const out = process.argv[4], job = JSON.parse(fs.readFileSync(0, 'utf8'));
fs.mkdirSync(out, { recursive: true });
console.log(JSON.stringify(job.texts.map((text) => {
  const key = createHash('sha256').update(text + JSON.stringify(job.readings.filter((r) => text.includes(r.surface)))).digest('hex').slice(0, 16), file = `${out}/${key}.wav`;
  execFileSync('ffmpeg', ['-v', 'error', '-y', '-f', 'lavfi', '-i', `sine=frequency=440:duration=${text.includes('長い文') ? 61 : 1}`, file]);
  return { text, key, reading: text, file };
})));
SH
chmod +x "$work/voice/venv/bin/python"

cd "$work/app"
cp -R "$skill/tools" video-manual/tools
cat >index.html <<'HTML'
<!doctype html>
<html lang="ja"><meta charset="utf-8"><title>メモ</title>
<style>body{font:20px sans-serif;margin:40px}small{display:block}dialog{width:900px;height:500px}</style>
<h1>メモ</h1><small></small><button id="open">追加</button><ul></ul>
<dialog><input aria-label="本文"><input aria-label="日付" type="date"><button id="save">保存</button></dialog>
<script>
document.querySelector('small').textContent = Math.random();
const dialog = document.querySelector('dialog');
document.querySelector('#open').onclick = () => dialog.showModal();
document.querySelector('#save').onclick = () => {
  document.querySelector('ul').append(Object.assign(document.createElement('li'), { textContent: [...document.querySelectorAll('input')].map((e) => e.value).join(' ') }));
  dialog.close();
};
</script></html>
HTML
cat >video-manual/manual.json <<'J'
{ "title": "メモの使い方", "voice": { "model": "0", "style": 3, "speed": 1, "credit": "音声: VOICEVOX:ずんだもん" }, "sections": ["look", "add"] }
J
cat >video-manual/app.mjs <<JS
import { createRequire } from 'node:module';
export const { chromium } = createRequire(import.meta.url)('$playwright');
export async function start(page) { await page.goto('file://$work/app/index.html'); }
export const ignore = (page) => [page.locator('small')];
JS
cat >video-manual/sections/look.mjs <<'JS'
export default { title: '画面を見る', steps: [{ say: 'メモの画面です。' }] };
JS
cat >video-manual/sections/add.mjs <<'JS'
export default {
  title: 'メモを足す',
  steps: [
    { say: '「追加」を押します。', do: async ({ page, ui }) => { await ui.click(page.getByRole('button', { name: '追加' })); await page.getByRole('dialog').waitFor(); } },
    { say: '本文を書いて、保存します。', do: async ({ page, ui }) => { await ui.type(page.getByLabel('本文'), '牛乳'); await ui.type(page.getByLabel('日付'), '2030-01-10'); await ui.click(page.getByRole('button', { name: '保存' })); await page.getByText('牛乳 2030-01-10').waitFor(); } },
  ],
};
JS

manual() { node -e 'const fs = require("node:fs"), file = "video-manual/manual.json", conf = JSON.parse(fs.readFileSync(file, "utf8")); (0, eval)(process.argv[1])(conf); fs.writeFileSync(file, JSON.stringify(conf));' "$1"; }
cp video-manual/manual.json manual.json
refuses() {
  manual "$2"
  run 1 "$1" check
  says '直し方が出る' "$3"
  cp manual.json video-manual/manual.json
}
refuses 'セクションが9つ並ぶと止まる' '(c) => { c.sections = Array(9).fill("look"); }' '8つまでのまとまりに分ける'
refuses 'まとまりの中が9つでも止まる' '(c) => { c.sections = [{ title: "x", sections: Array(9).fill("look") }]; }' '8つまでのまとまりに分ける'
refuses '質問の例が4つあると止まる' '(c) => { c.questions = ["a", "b", "c", "d"]; }' 'questions は3つまで'
refuses '色の書き方が違うと止まる' '(c) => { c.color = "blue"; }' '#1f5fbf の形'
refuses '白い文字が読めない色で止まる' '(c) => { c.color = "#ffcc00"; }' '白い文字が読めない'
refuses '声のクレジットが無いと止まる' '(c) => { delete c.voice.credit; }' 'voice.credit が無い'

printf '.auth/' > video-manual/.gitignore
run 3 '動画が無ければ、作り直しが要ると分かる' check
[ "$(cat video-manual/.gitignore)" = $'.auth/\nsite/\n.work/\nnode_modules/' ] || ng '.gitignore が違う'
ok '先にある .gitignore に、作り直せるものを足す'
! grep -q '△' "$work/log" || ng '短いセクションが長いと言われた'
run 0 '動画を作れる' build
[ "$(ls video-manual/site/videos/*.mp4 | wc -l | tr -d ' ')" = 2 ] || ng '動画が2本ではない'
ok 'セクションごとに動画がある'
probe=$(ffprobe -v error -show_entries stream=codec_name,width,pix_fmt -of csv=p=0 video-manual/site/videos/add.*.mp4 | tr '\n' ' ')
[ "$probe" = 'h264,1920,yuv420p aac ' ] || ng "動画の形が違う: $probe"
ok '動画は H.264、yuv420p、1920、AAC'
run 0 '変わらなければ、作り直しは要らない' check
before=$(cksum video-manual/state.json video-manual/shots/*)

look=$(cksum video-manual/site/videos/look.*)
sed -i.bak 's/保存します。/保存を押します。/' video-manual/sections/add.mjs
run 3 '台本を変えると分かる' check
says '変えたセクションだけが対象になる' '○ look: 変わりなし'
run 0 '変えたセクションを作り直せる' build
[ "$(cksum video-manual/site/videos/look.*)" = "$look" ] || ng '変えていない動画が変わった'
ok '変えていない動画はそのまま'
mv video-manual/sections/add.mjs.bak video-manual/sections/add.mjs
run 0 '台本を戻して作り直せる' build
[ "$(cksum video-manual/state.json video-manual/shots/*)" = "$before" ] || ng '同じ内容なのに記録が変わった'
ok '同じ内容なら記録は変わらない'

sed -i.bak 's/<h1>メモ/<h1>メモ帳の一覧/' index.html
run 3 '画面が変わると分かる' check
says '変わった手順が分かる' '画面が変わった（手順 1・2）'
sed -i.bak 's/>追加</>新規</' index.html
run 1 '操作できない手順があれば止まる' check
says 'どの手順かが分かる' '手順1「「追加」を押します。」が、書いたとおりに操作できない'
sed -i.bak -e 's/>新規</>追加</' -e 's/メモ帳の一覧/メモ/' index.html

cp video-manual/sections/look.mjs look.mjs
sed -i.bak 's/メモの画面です。/長い文です。/' video-manual/sections/look.mjs && rm video-manual/sections/look.mjs.bak
run 3 '文だけで61秒あっても、作り直しが要るとだけ言う' check
says '長すぎるセクションが分かる' '△ look: 文だけで61秒ある'
cp look.mjs video-manual/sections/look.mjs

rm -rf video-manual/site video-manual/.work video-manual/.gitignore
run 0 '動画だけが無い写しでは、作り直しは要らない' check
[ "$(cat video-manual/.gitignore)" = $'site/\n.work/\nnode_modules/' ] || ng '.gitignore が違う'
ok '.gitignore が無ければ作る'
run 0 '動画だけが無い写しで、全部そろえられる' build
[ "$(cksum video-manual/state.json video-manual/shots/*)" = "$before" ] || ng '記録が変わった'
ok 'そろえても記録は変わらない'

cat >player.cjs <<'JS'
const { chromium } = require(process.argv[2]);
const assert = require('node:assert');
const http = require('node:http'), fs = require('node:fs'), path = require('node:path');
const site = path.resolve('video-manual/site');
const server = http.createServer((q, s) => {
  const file = path.join(site, q.url === '/' ? 'index.html' : q.url);
  if (!fs.existsSync(file)) { s.writeHead(404); return s.end(); }
  s.writeHead(200, { 'content-type': file.endsWith('.mp4') ? 'video/mp4' : 'text/html; charset=utf-8' });
  s.end(fs.readFileSync(file));
}).listen(0, async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  await page.goto(`http://127.0.0.1:${server.address().port}/`);
  assert.equal(await page.locator('.chapter').count(), 2);
  const label = await page.locator('.chapter time').nth(1).textContent().then((t) => t.split(' ')[0]);
  assert.match(label, /^0:0[1-9]$/);
  await page.locator('.chapter').nth(1).click();
  assert.match(await page.locator('#time').textContent(), new RegExp('^' + label));
  assert.equal(await page.locator('.chapter').nth(1).getAttribute('aria-current'), 'true');
  assert.match(await page.locator('#note').textContent(), /VOICEVOX:ずんだもん/);
  await page.fill('#find', '保存');
  assert.equal(await page.locator('.hit').count(), 1);
  await browser.close();
  server.close();
});
JS
node player.cjs "$playwright" >"$work/log" 2>&1 || ng '目次の時間を押しても飛ばない'
ok '目次の時間を押すと、そのセクションに飛ぶ'
