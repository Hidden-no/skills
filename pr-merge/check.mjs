import { spawnSync } from 'node:child_process';
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const script = process.argv[2];
const work = mkdtempSync(join(tmpdir(), 'pr-merge-'));
const world = join(work, 'world.json');
const log = join(work, 'log');
let failed = 0;

writeFileSync(join(work, 'gh'), `#!/usr/bin/env node
const fs = require('node:fs');
const world = JSON.parse(fs.readFileSync(${JSON.stringify(world)}, 'utf8'));
const args = process.argv.slice(3);
const method = args.includes('-X') ? args[args.indexOf('-X') + 1] : 'GET';
const path = args.find((arg) => arg.startsWith('repos/')).replace('repos/{owner}/{repo}/', '');
const fields = args.filter((arg, i) => args[i - 1] === '-f');
const out = (value) => { process.stdout.write(typeof value === 'string' ? value : JSON.stringify(value)); process.exit(0); };
const fail = (text) => { process.stderr.write(text); process.exit(1); };
if (method !== 'GET') {
  fs.appendFileSync(${JSON.stringify(log)}, [method, path, ...fields].join(' ') + '\\n');
  if (method === 'PUT') world.mergeError ? fail(world.mergeError) : out({ merged: true, sha: 'c'.repeat(40) });
  world.labelError ? fail(world.labelError) : out([]);
}
const page = Number(/[?&]page=(\\d+)/.exec(path)?.[1] ?? 1);
const rows = (list) => out(list.slice((page - 1) * 100, page * 100));
if (path.startsWith('contents/')) {
  if (!path.endsWith('?ref=main')) fail('gh: wrong ref');
  if (world.configError) fail(world.configError);
  world.config === null ? fail('gh: Not Found (HTTP 404)') : out(world.config);
}
if (path === 'collaborators/dev/permission') out({ permission: 'write' });
if (path === 'collaborators/outsider/permission') out({ permission: 'read' });
if (path === 'collaborators/ghost/permission') fail('gh: Not Found (HTTP 404)');
if (path === 'pulls/9') {
  const pr = world.pr;
  if (world.pending > 0) {
    world.pending -= 1;
    fs.writeFileSync(${JSON.stringify(world)}, JSON.stringify(world));
    out({ ...pr, mergeable: null, mergeable_state: 'unknown' });
  }
  out(pr);
}
if (path.startsWith('pulls/9/files')) rows(world.files);
if (path.startsWith('pulls/9/reviews')) rows(world.reviews);
if (path.startsWith('pulls/9/comments')) rows(world.inline);
if (path.startsWith('issues/9/comments')) rows(world.comments);
if (path.startsWith('pulls?state=open&base=feature')) rows(world.upper);
fail('gh: 未対応 ' + path);
`);
chmodSync(join(work, 'gh'), 0o755);

