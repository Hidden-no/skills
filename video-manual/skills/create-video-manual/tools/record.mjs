import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const OVERLAY = fs.readFileSync(new URL('./overlay.js', import.meta.url), 'utf8');
const SIZE = { width: 1280, height: 720 };
const SCALE = 2, FPS = 30, ZOOM = 1.4, PAN_S = 0.9;
const HEAD_MS = 500, GAP_MS = 450, TAIL_MS = 900, MOVE_MS = 700, SETTLE_MS = 400;

export function run(cmd, args, opts = {}) {
  const r = spawnSync(cmd, args, { maxBuffer: 1 << 28, ...opts });
  if (r.status !== 0) throw new Error(`${cmd}: ${r.error?.message || String(r.stderr).slice(-1500)}`);
  return r.stdout;
}

function hands(page, live, seen = () => {}) {
  let at = { x: SIZE.width / 2, y: SIZE.height * 0.6 };
  const evaluate = async (fn, arg) => {
    try { return await page.evaluate(fn, arg); } catch (error) {
      if (!/context was destroyed|navigation/i.test(error.message)) throw error;
      await page.waitForLoadState('domcontentloaded');
      return page.evaluate(fn, arg);
    }
  };
  const overlay = async (method, ...args) => {
    if (!live) return;
    if (!await evaluate(() => Boolean(window.manualOverlay))) {
      await evaluate(OVERLAY);
      await evaluate(({ x, y }) => window.manualOverlay.place(x, y), at);
    }
    await evaluate(([m, a]) => window.manualOverlay[m](...a), [method, args]);
  };
  const show = () => overlay('place', at.x, at.y);
  if (live) page.on('domcontentloaded', () => show().catch(() => {}));
  const wait = (ms) => (live ? page.waitForTimeout(ms) : undefined);
  const reach = async (target) => {
    if (live) {
      const visible = await target.evaluate((e) => new Promise((done) => new IntersectionObserver(([x]) => done(x.intersectionRatio > 0.99)).observe(e)));
      if (!visible) {
        await overlay('frame', null);
        await target.evaluate((e) => e.scrollIntoView({ behavior: 'smooth', block: 'center' }));
        await wait(600);
      }
    }
    await target.scrollIntoViewIfNeeded();
    const box = await target.boundingBox();
    if (!box) throw new Error('見えない要素を指している: ' + target);
    at = { x: box.x + Math.min(box.width * 0.72, 400), y: box.y + box.height * 0.7 };
    seen(box);
    await overlay('move', at.x, at.y, MOVE_MS);
    await wait(MOVE_MS + 120);
    return box;
  };
  const goTo = async (target, tries = 3) => {
    try { return await reach(target); } catch (error) {
      if (tries < 2 || !/not attached|detached/i.test(error.message)) throw error;
      return goTo(target, tries - 1);
    }
  };
  const press = async (target) => { await overlay('frame', null); await goTo(target); await overlay('click'); await wait(250); };
  return {
    overlay, show, wait,
    async click(target) { await press(target); await target.click(); },
    async point(target) { await overlay('frame', await goTo(target)); },
    async type(target, text) {
      await press(target);
      await target.click();
      const typed = live && await target.evaluate((e) => !(e instanceof HTMLInputElement) || ['text', 'search', 'email', 'password', 'tel', 'url', 'number'].includes(e.type));
      await target.fill(typed ? '' : text);
      if (typed) await target.pressSequentially(text, { delay: 75 });
    },
    async select(target, option) { await press(target); await target.selectOption(option); await wait(300); },
  };
}

