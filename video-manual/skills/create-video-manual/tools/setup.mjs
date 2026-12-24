import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

export const HOME = process.env.VIDEO_MANUAL_VOICE || path.join(os.homedir(), '.cache/video-manual-voice');
const CORE = 'https://github.com/VOICEVOX/voicevox_core/releases/download/0.16.4/voicevox_core-0.16.4-cp310-abi3-';
const RUNTIME = 'https://github.com/VOICEVOX/onnxruntime-builder/releases/download/voicevox_onnxruntime-1.17.3/voicevox_onnxruntime-';
const DICTIONARY = ['https://github.com/r9y9/open_jtalk/releases/download/v1.11.1/open_jtalk_dic_utf_8-1.11.tar.gz', 'fe6ba0e43542cef98339abdffd903e062008ea170b04e7e2a35da805902f382a'];
const FILES = {
  'linux-x64': [[CORE + 'manylinux_2_34_x86_64.whl', 'a9fdcffa2de4e365c1e0eda20d723ac87f66770d41c21299ca0e15b8267bd09d'], [RUNTIME + 'linux-x64-1.17.3.tgz', '72b5287fdd48dc833a9929f6e9e3826e793b54ce1202181be93f63823a222f58']],
  'linux-arm64': [[CORE + 'manylinux_2_34_aarch64.whl', '1c84bf510488e278bbee6f18f7a5e1d6a62bf122ec33e2b6ba586fd76213a165'], [RUNTIME + 'linux-arm64-1.17.3.tgz', '276eedc007b694324f59bc35c2cf9041724eb786608437a649f096edea3943a9']],
  'darwin-arm64': [[CORE + 'macosx_11_0_arm64.whl', 'fa369bdd35214c166fcc6cf93ac5f6d3e88f568e72a7245e97b93fdbac7a5331'], [RUNTIME + 'osx-arm64-1.17.3.tgz', '96d7ea1928a0a15485492d37621387df50f40a792e2a6817d4df73ecd18571f2']],
  'darwin-x64': [[CORE + 'macosx_10_12_x86_64.whl', '8cac0c052fb24ee030608e09a7e9ba0a0a07afd9b3e8b8d62dc54b600999a330'], [RUNTIME + 'osx-x86_64-1.17.3.tgz', '59edc860252dbb7f64cc2eb72bd4b2904a6df7c35f33dc8082435b9f15a505df']],
};

export const python = path.join(HOME, 'venv/bin/python');
export const model = (name) => path.join(HOME, 'vvms', name + '.vvm');

const stop = (message) => { console.error(message); process.exit(1); };
const works = (cmd, args) => spawnSync(cmd, args, { stdio: 'ignore' }).status === 0;
const run = (cmd, args) => { if (spawnSync(cmd, args, { stdio: ['ignore', 'ignore', 'inherit'] }).status !== 0) stop(`失敗した: ${cmd} ${args.join(' ')}`); };

async function download(url, target, hash) {
  if (fs.existsSync(target)) return;
  console.log('取得: ' + url);
  const response = await fetch(url);
  if (!response.ok) throw new Error(`${response.status} ${url}`);
  const body = Buffer.from(await response.arrayBuffer());
  if (hash && crypto.createHash('sha256').update(body).digest('hex') !== hash) throw new Error('中身が決めたものと違う: ' + url);
  fs.mkdirSync(path.dirname(target), { recursive: true });
  fs.writeFileSync(target + '.part', body);
  fs.renameSync(target + '.part', target);
}

async function setup() {
  const conf = JSON.parse(fs.readFileSync(fileURLToPath(new URL('../manual.json', import.meta.url)), 'utf8'));
  for (const tool of ['ffmpeg', 'ffprobe']) if (!works(tool, ['-version'])) stop(`${tool} が無い`);
  const files = FILES[`${process.platform}-${process.arch}`] || stop(`${process.platform}-${process.arch} では音声を作れない。macOS か Linux を使う`);
  const [wheel, runtime] = files;
  const local = (url) => path.join(HOME, 'download', path.basename(url));
  for (const [url, hash] of [wheel, runtime, DICTIONARY]) await download(url, local(url), hash);
  await download(`https://github.com/VOICEVOX/voicevox_vvm/releases/download/0.16.3/${conf.voice.model}.vvm`, model(conf.voice.model));
  for (const [folder, url] of [['runtime', runtime[0]], ['dictionary', DICTIONARY[0]]]) {
    const target = path.join(HOME, folder);
    if (fs.existsSync(target)) continue;
    fs.rmSync(target + '.part', { recursive: true, force: true });
    fs.mkdirSync(target + '.part');
    run('tar', ['xzf', local(url), '-C', target + '.part', '--strip-components=1']);
    fs.renameSync(target + '.part', target);
  }
  if (!works(python, ['-c', 'import voicevox_core'])) {
    const venv = path.join(HOME, 'venv');
    fs.rmSync(venv, { recursive: true, force: true });
    const base = ['python3', 'python3.14', 'python3.13', 'python3.12', 'python3.11', 'python3.10']
      .find((name) => works(name, ['-c', 'import sys, venv, ensurepip; sys.exit(sys.version_info < (3, 10))']));
    if (base) {
      run(base, ['-m', 'venv', venv]);
      run(python, ['-m', 'pip', 'install', '-q', local(wheel[0])]);
    } else if (works('uv', ['--version'])) {
      run('uv', ['venv', '-q', '--python', '3.12', venv]);
      run('uv', ['pip', 'install', '-q', '--python', python, local(wheel[0])]);
    } else stop('Python 3.10 以上か uv が要る');
  }
  console.log('音声の用意ができた: ' + HOME);
}

if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) await setup();