const HEAD = 'a'.repeat(40);
const OLD = 'b'.repeat(40);
const file = (filename, more = {}) => ({ filename, status: 'modified', additions: 5, deletions: 1, changes: 6, patch: '@@', ...more });
const review = (more = {}) => ({
  user: { login: 'dev' },
  commit_id: HEAD,
  submitted_at: '2026-01-02T00:00:00Z',
  body: `## Verdict\n\n\`reviewed\` · S1 · \`${HEAD.slice(0, 7)}\`（base \`1234567\`）\n\n小さい。\n`,
  ...more,
});
const base = () => ({
  config: '{"merge":true}',
  pending: 0,
  pr: {
    number: 9, state: 'open', draft: false, mergeable: true, mergeable_state: 'clean',
    changed_files: null, labels: [{ name: 'reviewed' }],
    head: { ref: 'feature', sha: HEAD, repo: { full_name: 'example/app' } },
    base: { ref: 'main', repo: { full_name: 'example/app', default_branch: 'main' } },
  },
  files: [file('src/a.js')], reviews: [review()], comments: [], inline: [], upper: [],
});
function run(change, args) {
  const data = base();
  change(data);
  data.pr.changed_files ??= data.files.length;
  writeFileSync(world, JSON.stringify(data));
  writeFileSync(log, '');
  const got = spawnSync('node', [script, ...args], { encoding: 'utf8', env: { ...process.env, PATH: `${work}:${process.env.PATH}`, PR_MERGE_WAIT_MS: '1' } });
  return { ...got, next: /^next=(.*)$/m.exec(got.stdout)?.[1], calls: readFileSync(log, 'utf8') };
}
function expect(name, ok, got) {
  process[ok ? 'stdout' : 'stderr'].write(`${ok ? 'ok' : 'ng'} ${name}\n`);
  if (!ok) {
    failed = 1;
    process.stderr.write(`${got.stdout}${got.stderr}${got.calls}`);
  }
}
function check(name, next, change, reason) {
  const got = run(change, ['check', '9']);
  expect(name, got.status === 0 && got.next === next && got.calls === '' && (!reason || got.stdout.includes(reason)), got);
}
const answers = (more = {}) => Object.entries({ commit: HEAD, outside: 0, irreversible: 0, visible: 0, unverified: 0, ...more }).flatMap(([key, value]) => [`--${key}`, String(value)]);
const labels = (...names) => names.map((name) => ({ name }));
const at = (day) => ({ created_at: `2026-01-0${day}T00:00:00Z`, body: '待って' });

check('小さな変更で reviewed なら judge', 'judge', () => {});
check('設定が無ければ off', 'off', (w) => { w.config = null; });
check('merge が false なら off', 'off', (w) => { w.config = '{"merge":false}'; });
check('80 行ちょうどは通す', 'judge', (w) => { w.files = [file('src/a.js', { additions: 40, deletions: 40 })]; });
check('81 行は人に回す', 'human', (w) => { w.files = [file('src/a.js', { additions: 41, deletions: 40 })]; }, '81 行');
check('5 ファイルは通す', 'judge', (w) => { w.files = [1, 2, 3, 4, 5].map((n) => file(`src/${n}.js`)); });
check('6 ファイルは人に回す', 'human', (w) => { w.files = [1, 2, 3, 4, 5, 6].map((n) => file(`src/${n}.js`)); }, '6 ファイル');
check('文書は行数に数えない', 'judge', (w) => { w.files = [file('src/a.js'), file('README.md', { additions: 900 })]; });
check('設定で上限を下げられる', 'human', (w) => { w.config = '{"merge":true,"max_lines":5}'; });
check('設定で上限を上げられる', 'judge', (w) => { w.config = '{"merge":true,"max_lines":500}'; w.files = [file('src/a.js', { additions: 400 })]; });

for (const path of ['db/migrations/001.up', 'db/a.sql', 'internal/persistence/migrator.go', 'src/auth/login.js', 'src/OAuthClient.ts', 'src/oauth2.js', 'src/OAuth2Client.ts', 'src/JWTVerifier.ts', 'src/sso.js', 'db/schema.rb', 'alembic/versions/001.py', 'k8s/app.yaml', 'src/billing.js',
  '.github/workflows/ci.yml', 'Dockerfile', 'apps/web/wrangler.jsonc', 'scripts/deploy-cloudrun.sh', '.env.example', 'Config/Release.xcconfig',
  'apps/web/package.json', 'pnpm-lock.yaml', 'go.sum', 'eslint.config.js', 'apps/api/tsconfig.json', 'vitest.config.ts', 'openapi.json',
  'AGENTS.md', 'apps/web/CLAUDE.md', '.agents/skills/x/run.sh', 'x/skills/y/SKILL.md', '.github/pr-merge.json']) {
  check(`${path} は人に回す`, 'human', (w) => { w.files = [file(path)]; });
}
for (const path of ['src/author.js', 'src/sessionless.js', 'docs/plan.md', 'src/contest.js']) {
  check(`${path} は危ない場所と間違えない`, 'judge', (w) => { w.files = [file(path)]; });
}
check('危ない場所からのリネームも人に回す', 'human', (w) => { w.files = [file('src/a.js', { status: 'renamed', previous_filename: 'src/auth/a.js' })]; });
check('human に書いた場所は人に回す', 'human', (w) => { w.config = '{"merge":true,"human":["apps/ios/**"]}'; w.files = [file('apps/ios/A/b.swift')]; }, 'apps/ios/**');
check('human のフォルダ名だけでも中を見る', 'human', (w) => { w.config = '{"merge":true,"human":["apps/ios/"]}'; w.files = [file('apps/ios/A/b.swift')]; });
check('human の * はフォルダをまたがない', 'judge', (w) => { w.config = '{"merge":true,"human":["src/*.css"]}'; w.files = [file('src/x/a.css')]; });
check('human の **/ は一番上にも当たる', 'human', (w) => { w.config = '{"merge":true,"human":["**/*.css"]}'; w.files = [file('a.css')]; });