async function open(app, section, live) {
  const browser = await app.chromium.launch({ ...app.launchOptions, env: { ...process.env, LANGUAGE: 'ja', ...app.launchOptions?.env }, args: [...(app.launchOptions?.args || []), `--force-device-scale-factor=${live ? SCALE : 1}`, `--window-size=${SIZE.width},${SIZE.height}`, '--hide-scrollbars'] });
  let running;
  const close = async () => { await browser.close(); await running?.stop?.(); };
  try {
    const page = await (await browser.newContext({ locale: 'ja-JP', timezoneId: 'Asia/Tokyo', ...app.contextOptions, viewport: null })).newPage();
    page.setDefaultTimeout(8000);
    running = await app.start(page);
    await section.setup?.({ page, ui: hands(page, false) });
    await page.evaluate(() => document.fonts.ready.then(() => true));
    await page.waitForTimeout(SETTLE_MS);
    return { page, close };
  } catch (error) { await close(); throw error; }
}

const firstLine = (error) => error.message.split('\n')[0];
const act = async (step, i, args) => {
  try { await step.do?.(args); } catch (error) { throw new Error(`手順${i + 1}「${step.say}」が、書いたとおりに操作できない: ${firstLine(error)}`); }
};

export async function rehearse(app, section, dir) {
  let opened;
  try { opened = await open(app, section, false); } catch (error) { throw new Error(`始める前の準備ができない: ${firstLine(error)}`); }
  const { page, close } = opened;
  const ui = hands(page, false);
  try {
    for (const [i, step] of section.steps.entries()) {
      await act(step, i, { page, ui, voiceMs: 0 });
      await page.waitForTimeout(SETTLE_MS);
      await page.screenshot({ animations: 'disabled', caret: 'hide', mask: app.ignore?.(page) || [], path: path.join(dir, `${section.id}-${i + 1}.png`) });
    }
  } finally { await close(); }
}

export async function record(app, section, voices, dir) {
  fs.rmSync(dir, { recursive: true, force: true });
  fs.mkdirSync(dir, { recursive: true });
  const { page, close } = await open(app, section, true);
  const frames = [], starts = [], boxes = [];
  const ui = hands(page, true, (box) => { if (frames.length) boxes.push({ step: starts.length - 1, at: Date.now() / 1000 - frames[0].at, box }); });
  let end;
  try {
    await ui.show();
    const cdp = await page.context().newCDPSession(page);
    cdp.on('Page.screencastFrame', (e) => {
      const file = `${String(frames.length).padStart(5, '0')}.jpg`;
      fs.writeFileSync(path.join(dir, file), Buffer.from(e.data, 'base64'));
      frames.push({ file, at: e.metadata.timestamp });
      cdp.send('Page.screencastFrameAck', { sessionId: e.sessionId }).catch(() => {});
    });
    await cdp.send('Page.startScreencast', { format: 'jpeg', quality: 90, maxWidth: SIZE.width * SCALE, maxHeight: SIZE.height * SCALE });
    while (!frames.length) await page.waitForTimeout(20);
    await page.waitForTimeout(HEAD_MS);
    for (const [i, step] of section.steps.entries()) {
      const t = Date.now();
      starts.push(t / 1000 - frames[0].at);
      if (!step.do) await ui.overlay('frame', null);
      await act(step, i, { page, ui, voiceMs: voices[i].ms });
      await page.waitForTimeout(Math.max(0, voices[i].ms - (Date.now() - t)) + GAP_MS);
    }
    await page.waitForTimeout(TAIL_MS);
    end = Date.now() / 1000 - frames[0].at;
    await cdp.send('Page.stopScreencast');
  } finally { await close(); }
  const list = frames.map((f, i) => `file '${f.file}'\nduration ${Math.max(0.001, (frames[i + 1]?.at ?? frames[0].at + end) - f.at).toFixed(4)}`);
  fs.writeFileSync(path.join(dir, 'frames.txt'), list.join('\n') + `\nfile '${frames.at(-1).file}'\n`);
  return { duration: +end.toFixed(2), starts: starts.map((s) => +s.toFixed(2)), ...framing(section.steps, starts, boxes) };
}

