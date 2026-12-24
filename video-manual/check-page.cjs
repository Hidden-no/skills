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
const many = Array.from({ length: 30 }, (_, i) => section(`s${i}`, i % 3, `用事 ${i + 1}`, ['始めます。', '終わりです。'], `まとまり ${Math.floor(i / 6) + 1}`)).map((s, i) => ({ ...s, stills: s.stills.map((e) => `${e}?m=${i}`) }));
const huge = Array.from({ length: 120 }, (_, i) => section(`h${i}`, i % 3, i === 99 ? '通知を止める' : `用事 ${i + 1}`, i === 70 ? ['名簿を書き出します。', '終わりです。'] : ['ここから始めます。'.repeat(14), '終わりです。'], `まとまり ${Math.floor(i / 6) + 1}`)).map((s, i) => ({ ...s, file: `${s.file}?h=${i}` }));
const long = many.map((s) => ({ ...s, duration: 200 }));
const later = [three[0], { ...three[1], file: 'videos/1.mp4?v=2' }, three[2], section('find', 0, 'メモを探す', ['言葉を入れます。', '見つかります。'])];
const PAGES = { '/': three, '/many': many, '/huge': huge, '/long': long, '/later': later, '/many-later': many.map((s, i) => (i === 29 ? { ...s, id: 'extra' } : s)) };
const html = (sections) => fs.readFileSync(template, 'utf8').replaceAll('{{TITLE}}', 'メモの使い方').replaceAll('{{COLOR}}', '#1f5fbf')
  .replace('{{DATA}}', () => JSON.stringify({ title: 'メモの使い方', credit: '音声: VOICEVOX:ずんだもん', movie: true, questions: ['消したメモは戻せる？'], sections }).replaceAll('<', '\\u003c'));