check('テストを足すのは通す', 'judge', (w) => { w.files = [file('src/a.test.js', { status: 'added', deletions: 0 }), file('src/b_test.go', { deletions: 0 })]; });
check('テストの行を消したら人に回す', 'human', (w) => { w.files = [file('src/a.test.js')]; }, 'テスト');
check('テストを消したら人に回す', 'human', (w) => { w.files = [file('pkg/a_test.go', { status: 'removed' })]; }, 'テスト');
check('テストを外へ動かしたら人に回す', 'human', (w) => { w.files = [file('src/a.js', { status: 'renamed', previous_filename: 'src/a.test.js', deletions: 0 })]; }, 'テスト');
check('中身を読めないファイルは人に回す', 'human', (w) => { w.files = [file('data/a.csv.gz', { patch: undefined })]; }, '読めない');
check('画像は中身が無くても通す', 'judge', (w) => { w.files = [file('a.png', { patch: undefined })]; });
check('ファイルの数が合わなければ人に回す', 'human', (w) => { w.pr.changed_files = 2; }, '全部は読めない');

check('レビューが無ければ待つ', 'wait', (w) => { w.reviews = []; });
check('reviewed ラベルが無ければ待つ', 'wait', (w) => { w.pr.labels = []; });
for (const name of ['review', 'reviewing', 'needs-fix']) check(`${name} が付いていれば待つ`, 'wait', (w) => { w.pr.labels = labels('reviewed', name); });
check('レビューのあとにコミットが増えたら待つ', 'wait', (w) => { w.reviews = [review({ commit_id: OLD })]; }, 'コミットが増えた');
check('最新が needs-fix なら待つ', 'wait', (w) => { w.reviews = [review(), review({ submitted_at: '2026-01-03T00:00:00Z', body: review().body.replace('reviewed', 'needs-fix') })]; });
check('needs-fix のあとの reviewed は通す', 'judge', (w) => { w.reviews = [review({ submitted_at: '2026-01-01T00:00:00Z', commit_id: OLD, body: review().body.replace('reviewed', 'needs-fix') }), review()]; });
check('改行が CRLF でも読む', 'judge', (w) => { w.reviews = [review({ body: review().body.replaceAll('\n', '\r\n') })]; });
check('外の人が書いた Verdict は数えない', 'wait', (w) => { w.reviews = [review({ user: { login: 'outsider' } })]; });
check('権限を引けない人の Verdict は数えない', 'wait', (w) => { w.reviews = [review({ user: { login: 'ghost' } })]; });
check('外の人の Verdict で上書きされない', 'human', (w) => { w.reviews = [review(), review({ user: { login: 'outsider' }, submitted_at: '2026-01-03T00:00:00Z' })]; });
check('レビューのあとのコメントは人に回す', 'human', (w) => { w.comments = [at(3)]; }, 'コメント');
check('レビューのあとの行コメントは人に回す', 'human', (w) => { w.inline = [at(3)]; }, 'コメント');
check('レビューの前のコメントは通す', 'judge', (w) => { w.comments = [at(1)]; });
check('2ページ目のコメントも見る', 'human', (w) => { w.comments = [...Array(100).fill(at(1)), at(3)]; });

