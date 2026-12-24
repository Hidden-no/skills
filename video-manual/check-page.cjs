const assert = require('node:assert/strict');
const fs = require('node:fs'), http = require('node:http'), path = require('node:path');
const [, , playwright, template, site, shots] = process.argv;
const { chromium } = require(playwright);

const section = (id, n, title, says, group) => ({ id, title, group, file: `videos/${n}.mp4`, stills: says.map(() => `videos/${n}.jpg`), duration: 4, starts: [0, 2], high: [false, true], updated: '2026-01-02', says });
const three = [
  section('add', 0, 'メモを足す', ['「追加」を押すと、欄が開きます。', '「保存」を押します。']),
  section('edit', 1, 'メモを直す', ['直したいメモを押します。', '書き直して、閉じます。']),
  section('drop', 2, 'メモを消す', ['消したいメモを開きます。', '「削除」を押すと消えます。']),
];
const many = Array.from({ length: 30 }, (_, i) => section(`s${i}`, i % 3, `用事 ${i + 1}`, ['始めます。', '終わりです。'], `まとまり ${Math.floor(i / 6) + 1}`));
const html = (sections) => fs.readFileSync(template, 'utf8').replaceAll('{{TITLE}}', 'メモの使い方').replaceAll('{{COLOR}}', '#1f5fbf')
  .replace('{{DATA}}', () => JSON.stringify({ title: 'メモの使い方', credit: '音声: VOICEVOX:ずんだもん', movie: true, questions: ['消したメモは戻せる？'], url: 'https://example.com/manual', sections }).replaceAll('<', '\\u003c'));

const TYPES = { '.mp4': 'video/mp4', '.jpg': 'image/jpeg' };
const server = http.createServer((q, s) => {
  const { pathname } = new URL(q.url, 'http://x');
  if (pathname === '/' || pathname === '/many') { s.writeHead(200, { 'content-type': 'text/html; charset=utf-8' }); return s.end(html(pathname === '/' ? three : many)); }
  const file = path.join(site, pathname);
  if (!fs.existsSync(file)) { s.writeHead(404); return s.end(); }
  const body = fs.readFileSync(file), range = /bytes=(\d+)-(\d*)/.exec(q.headers.range || ''), type = TYPES[path.extname(file)];
  if (!range) { s.writeHead(200, { 'content-type': type, 'accept-ranges': 'bytes', 'content-length': body.length }); return s.end(body); }
  const from = Number(range[1]), to = range[2] ? Number(range[2]) : body.length - 1;
  s.writeHead(206, { 'content-type': type, 'accept-ranges': 'bytes', 'content-length': to - from + 1, 'content-range': `bytes ${from}-${to}/${body.length}` });
  s.end(body.subarray(from, to + 1));
});

let browser, base;
const errors = [];
async function open({ route = '/', width = 1360, height = 850, dark = false, before, setup } = {}) {
  const phone = width < 500;
  const context = await browser.newContext({ viewport: { width, height }, hasTouch: phone, isMobile: phone, colorScheme: dark ? 'dark' : 'light', permissions: ['clipboard-read', 'clipboard-write'] });
  const page = await context.newPage();
  page.on('pageerror', (e) => errors.push(e.message));
  if (setup) await setup(page);
  if (before) await page.addInitScript(before);
  await page.goto(base + route);
  await page.locator('.chapter').first().waitFor({ state: 'attached' });
  return page;
}
const seconds = async (page) => { const [m, s] = (await page.locator('#time').textContent()).split(' / ')[0].split(':'); return m * 60 + Number(s); };
async function until(page, what, test, ms = 9000) {
  const end = Date.now() + ms;
  for (;;) {
    if (await test()) return;
    if (Date.now() > end) throw new Error(`${what}（${await page.locator('#time').textContent()} で止まっている）`);
    await page.waitForTimeout(80);
  }
}
const button = (page) => page.locator('#play').getAttribute('aria-label');
const moves = async (page, from, what) => until(page, what, async () => (await seconds(page)) >= from);
const edge = async (page, at) => { const box = await page.locator('#seek').boundingBox(); await page.mouse.click(box.x + box.width * at / 12, box.y + box.height / 2); };
const play = async (page) => { if ((await button(page)).startsWith('再生')) await page.locator('#play').click(); };

