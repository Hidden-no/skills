import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { encode, record, rehearse, run } from './record.mjs';
import { movie } from './movie.mjs';
import { HOME, model, python } from './setup.mjs';

const mode = process.argv[2];
if (!['check', 'build'].includes(mode)) { console.error('使い方: build.mjs <check|build> [--all]'); process.exit(2); }
const all = process.argv.includes('--all');
const tool = (name) => fileURLToPath(new URL(name, import.meta.url));
const root = tool('..');
const shots = path.join(root, 'shots'), site = path.join(root, 'site'), work = path.join(root, '.work'), now = path.join(work, 'shots');
const read = (file, fallback) => (fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, 'utf8')) : fallback);
const write = (file, value) => fs.writeFileSync(file, JSON.stringify(value, null, 2) + '\n');
const sha = (...parts) => { const h = crypto.createHash('sha256'); for (const p of parts) h.update(p).update('\0'); return h.digest('hex').slice(0, 12); };

const conf = read(path.join(root, 'manual.json'));
const readings = read(path.join(root, 'readings.json'), []);
const state = read(path.join(root, 'state.json'), {});
const takes = read(path.join(site, 'takes.json'), {});
const machine = `${process.platform}-${process.arch}`;
if (!fs.existsSync(python) || !fs.existsSync(model(conf.voice.model))) { console.error('音声の用意が無い。先に setup.mjs を実行する'); process.exit(1); }

const luminance = (color) => [1, 3, 5].map((i) => parseInt(color.slice(i, i + 2), 16) / 255).map((x) => (x <= 0.04045 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4)).reduce((sum, x, i) => sum + x * [0.2126, 0.7152, 0.0722][i], 0);
const groups = conf.sections.filter((x) => typeof x !== 'string');
const wrong = [
  [conf.sections, ...groups.map((x) => x.sections)].some((x) => x.filter((y) => typeof y === 'string').length > 8) &&
    'sections が8つを超えて並んでいる。使う人のしたいことで、8つまでのまとまりに分ける: { "title": "整理する", "sections": ["edit", "drop"] }',
  conf.questions?.length > 3 && 'questions は3つまでにする',
  conf.color && !/^#[0-9a-f]{6}$/i.test(conf.color) && 'color は #1f5fbf の形で書く',
  /^#[0-9a-f]{6}$/i.test(conf.color) && 1.05 / (luminance(conf.color) + 0.05) < 4.5 && `color の ${conf.color} では、載せる白い文字が読めない。もっと濃くする`,
  !conf.voice.credit?.includes('VOICEVOX') && 'voice.credit が無い。声の規約で要るので「音声: VOICEVOX:ずんだもん」のように書く',
].filter(Boolean);
if (wrong.length) { for (const text of wrong) console.log(`✗ manual.json: ${text}`); process.exit(1); }
if (groups.length > 20) console.log('△ manual.json: まとまりが20を超えている。見る人か業務でマニュアルを分ける案を、ユーザーに出す');
const ignored = path.join(root, '.gitignore');
const rules = fs.existsSync(ignored) ? fs.readFileSync(ignored, 'utf8') : '';
const unlisted = ['site/', '.work/', 'node_modules/'].filter((x) => !rules.split(/\r?\n/).includes(x));
if (unlisted.length) fs.writeFileSync(ignored, rules + (rules && !rules.endsWith('\n') ? '\n' : '') + unlisted.join('\n') + '\n');

const app = await import(pathToFileURL(path.join(root, 'app.mjs')));
const list = conf.sections.flatMap((x) => (typeof x === 'string' ? [{ id: x }] : x.sections.map((id) => ({ id, group: x.title }))));
const known = (id) => list.some((x) => x.id === id);
const sections = await Promise.all(list.map(async ({ id, group }) => {
  const file = path.join(root, 'sections', id + '.mjs');
  return { ...(await import(pathToFileURL(file))).default, id, group, source: fs.readFileSync(file, 'utf8') };
}));

function differs(a, b) {
  if (!fs.existsSync(a)) return true;
  const pixels = (file) => run('ffmpeg', ['-v', 'error', '-i', file, '-f', 'rawvideo', '-pix_fmt', 'gray', '-']);
  const x = pixels(a), y = pixels(b);
  if (x.length !== y.length) return true;
  let count = 0;
  for (let i = 0; i < x.length; i++) if (Math.abs(x[i] - y[i]) > 24) count++;
  return count > 40;
}

function speak() {
  const spoken = (text) => text.replace(/(^|[、。])「/g, '$1').replaceAll('「', '、').replaceAll('」', '').replace(/(?<=[^\x00-\x7f]) +| +(?=[^\x00-\x7f])/g, '');
  const texts = sections.flatMap((s) => s.steps.map((step) => step.say));
  const job = { ...conf.voice, readings, texts: texts.map(spoken) };
  const voices = JSON.parse(run(python, [tool('voice.py'), HOME, path.join(work, 'voice')], { input: JSON.stringify(job) }));
  fs.writeFileSync(path.join(work, 'readings.txt'), voices.map((v) => `${v.text}\n  ${v.reading}`).join('\n') + '\n');
  for (const v of voices) v.ms = Math.round(Number(run('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', v.file])) * 1000);
  for (const s of sections) s.voices = voices.splice(0, s.steps.length);
}

fs.rmSync(now, { recursive: true, force: true });
for (const dir of [shots, now, path.join(site, 'videos')]) fs.mkdirSync(dir, { recursive: true });
speak();
for (const s of sections) {
  const seconds = Math.round(s.voices.reduce((sum, v) => sum + v.ms, 0) / 1000);
  if (seconds > 60) console.log(`△ ${s.id}: 文だけで${seconds}秒ある。60秒までになるように、用事を分ける`);
}