const docs = (w) => { w.files = [file('docs/a.md')]; w.reviews = []; w.pr.labels = labels('no-review'); };
check('文書だけなら no-review で通す', 'judge', docs);
check('文書だけでもコメントがあれば人に回す', 'human', (w) => { docs(w); w.comments = [at(1)]; });
check('コードがあれば no-review では通さない', 'wait', (w) => { docs(w); w.files = [file('src/a.js')]; });

check('hold は人に回す', 'human', (w) => { w.pr.labels = labels('reviewed', 'hold'); });
check('fork は人に回す', 'human', (w) => { w.pr.head.repo.full_name = 'other/app'; });
check('消えた fork は人に回す', 'human', (w) => { w.pr.head.repo = null; });
check('上に積んだ PR があれば人に回す', 'human', (w) => { w.upper = [{ number: 10 }]; }, '#10');
check('既定のブランチに向いていなければ待つ', 'wait', (w) => { w.pr.base.ref = 'lower'; });
check('下書きは待つ', 'wait', (w) => { w.pr.draft = true; w.pr.mergeable_state = 'draft'; });
check('コンフリクトは待つ', 'wait', (w) => { w.pr.mergeable = false; w.pr.mergeable_state = 'dirty'; });
check('チェックが通っていなければ待つ', 'wait', (w) => { w.pr.mergeable_state = 'unstable'; });
check('GitHub が計算中なら読み直す', 'judge', (w) => { w.pending = 2; });

function merge(name, args, change, ok) {
  const got = run(change, ['merge', '9', ...args]);
  expect(name, ok(got), got);
}
const untouched = (next) => (got) => got.status === 0 && got.next === next && got.calls === '';
merge('全部 0 なら判定したコミットでマージする', answers(), () => {}, (got) => got.status === 0 && got.next === 'merged'
  && got.calls === `PUT pulls/9/merge sha=${HEAD} merge_method=squash\nPOST issues/9/labels labels[]=auto-merged\n`);
merge('マージの方法を変えられる', answers(), (w) => { w.config = '{"merge":true,"method":"rebase"}'; }, (got) => got.calls.includes('merge_method=rebase'));
for (const key of ['outside', 'irreversible', 'visible', 'unverified']) merge(`${key} が 1 ならマージしない`, answers({ [key]: 1 }), () => {}, untouched('human'));
merge('コミットが違えばマージしない', answers({ commit: OLD }), () => {}, untouched('wait'));
merge('有効でなければマージしない', answers(), (w) => { w.config = null; }, untouched('off'));
merge('危ない場所なら全部 0 でもマージしない', answers(), (w) => { w.files = [file('src/auth/a.js')]; }, untouched('human'));
merge('GitHub が断ったら失敗にする', answers(), (w) => { w.mergeError = 'gh: Head branch was modified (HTTP 409)'; }, (got) => got.status === 1 && got.next === undefined && !got.calls.includes('POST'));
merge('ラベルが付かなくてもマージは成功', answers(), (w) => { w.labelError = 'gh: (HTTP 403)'; }, (got) => got.status === 0 && got.next === 'merged');
merge('答えが足りなければ動かない', ['--commit', HEAD, '--outside', '0'], () => {}, (got) => got.status === 2 && got.calls === '');
merge('0 と 1 以外は受けない', answers({ visible: 'no' }), () => {}, (got) => got.status === 2 && got.calls === '');

const stops = (name, change) => {
  const got = run(change, ['check', '9']);
  expect(name, got.status !== 0 && got.next === undefined, got);
};
stops('知らない設定は止める', (w) => { w.config = '{"merge":true,"humans":[]}'; });
stops('値の違う設定は止める', (w) => { w.config = '{"merge":"true"}'; });
stops('壊れた設定は止める', (w) => { w.config = '{'; });
stops('設定を読めなければ止める', (w) => { w.configError = 'gh: Forbidden (HTTP 403)'; });
stops('閉じた PR は止める', (w) => { w.pr.state = 'closed'; });

rmSync(work, { recursive: true, force: true });
process.exit(failed);