const TYPES = { '.mp4': 'video/mp4', '.jpg': 'image/jpeg' };
const server = http.createServer((q, s) => {
  const { pathname } = new URL(q.url, 'http://x');
  if (PAGES[pathname]) { s.writeHead(200, { 'content-type': 'text/html; charset=utf-8' }); return s.end(html(PAGES[pathname])); }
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
async function open({ route = '/', width = 1360, height = 850, dark = false, before, setup, again } = {}) {
  const phone = width < 500;
  const context = again?.context() || await browser.newContext({ viewport: { width, height }, hasTouch: phone, isMobile: phone, colorScheme: dark ? 'dark' : 'light', permissions: ['clipboard-read', 'clipboard-write'] });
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
  '操作バーは絵だけで、どのボタンにも名前があり、状態で変わる': async () => {
    const page = await open();
    const bare = await page.locator('.ctl button:not(#chap)').evaluateAll((all) => all.filter((b) => b.textContent.trim() || !b.getAttribute('aria-label') || !b.title || !b.querySelector('svg')).map((b) => b.id));
    assert.deepEqual(bare, []);
    assert.equal((await page.locator('#start').textContent()).trim(), '');
    await page.getByRole('button', { name: '字幕を消す' }).click();
    assert.equal(await page.locator('#caption').isHidden(), true);
    await page.getByRole('button', { name: '字幕を出す' }).click();
    await page.getByRole('button', { name: '再生の速さ（標準）' }).click();
    await page.getByRole('menuitemradio', { name: '1.5倍' }).click();
    await page.getByRole('button', { name: '再生の速さ（1.5倍）' }).waitFor();
    const before = (await page.locator('#player').boundingBox()).width;
    await page.getByRole('button', { name: '広く表示' }).click();
    assert.ok((await page.locator('#player').boundingBox()).width > before);
    await page.getByRole('button', { name: '元の幅に戻す' }).click();
    assert.equal((await page.locator('#player').boundingBox()).width, before);
  },
  '大きい画面では、触らなければ、再生中も停止中も操作バーが消え、動かすと戻る': async () => {
    const hidden = async (page, what) => until(page, `${what}に操作バーが消えない`, async () => (await page.locator('.under').evaluate((e) => getComputedStyle(e).opacity)) === '0', 5000);
    const shown = async (page, what) => until(page, `${what}に操作バーが戻らない`, async () => (await page.locator('.under').evaluate((e) => getComputedStyle(e).opacity)) === '1', 2000);
    const blocked = () => { Element.prototype.requestFullscreen = async () => { throw new Error('x'); }; };
    for (const [size, id, before] of [['全画面', '#full'], ['全画面を使えない置き場所', '#full', blocked], ['広く表示', '#wide']]) {
      const page = await open({ before });
      await page.locator('#gear').click();
      await page.getByRole('menuitemradio', { name: '0.5倍' }).click();
      await play(page);
      await page.locator(id).click();
      await hidden(page, `${size}の再生中`);
      await page.mouse.move(500, 300);
      await shown(page, `${size}でマウスを動かしたとき`);
      await page.locator('#play').click();
      assert.match(await button(page), /^再生/);
      await hidden(page, `${size}の停止中`);
      await page.keyboard.press('k');
      await shown(page, `${size}でキーを押したとき`);
      assert.match(await button(page), /^一時停止/);
      await hidden(page, `${size}でボタンのあとにキーを押した再生中`);
      await page.close();
    }
  },
  '元の大きさで止めているあいだは、操作バーが残る': async () => {
    const page = await open();
    await play(page);
    await moves(page, 1, '始まらない');
    await page.locator('#play').click();
    await page.waitForTimeout(3200);
    assert.equal(await page.locator('.under').evaluate((e) => getComputedStyle(e).opacity), '1');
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
    const drawn = (n) => page.locator('details').nth(n).locator('.thumb img').evaluateAll((all) => all.filter((e) => e.naturalWidth && e.clientWidth > 60).length);
    await until(page, '開いたまとまりに画像が出ない', async () => (await drawn(0)) === 6);
    assert.equal(await drawn(3), 0);
    await page.locator('summary').nth(3).click();
    await until(page, 'あとで開いたまとまりに画像が出ない', async () => (await drawn(3)) === 6);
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
  '項目が100を超えても、再生バー、検索、動画の保存があふれない': async () => {
    const size = () => { window.held = new Set(); const make = URL.createObjectURL, drop = URL.revokeObjectURL; URL.createObjectURL = (b) => { const u = make.call(URL, b); held.add(u); return u; }; URL.revokeObjectURL = (u) => { held.delete(u); drop.call(URL, u); }; };
    for (const width of [1360, 390]) {
      const page = await open({ route: '/huge', width, before: size });
      const bars = await page.locator('#seek i').evaluateAll((all) => all.map((e) => e.getBoundingClientRect().width));
      assert.equal(bars.length, 20);
      assert.ok(Math.min(...bars) > 6, String(Math.min(...bars)));
      await page.fill('#find', '始めます');
      assert.equal(await page.locator('.hit').count(), 40);
      await page.getByText('ほかに 79 件あります').waitFor();
      await page.fill('#find', '通知を止める');
      assert.equal(await page.locator('.hit').count(), 1);
      await page.locator('.hit').click();
      await until(page, '検索から飛ばない', async () => (await seconds(page)) >= 396);
      assert.equal(await page.locator('[aria-current=true] strong').first().textContent(), '通知を止める');
      await page.screenshot({ path: path.join(shots, `huge-${width}.png`) });
      if (width < 500) continue;
      await page.locator('details[open] .chapter').first().click();
      for (let i = 0; i < 5; i++) { await page.keyboard.press('Control+ArrowRight'); await page.waitForTimeout(500); }
      const from = await seconds(page);
      await moves(page, from + 5, '次の項目に進まない');
      assert.ok(await page.evaluate(() => held.size) <= 5, `持ったままの動画 ${await page.evaluate(() => held.size)}`);
    }
  },
  '全部で1時間を超えると、時間を「時:分:秒」で出す': async () => {
    const page = await open({ route: '/long' });
    assert.equal(await page.locator('#time').textContent(), '0:00 / 1:40:00');
  },
  '台本が長いと、AI には近い項目だけを渡し、答えから飛べる': async () => {
    const page = await open({ route: '/huge', before: () => { window.asked = []; window.claude = { use: async (name) => (name === 'sample' ? async (input) => { asked.push(input.map((m) => m.content).join('\n')); return { text: asked.length % 2 ? '100, 999' : '「通知を止める」で止まります[199]。' }; } : null) }; } });
    await page.fill('#find', '名簿はどう書き出す？');
    await page.keyboard.press('Enter');
    await page.locator('.stamp').click();
    await until(page, '答えから飛ばない', async () => (await seconds(page)) >= 396);
    const [first, second] = await page.evaluate(() => asked);
    assert.ok(first.includes('100\tまとまり 17\t通知を止める') && !first.includes('ここから始めます'));
    assert.ok(second.includes('199\t通知を止める') && second.includes('名簿を書き出します') && second.length < 3000, String(second.length));
  },
  'どのタブを開いても、ページは画面に収まり、欄の中だけがスクロールする': async () => {
    const spill = (page) => page.evaluate(() => document.documentElement.scrollHeight - innerHeight);
    for (const [route, width, height] of [['/', 1360, 850], ['/huge', 1360, 850], ['/huge', 1100, 560], ['/huge', 1920, 1000]]) {
      const page = await open({ route, width, height, before: () => { window.claude = { use: async (name) => (name === 'sample' ? async () => ({ text: '長い答えです。'.repeat(300) }) : null) }; } });
      for (const name of ['文章で読む', '目次', 'AIに質問']) {
        await page.getByRole('tab', { name }).click();
        assert.ok(await spill(page) <= 0, `${name}で ${await spill(page)}px はみ出す（${width}×${height}）`);
      }
      await page.fill('#question', '長い答え');
      await page.locator('#send').click();
      await page.getByText('長い答えです。').waitFor();
      assert.ok(await spill(page) <= 0, `答えのあとにはみ出す（${width}×${height}）`);
      assert.ok(await page.locator('#send').evaluate((e) => e.getBoundingClientRect().bottom <= innerHeight));
      await page.getByRole('tab', { name: '文章で読む' }).click();
      if (route === '/huge') assert.ok(await page.locator('#lines').evaluate((e) => e.scrollHeight > e.clientHeight));
      await page.screenshot({ path: path.join(shots, `fit-${width}x${height}.png`) });
      await page.close();
    }
    const wide = await open({ route: '/huge' });
    await wide.locator('#wide').click();
    await wide.getByRole('tab', { name: '文章で読む' }).click();
    assert.ok(await wide.locator('#lines').evaluate((e) => e.scrollHeight <= e.clientHeight), '広く表示で、スクロールが二重になる');
  },
  '文章で読む欄は、話している文を追う': async () => {
    const page = await open({ route: '/huge' });
    await page.getByRole('tab', { name: '文章で読む' }).click();
    await edge(page, 6);
    await until(page, '話している文が欄の中に見えない', async () => page.evaluate(() => { const a = document.querySelector('#lines [aria-current=true]').getBoundingClientRect(), b = document.querySelector('#lines').getBoundingClientRect(); return document.querySelector('#lines').scrollTop > 100 && a.top >= b.top && a.bottom <= b.bottom; }));
  },
  'AI に質問できない置き場所では、その部品を出さない': async () => {
    const page = await open();
    assert.equal(await page.getByRole('tab', { name: 'AIに質問' }).count(), 0);
  },
  '前に見た人にだけ、新しい項目と作り直した項目の印が付き、見終わると消える': async () => {
    const first = await open();
    await first.waitForTimeout(200);
    assert.equal(await first.locator('.new').count(), 0);
    const page = await open({ route: '/later', again: first });
    await page.locator('.new').nth(1).waitFor();
    assert.deepEqual(await page.locator('.chapter .new').allTextContents(), ['更新', 'NEW']);
    assert.equal(await page.locator('.chapter').nth(3).locator('.new').textContent(), 'NEW');
    await page.screenshot({ path: path.join(shots, 'new.png') });
    await page.locator('.chapter').nth(3).click();
    await until(page, '見終わっても消えない', async () => (await page.locator('.chapter .new').count()) === 1);
    const back = await open({ route: '/later', again: first });
    await back.locator('.new').waitFor();
    assert.deepEqual(await back.locator('.chapter .new').allTextContents(), ['更新']);
    await back.locator('#allseen').click();
    assert.equal(await back.locator('.new').count(), 0);
    assert.equal(await back.locator('#news').isHidden(), true);
  },
  '閉じたまとまりにも、新しい項目の印が付く': async () => {
    const first = await open({ route: '/many' });
    await first.waitForTimeout(200);
    const page = await open({ route: '/many-later', again: first });
    await page.locator('summary').nth(4).locator('.new').waitFor();
    assert.equal(await page.locator('summary .new').count(), 1);
    await page.screenshot({ path: path.join(shots, 'new-many.png') });
  },
  '見た記録は、書ける人なら人ごとの場所に、書けない人ならブラウザに残る': async () => {
    const shelf = (can) => `(() => {
      window.claude = { use: async (name) => ({ user: { id: async () => 'u1' }, db: { doc: (p) => ({ get: async () => ({ exists: ${can}, metadata: { fromCache: false }, data: () => ({ seen: { add: 'videos/0.mp4', edit: 'videos/1.mp4', drop: 'videos/2.mp4' } }) }), set: async (d) => { if (!${can}) throw { code: 'invalid_argument' }; window.kept = [p, d]; } }) } })[name] || null };
    })()`;
    const member = await open({ route: '/later', before: shelf(true) });
    await member.locator('.chapter .new').nth(1).waitFor();
    await member.locator('#allseen').click();
    const [where, what] = await member.evaluate(() => window.kept);
    assert.equal(where, 'data/users/u1/seen');
    assert.equal(what.seen.find, 'videos/0.mp4');
    const guest = await open({ before: shelf(false) });
    await guest.waitForTimeout(200);
    const next = await open({ route: '/later', again: guest, before: shelf(false) });
    await next.locator('.chapter .new').nth(1).waitFor();
  },
  'ブラウザに記録できなければ、印を付けない': async () => {
    const page = await open({ route: '/later', before: () => { Storage.prototype.setItem = Storage.prototype.getItem = () => { throw new Error('x'); }; } });
    await page.waitForTimeout(300);
    assert.equal(await page.locator('.new').count(), 0);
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