const changed = [], missing = [];
let broken = false;
for (const s of sections) {
  try { await rehearse(app, s, now); } catch (error) { broken = true; console.log(`✗ ${s.id}: ${error.message}`); continue; }
  s.key = sha(s.source, ...s.voices.map((v) => v.key));
  const old = state[s.id];
  const why = [];
  if (!old) why.push('まだ作っていない');
  else {
    if (old.key !== s.key) why.push('台本か読みが変わった');
    if (old.machine !== machine) why.push(`前と違う種類のマシン（${old.machine}）で撮ったので、画面を比べられない`);
    else {
      const steps = s.steps.map((_, i) => i + 1).filter((n) => differs(path.join(shots, `${s.id}-${n}.png`), path.join(now, `${s.id}-${n}.png`)));
      if (steps.length) why.push(`画面が変わった（手順 ${steps.join('・')}）`);
    }
  }
  if (why.length) changed.push(s);
  else if (!takes[s.id] || takes[s.id].video !== old.video || !fs.existsSync(path.join(site, 'videos', old.video))) { missing.push(s); why.push('変わりなし。手元に動画が無い'); }
  console.log(`${changed.includes(s) ? '●' : '○'} ${s.id}: ${why.join('、') || '変わりなし'}`);
}
if (broken) { console.log('操作できない手順があるので、動画は作らない。'); process.exit(1); }
if (mode === 'check') process.exit(changed.length || Object.keys(state).some((id) => !known(id)) ? 3 : 0);

const save = () => {
  write(path.join(root, 'state.json'), Object.fromEntries(Object.entries(state).sort()));
  write(path.join(site, 'takes.json'), takes);
};
const today = new Intl.DateTimeFormat('sv-SE', { timeZone: 'Asia/Tokyo' }).format(new Date());
for (const s of all ? sections : [...changed, ...missing]) {
  console.log(`撮影: ${s.id}`);
  const frames = path.join(work, 'frames-' + s.id), draft = path.join(work, s.id + '.mp4');
  let take;
  try { take = await record(app, s, s.voices, frames); } catch (error) { console.log(`✗ ${s.id}: 撮影中に止まった。${error.message}`); process.exit(1); }
  encode(s.voices, take, frames, draft);
  run('ffmpeg', ['-v', 'error', '-y', '-i', draft, '-vf', `fps=1/2,scale=640:-1,tile=4x${Math.ceil(take.duration / 8) + 1}`, '-frames:v', '1', path.join(work, s.id + '.jpg')]);
  if (all || changed.includes(s)) {
    for (const file of fs.readdirSync(shots)) if (file.replace(/-\d+\.png$/, '') === s.id) fs.rmSync(path.join(shots, file));
    const files = s.steps.map((_, i) => `${s.id}-${i + 1}.png`);
    for (const file of files) fs.copyFileSync(path.join(now, file), path.join(shots, file));
    state[s.id] = { key: s.key, video: `${s.id}.${sha(s.key, ...files.map((file) => fs.readFileSync(path.join(now, file))))}.mp4`, machine, updated: today };
  }
  takes[s.id] = { video: state[s.id].video, ...take };
  const base = path.join(site, 'videos', takes[s.id].video);
  fs.copyFileSync(draft, base);
  for (const [i] of s.steps.entries()) {
    const at = (take.starts[i + 1] ?? take.duration - 1) - 0.35;
    run('ffmpeg', ['-v', 'error', '-y', '-ss', at.toFixed(2), '-i', draft, '-frames:v', '1', '-vf', 'scale=960:-2', '-q:v', '4', `${base.slice(0, -4)}-${i + 1}.jpg`]);
  }
  fs.rmSync(frames, { recursive: true, force: true });
  save();
}

for (const id of Object.keys(state)) if (!known(id)) delete state[id];
for (const id of Object.keys(takes)) if (!known(id)) delete takes[id];
for (const file of fs.readdirSync(shots)) if (!known(file.replace(/-\d+\.png$/, ''))) fs.rmSync(path.join(shots, file));
for (const file of fs.readdirSync(path.join(site, 'videos'))) if (!Object.values(takes).some((t) => file === t.video || file.replace(/-\d+\.jpg$/, '.mp4') === t.video)) fs.rmSync(path.join(site, 'videos', file));
save();

const data = {
  title: conf.title, credit: conf.voice.credit, color: conf.color || '#1f5fbf', movie: true, description: conf.description, questions: conf.questions,
  sections: sections.map((s) => ({ id: s.id, title: s.title, group: s.group, file: 'videos/' + takes[s.id].video, stills: s.steps.map((_, i) => `videos/${takes[s.id].video.slice(0, -4)}-${i + 1}.jpg`), duration: takes[s.id].duration, starts: takes[s.id].starts, high: takes[s.id].high, updated: state[s.id].updated, says: s.steps.map((step) => step.say) })),
};
await movie(app.chromium, app.launchOptions, data, site, work);
const escape = (text) => text.replace(/[&<]/g, (c) => ({ '&': '&amp;', '<': '&lt;' })[c]);
const page = fs.readFileSync(tool('page.html'), 'utf8');
fs.writeFileSync(path.join(site, 'index.html'), page.replaceAll('{{TITLE}}', () => escape(conf.title)).replace('{{COLOR}}', () => data.color).replace('{{DATA}}', () => JSON.stringify(data).replaceAll('<', '\\u003c')));
console.log(`できた: ${path.join(site, 'index.html')}`);