function framing(steps, starts, boxes) {
  const list = views(steps, starts, boxes);
  const high = steps.map((_, i) => {
    const view = list.findLast((v) => v.at < (starts[i + 1] ?? Infinity)), height = view.w * SIZE.height / SIZE.width;
    const own = boxes.filter((b) => b.step === i).map((b) => [(b.box.y - view.y) / height, (b.box.y + b.box.height - view.y) / height]);
    return own.some(([, bottom]) => bottom > 0.7) && !own.some(([top]) => top < 0.25);
  });
  return { views: list, high };
}

function views(steps, starts, boxes) {
  const { width: W, height: H } = SIZE;
  const list = [{ at: 0, x: 0, y: 0, w: W }];
  for (const [i, step] of steps.entries()) {
    const own = boxes.filter((b) => b.step === i), last = list.at(-1);
    let next = { at: own[0]?.at ?? starts[i], x: 0, y: 0, w: W };
    if (own.length && !step.wide) {
      const left = Math.min(...own.map((b) => b.box.x)), top = Math.min(...own.map((b) => b.box.y));
      const right = Math.max(...own.map((b) => b.box.x + b.box.width)), bottom = Math.max(...own.map((b) => b.box.y + b.box.height));
      const zoom = Math.min(ZOOM, 0.7 * W / (right - left), 0.6 * H / (bottom - top));
      if (zoom > 1.15) {
        const h = last.w * H / W, room = last.w * 0.08;
        if (last.w < W && left > last.x + room && right < last.x + last.w - room && top > last.y + room / 2 && bottom < last.y + h - room / 2) continue;
        const w = W / zoom;
        next = { ...next, w, x: Math.min(Math.max((left + right - w) / 2, 0), W - w), y: Math.min(Math.max((top + bottom - w * H / W) / 2, 0), H - w * H / W) };
      }
    }
    if (next.w !== last.w || next.x !== last.x || next.y !== last.y) list.push(next);
  }
  return list;
}

function camera(list) {
  const track = (pick) => list.slice(1).reduce((sum, v, i) => {
    const change = pick(v) - pick(list[i]), p = `clip((on/${FPS}-${v.at.toFixed(3)})/${PAN_S},0,1)`;
    return Math.abs(change) < 1e-6 ? sum : `${sum}+${change.toFixed(6)}*pow(${p},2)*(3-2*${p})`;
  }, pick(list[0]).toFixed(6));
  const x = track((v) => v.x / SIZE.width), y = track((v) => v.y / SIZE.height), w = track((v) => v.w / SIZE.width);
  return `zoompan=d=1:fps=${FPS}:s=1920x1080:z='1/(${w})':x='iw*(${x})':y='ih*(${y})'`;
}

export function encode(voices, { duration, starts, views: list }, dir, target) {
  const inputs = voices.flatMap((v) => ['-i', path.resolve(v.file)]);
  const delayed = voices.map((_, i) => `[${i + 1}:a]aresample=48000,adelay=${Math.round(starts[i] * 1000)}:all=1[a${i}]`);
  const mix = voices.map((_, i) => `[a${i}]`).join('') + `amix=inputs=${voices.length}:normalize=0,loudnorm=I=-17:TP=-2,aresample=48000,apad[a]`;
  run('ffmpeg', ['-v', 'error', '-y', '-f', 'concat', '-i', 'frames.txt', ...inputs, '-filter_complex', `[0:v]fps=${FPS},scale=${SIZE.width * SCALE}:${SIZE.height * SCALE},${camera(list)},format=yuv420p[v];${delayed.join(';')};${mix}`,
    '-map', '[v]', '-map', '[a]', '-t', String(duration), '-c:v', 'libx264', '-preset', 'medium', '-tune', 'animation', '-crf', '21', '-g', '60', '-c:a', 'aac', '-b:a', '96k', '-ac', '1', '-movflags', '+faststart', path.resolve(target)], { cwd: dir });
}