const fail = (kind) => async (page) => {
  await page.route('**/videos/1.mp4', async (route) => {
    const fetched = route.request().resourceType() === 'fetch';
    if (kind === 'slow') { await new Promise((r) => setTimeout(r, 1500)); return route.continue().catch(() => {}); }
    if (kind === 'fetch' && fetched) return route.abort();
    if (kind === 'broken' && fetched) return route.fulfill({ status: 200, contentType: 'video/mp4', body: 'x' });
    return route.continue();
  });
};

const tests = {
  '最初から最後まで、境目で止まらずに再生できる': async () => {
    const page = await open();
    await page.locator('#player').click({ position: { x: 200, y: 150 } });
    await until(page, '最後まで進まない', async () => (await button(page)) === 'もう一度見る', 20000);
    await page.locator('#play').click();
    await until(page, '最初に戻らない', async () => (await seconds(page)) < 3 && (await button(page)).startsWith('一時停止'));
  },
  '2倍の速さでも、境目で止まらない': async () => {
    const page = await open();
    await page.locator('#gear').click();
    await page.getByRole('menuitemradio', { name: '2倍' }).click();
    await play(page);
    await until(page, '最後まで進まない', async () => (await button(page)) === 'もう一度見る', 12000);
  },
  '境目に動かして止めても、再生ボタンで続きが始まる': async () => {
    for (const at of [4, 8]) {
      const page = await open();
      await play(page);
      await moves(page, 1, '始まらない');
      await page.locator('#play').click();
      await edge(page, at + 0.02);
      await page.mouse.move(600, 300);
      await page.locator('#play').click();
      await moves(page, at + 1, `${at}秒の境目から進まない`);
    }
  },
  '境目を行き来して連打しても、再生に戻れる': async () => {
    const page = await open();
    await play(page);
    for (const n of [1, 2, 1, 0, 2, 2, 1]) await page.locator('.chapter').nth(n).click();
    for (let i = 0; i < 5; i++) await page.locator('#play').click();
    await play(page);
    const from = await seconds(page);
    await moves(page, from + 2, '連打のあと進まない');
  },
  '一時停止で止まり、時間が進まない': async () => {
    const page = await open();
    await play(page);
    await moves(page, 1, '始まらない');
    await page.locator('#play').click();
    const at = await seconds(page);
    await page.waitForTimeout(1300);
    assert.equal(await seconds(page), at);
  },
  ...Object.fromEntries([['fetch', '次の動画の先読みに失敗しても、続きを再生できる'], ['broken', '先読みした動画が壊れていても、続きを再生できる'], ['slow', '次の動画が遅くても、待ってから続く']].map(([kind, name]) => [name, async () => {
    const page = await open({ setup: fail(kind) });
    await play(page);
    await moves(page, 6, '次の項目に進まない');
  }])),
  '裏の動画の用意が終わらなくても、再生できる': async () => {
    const page = await open({ before: () => {
      const get = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'readyState').get;
      Object.defineProperty(HTMLMediaElement.prototype, 'readyState', { get() { return this === document.querySelectorAll('video')[1] ? Math.min(get.call(this), 1) : get.call(this); } });
    } });
    await play(page);
    await page.locator('.chapter').nth(1).click();
    await moves(page, 6, '次の項目に進まない');
  },
  '境目で黒いコマが出ない': async () => {
    const page = await open();
    await play(page);
    await edge(page, 3);
    const box = await page.locator('#player').boundingBox(), clip = { x: box.x + 60, y: box.y + 60, width: 120, height: 80 };
    const client = await page.context().newCDPSession(page), frames = [];
    client.on('Page.screencastFrame', (e) => { frames.push(e.data); client.send('Page.screencastFrameAck', { sessionId: e.sessionId }).catch(() => {}); });
    await client.send('Page.startScreencast', { format: 'png', maxWidth: 680, maxHeight: 425 });
    await moves(page, 5, '次の項目に進まない');
    await client.send('Page.stopScreencast');
    const dark = await page.evaluate(async ([list, clip]) => {
      let least = 255;
      for (const data of list) {
        const image = await createImageBitmap(await (await fetch(`data:image/png;base64,${data}`)).blob()), canvas = new OffscreenCanvas(clip.width, clip.height), g = canvas.getContext('2d'), k = image.width / innerWidth;
        g.drawImage(image, clip.x * k, clip.y * k, clip.width * k, clip.height * k, 0, 0, clip.width, clip.height);
        const { data: p } = g.getImageData(0, 0, clip.width, clip.height);
        let sum = 0; for (let i = 0; i < p.length; i += 4) sum += p[i] + p[i + 1] + p[i + 2];
        least = Math.min(least, sum / (p.length / 4 * 3));
      }
      return least;
    }, [frames, clip]);
    assert.ok(frames.length > 10 && dark > 20, `いちばん暗いコマ ${dark}（${frames.length} コマ）`);
  },
  '目次、文章、検索、リンクから場面に飛べる': async () => {
    const page = await open();
    await page.locator('.chapter').nth(2).click();
    await moves(page, 8, '目次から飛ばない');
    await page.getByRole('tab', { name: '文章で読む' }).click();
    await page.locator('.line').nth(3).click();
    await until(page, '文章から飛ばない', async () => (await seconds(page)) === 6);
    await page.fill('#find', '「削除」');
    await page.locator('.hit').click();
    await until(page, '検索から飛ばない', async () => (await seconds(page)) === 10);
    await page.locator('#share').click();
    await page.locator('#from').check();
    const link = await page.locator('#url').inputValue();
    assert.match(link, /#drop-2$/);
    const other = await open({ route: '/' + new URL(link).hash });
    assert.equal(await seconds(other), 10);
  },
  'キーで操作できる': async () => {
    const page = await open();
    await page.keyboard.press('l');
    assert.equal(await seconds(page), 10);
    await page.keyboard.press('ArrowLeft');
    assert.equal(await seconds(page), 5);
    await page.keyboard.press('k');
    await moves(page, 6, 'k で始まらない');
    await page.keyboard.press('k');
    await page.keyboard.press('c');
    assert.equal(await page.locator('#caption').isHidden(), true);
  },
  'スマホの幅で、はみ出さずに操作できる': async () => {
    const page = await open({ width: 390, height: 800 });
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth), 0);
    await page.touchscreen.tap(195, 180);
    await moves(page, 1, 'タップで始まらない');
    await page.screenshot({ path: path.join(shots, 'phone.png') });
  },
  '端末がダーク設定でも、明るい配色で出る': async () => {
    const page = await open({ dark: true });
    const light = await page.evaluate(() => { const c = new OffscreenCanvas(1, 1).getContext('2d'); c.fillStyle = getComputedStyle(document.body).backgroundColor; c.fillRect(0, 0, 1, 1); return Math.min(...c.getImageData(0, 0, 1, 1).data.slice(0, 3)); });
    assert.ok(light > 220, String(light));
    await page.screenshot({ path: path.join(shots, 'page.png') });
  },
  '項目が多いと、まとまりごとに開閉できる': async () => {
    const page = await open({ route: '/many' });
    assert.equal(await page.locator('details').count(), 5);
    assert.equal(await page.locator('details[open]').count(), 1);
    await page.locator('summary').nth(3).click();
    await page.getByRole('button', { name: '用事 20' }).click();
    assert.equal(await page.locator('[aria-current=true] strong').first().textContent(), '用事 20');
    await page.screenshot({ path: path.join(shots, 'many.png') });
  },
  'AI の答えに付いた時間から飛べる。答えは文字として出る': async () => {
    const page = await open({ before: () => { window.claude = { use: async (name) => (name === 'sample' ? async (input, o) => { if (input.at(-1).content === '拒む') throw { code: 'not_granted' }; const text = '「削除」で消せます[6]。<b>x</b>[99]'; o.onText({ text: text.slice(0, 11) }); return { text }; } : null) }; } });
    await page.fill('#find', '消すには？');
    await page.keyboard.press('Enter');
    await page.locator('.stamp').click();
    await until(page, '答えから飛ばない', async () => (await seconds(page)) === 10);
    assert.equal(await page.locator('.stamp').count(), 1);
    assert.equal(await page.locator('#talk p b').count(), 0);
    await page.screenshot({ path: path.join(shots, 'ask.png') });
    await page.fill('#question', '拒む');
    await page.locator('#send').click();
    await page.getByText('許可されていません').waitFor();
  },
  'AI も保存も無い置き場所では、その部品を出さない': async () => {
    const page = await open();
    assert.equal(await page.getByRole('tab', { name: 'AIに質問' }).count(), 0);
    assert.equal(await page.locator('.pen').count(), 0);
  },
  '編集できる人だけが、文の直しを保存できる': async () => {
    const store = (can) => `(() => {
      const docs = window.saved = new Map(); let tell = () => {};
      const send = () => tell({ metadata: { fromCache: false }, docs: [...docs].map(([id, d]) => ({ id, data: () => d })) });
      const doc = (p) => { const id = p.split('/')[1]; return { id, set: async (d) => { if (window.down) throw { code: 'unavailable' }; docs.set(id, d); send(); }, delete: async () => { docs.delete(id); send(); } }; };
      const db = { doc, collection: () => ({ onSnapshot: (next) => { tell = next; setTimeout(send); return () => {}; } }) };
      window.claude = { use: async (name) => ({ user: { canEdit: async () => ${can} }, db })[name] || null };
    })()`;
    const viewer = await open({ before: store(false) });
    await viewer.getByRole('tab', { name: '文章で読む' }).click();
    assert.equal(await viewer.locator('.pen').count(), 0);
    const page = await open({ before: store(true) });
    await page.getByRole('tab', { name: '文章で読む' }).click();
    await page.getByRole('button', { name: '話す文「「保存」を押します。」を直す' }).click();
    await page.fill('#to', '「保存」を押すと、終わりです。');
    await page.evaluate(() => { window.down = true; });
    await page.locator('#save').click();
    await page.getByText('保存できませんでした').waitFor();
    assert.equal(await page.locator('#to').inputValue(), '「保存」を押すと、終わりです。');
    await page.evaluate(() => { window.down = false; });
    await page.locator('#save').click();
    await page.getByText('直しが 1 件あります').waitFor();
    const [saved] = await page.evaluate(() => [...window.saved.values()]);
    assert.deepEqual([saved.section, saved.from, saved.to], ['add', '「保存」を押します。', '「保存」を押すと、終わりです。']);
    assert.equal(await page.locator('#caption').textContent(), '「追加」を押すと、欄が開きます。');
    await page.screenshot({ path: path.join(shots, 'edit.png') });
  },
};

server.listen(0, async () => {
  base = `http://127.0.0.1:${server.address().port}`;
  browser = await chromium.launch();
  let bad = 0;
  for (const [name, test] of Object.entries(tests)) {
    errors.length = 0;
    try { await test(); assert.deepEqual(errors, []); console.log(`ok ${name}`); } catch (error) { bad++; console.log(`ng ${name}: ${error.message.split('\n')[0]}`); }
    for (const context of browser.contexts()) await context.close();
  }
  await browser.close();
  server.close();
  process.exitCode = bad ? 1 : 0;
});
