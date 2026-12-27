import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { run } from './record.mjs';

const CARD_S = 2.2, END_S = 3;
const VIDEO = { x: 128, y: 28, w: 1664, h: 936 };
const STYLE = `*{box-sizing:border-box;margin:0}html{background:transparent}
body{width:1920px;height:1080px;color:#fff;font-family:"Hiragino Sans","Noto Sans CJK JP","Noto Sans JP",sans-serif;overflow:hidden}
.card{height:100%;background:var(--deep);display:grid;align-content:center;padding:0 180px;gap:28px}
.card p{font-size:40px;opacity:.75}.card h1{font-size:84px;line-height:1.35;text-wrap:balance}.card i{width:120px;height:12px;background:var(--color)}
.say{position:absolute;inset:0;border-style:solid;border-color:var(--deep);border-width:${VIDEO.y}px ${1920 - VIDEO.x - VIDEO.w}px ${1080 - VIDEO.y - VIDEO.h}px ${VIDEO.x}px}
.say p{position:absolute;left:0;right:0;top:${VIDEO.h}px;height:${1080 - VIDEO.y - VIDEO.h}px;display:grid;place-items:center;text-align:center;font-size:36px;line-height:1.35;font-weight:600;text-wrap:balance}`;

const escape = (text) => text.replace(/[&<]/g, (c) => ({ '&': '&amp;', '<': '&lt;' })[c]);
const VIDEO_ARGS = ['-r', '30', '-c:v', 'libx264', '-preset', 'veryfast', '-tune', 'animation', '-crf', '21', '-pix_fmt', 'yuv420p', '-video_track_timescale', '30000', '-c:a', 'aac', '-b:a', '96k', '-ar', '48000', '-ac', '1'];

export async function movie(chromium, launchOptions, data, site, work) {
  const dir = path.join(work, 'movie');
  fs.mkdirSync(dir, { recursive: true });
  const browser = await chromium.launch(launchOptions);
  const page = await browser.newPage({ viewport: { width: 1920, height: 1080 } });
  const used = new Set();
  const cached = async (name, inputs, make) => {
    const file = path.join(dir, `${crypto.createHash('sha256').update(JSON.stringify([STYLE, data.color, VIDEO_ARGS, name, inputs])).digest('hex').slice(0, 16)}.mp4`);
    used.add(path.basename(file));
    if (!fs.existsSync(file)) { await make(file + '.part.mp4'); fs.renameSync(file + '.part.mp4', file); }
    return file;
  };
  const draw = async (html, name) => {
    const file = path.join(dir, name);
    await page.setContent(`<style>:root{--color:${data.color};--deep:color-mix(in oklab,${data.color} 28%,#0d131c)}${STYLE}</style>${html}`);
    await page.evaluate(() => document.fonts.ready.then(() => true));
    await page.screenshot({ path: file, omitBackground: true });
    return file;
  };
  const card = (html, seconds) => cached('card', [html, seconds], async (file) => {
    const image = await draw(`<div class="card">${html}</div>`, 'card.png');
    run('ffmpeg', ['-v', 'error', '-y', '-loop', '1', '-framerate', '30', '-i', image, '-f', 'lavfi', '-i', 'anullsrc=r=48000:cl=mono', '-t', String(seconds), ...VIDEO_ARGS, file]);
  });

  const parts = [], chapters = [];
  let at = 0;
  for (const [n, s] of data.sections.entries()) {
    const top = `${escape(data.title)}　${n + 1} / ${data.sections.length}`;
    const title = await card(`<p>${top}</p><h1>${escape(s.title)}</h1><i></i>`, CARD_S);
    const body = await cached('section', [s.file, s.starts, s.says, s.duration], async (file) => {
      const images = [];
      for (const [i, say] of s.says.entries()) images.push(await draw(`<div class="say"><p>${escape(say)}</p></div>`, `say-${i}.png`));
      const steps = images.map((_, i) => `[v${i}][${i + 1}:v]overlay=enable='between(t,${i ? s.starts[i].toFixed(2) : 0},${(s.starts[i + 1] ?? s.duration + 1).toFixed(2)})'[v${i + 1}]`);
      run('ffmpeg', ['-v', 'error', '-y', '-i', path.join(site, s.file), ...images.flatMap((image) => ['-i', image]),
        '-filter_complex', `[0:v]scale=${VIDEO.w}:${VIDEO.h},pad=1920:1080:${VIDEO.x}:${VIDEO.y}[v0];${steps.join(';')}`, '-map', `[v${images.length}]`, '-map', '0:a', ...VIDEO_ARGS, file]);
    });
    parts.push(title, body);
    chapters.push({ title: s.title, from: at, to: at + CARD_S + s.duration });
    at += CARD_S + s.duration;
  }
  parts.push(await card(`<h1>${escape(data.title)}</h1><i></i><p>${escape(data.credit)}</p>`, END_S));
  await browser.close();
  for (const file of fs.readdirSync(dir)) if (file.endsWith('.mp4') && !used.has(file)) fs.rmSync(path.join(dir, file));

  const list = path.join(dir, 'list.txt'), meta = path.join(dir, 'meta.txt');
  fs.writeFileSync(list, parts.map((file) => `file '${path.basename(file)}'\n`).join(''));
  const plain = (text) => text.replace(/[=;#\\\n]/g, (c) => '\\' + c);
  fs.writeFileSync(meta, `;FFMETADATA1\ntitle=${plain(data.title)}\ncomment=${plain(data.credit)}\n` + chapters.map((c) => `[CHAPTER]\nTIMEBASE=1/1000\nSTART=${Math.round(c.from * 1000)}\nEND=${Math.round(c.to * 1000)}\ntitle=${plain(c.title)}\n`).join(''));
  run('ffmpeg', ['-v', 'error', '-y', '-f', 'concat', '-i', list, '-i', meta, '-map', '0', '-map_metadata', '1', '-map_chapters', '1', '-c', 'copy', '-movflags', '+faststart', path.join(site, 'movie.mp4')]);
}
