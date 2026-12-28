#!/usr/bin/env node
import { execFileSync } from 'node:child_process';

const CONFIG = '.github/pr-merge.json';
const HOLD = 'hold';
const MERGED = 'auto-merged';
const DEFAULTS = { merge: false, max_lines: 80, max_files: 5, human: [], method: 'squash' };
const QUESTIONS = {
  outside: 'リポジトリの外の作業が要る',
  irreversible: 'revert しても元に戻らないことが起きる',
  visible: '見た目か、使う人への文章が変わる',
  unverified: '変えた動きに、確かめられていないことがある',
};

const DOCS = /\.(md|png|jpe?g|gif|webp|svg|ico)$/i;
const IMAGE = /\.(png|jpe?g|gif|webp|ico)$/i;
const TEST = /(^|\/)(tests?|__tests__|specs?|__snapshots__|e2e)\/|[._-](test|spec)\.[^/]+$|(^|\/)test_[^/]+\.py$|Tests?\.(swift|kt|java|cs)$/i;

const words = (path) => {
  const text = path.replace(/([a-z0-9])([A-Z])/g, '$1 $2').replace(/([A-Z])([A-Z][a-z])/g, '$1 $2').toLowerCase();
  return new Set([...text.split(/[^a-z0-9]+/), ...text.split(/[^a-z]+/)]);
};
const hasWord = (...list) => (path) => list.some((word) => words(path).has(word));
const matches = (pattern) => (path) => pattern.test(path);
const any = (...tests) => (path) => tests.some((test) => test(path));

const DANGER = [
  ['エージェントへの指示か自動マージの設定', matches(/(^|\/)(AGENTS|CLAUDE|GEMINI|SKILL)\.md$|(^|\/)\.(agents|claude|cursor|codex|bot)\/|(^|\/)skills-lock\.json$|(^|\/)\.github\/pr-merge\.json$/i)],
  ['保存データの形か移行', any(matches(/\.(sql|prisma)$/i), hasWord('migration', 'migrations', 'migrate', 'migrator', 'backfill', 'schema', 'schemas', 'alembic', 'flyway', 'liquibase'))],
  ['認証・権限・秘密・支払い', hasWord('auth', 'authn', 'authz', 'oauth', 'oidc', 'saml', 'sso', 'mfa', 'passkey', 'webauthn', 'authentication', 'authenticate', 'authorization', 'authorize', 'acl', 'rbac', 'token', 'tokens', 'login', 'signin', 'signup', 'session', 'sessions', 'password', 'passwords', 'secret', 'secrets', 'credential', 'credentials', 'permission', 'permissions', 'jwt', 'crypto', 'payment', 'payments', 'billing', 'invoice', 'invoices', 'refund', 'refunds')],
  ['CI・deploy・環境の設定', any(
    matches(/(^|\/)\.(github|circleci|gitlab)\/|(^|\/)(\.gitlab-ci\.ya?ml|Dockerfile[^/]*|[^/]*compose[^/]*\.ya?ml|cloudbuild[^/]*|wrangler\.[^/]+|vercel\.json|netlify\.toml|fly\.toml|Procfile|\.env[^/]*|Info\.plist)$|\.(tf|tfvars|xcconfig|entitlements)$/i),
    hasWord('deploy', 'deployment', 'infra', 'terraform', 'k8s', 'helm'),
  )],
  ['依存とビルドの設定', matches(/(^|\/)(package\.json|package-lock\.json|npm-shrinkwrap\.json|yarn\.lock|pnpm-lock\.yaml|pnpm-workspace\.yaml|bun\.lockb?|go\.(mod|sum|work)|Cargo\.(toml|lock)|pyproject\.toml|poetry\.lock|uv\.lock|requirements[^/]*\.txt|Pipfile(\.lock)?|Gemfile(\.lock)?|composer\.(json|lock)|Package\.(swift|resolved)|Podfile(\.lock)?|build\.gradle(\.kts)?|pom\.xml|Makefile)$|\.pbxproj$/i)],
  ['lint・型・テストの設定', matches(/(^|\/)(eslint\.config\.[^/]+|\.eslint[^/]*|biome\.jsonc?|\.swiftlint[^/]*|\.golangci[^/]*|tsconfig[^/]*\.json|(vite|vitest|jest|playwright)\.config\.[^/]+|\.pre-commit-config\.yaml|knip\.jsonc?)$|(^|\/)\.husky\//i)],
  ['外と約束した API の形', matches(/(^|\/)openapi[^/]*$|\.(proto|graphql|gql)$/i)],
];

function die(text, code = 2) {
  process.stderr.write(`${text}\n`);
  process.exit(code);
}
function usage() {
  die([
    '使い方: pr-merge.mjs check <番号>',
    `        pr-merge.mjs merge <番号> --commit <sha> ${Object.keys(QUESTIONS).map((key) => `--${key} <0|1>`).join(' ')}`,
  ].join('\n'));
}

function gh(...args) {
  return execFileSync('gh', ['api', ...args], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: 64 * 1024 * 1024 });
}
const get = (path) => JSON.parse(gh(`repos/{owner}/{repo}/${path}`));
function list(path) {
  const rows = [];
  for (let page = 1; ; page += 1) {
    const got = get(`${path}${path.includes('?') ? '&' : '?'}per_page=100&page=${page}`);
    rows.push(...got);
    if (got.length < 100) return rows;
  }
}

function readConfig(ref) {
  let text;
  try {
    text = gh('-H', 'Accept: application/vnd.github.raw+json', `repos/{owner}/{repo}/contents/${CONFIG}?ref=${encodeURIComponent(ref)}`);
  } catch (error) {
    if (/HTTP 404/.test(String(error.stderr))) return DEFAULTS;
    throw error;
  }
  let given;
  try {
    given = JSON.parse(text);
  } catch {
    die(`${CONFIG} が JSON として読めない`);
  }
  if (!given || typeof given !== 'object' || Array.isArray(given)) die(`${CONFIG} は { } で書く`);
  const count = (value) => Number.isInteger(value) && value >= 0;
  const valid = {
    merge: (value) => typeof value === 'boolean',
    max_lines: count,
    max_files: count,
    human: (value) => Array.isArray(value) && value.every((item) => typeof item === 'string' && item !== ''),
    method: (value) => ['squash', 'merge', 'rebase'].includes(value),
  };
  for (const [key, value] of Object.entries(given)) {
    if (!Object.hasOwn(valid, key)) die(`${CONFIG} の ${key} は使えない。使えるのは ${Object.keys(valid).join('、')}`);
    if (!valid[key](value)) die(`${CONFIG} の ${key} の値が違う`);
  }
  return { ...DEFAULTS, ...given };
}

function glob(pattern) {
  const body = pattern.replace(/\/+$/, '').replace(/\*\*\/|\*\*|\*|\?|[.+^${}()|[\]\\]/g, (part) => {
    if (part === '**/') return '(?:.*/)?';
    if (part === '**') return '.*';
    if (part === '*') return '[^/]*';
    if (part === '?') return '[^/]';
    return `\\${part}`;
  });
  return new RegExp(`^${body}(?:/.*)?$`);
}

const pathsOf = (file) => [file.filename, file.previous_filename].filter(Boolean);
const isDocs = (file) => pathsOf(file).every((path) => DOCS.test(path));
function shown(files) {
  const names = files.map((file) => file.filename);
  return names.length > 3 ? `${names.slice(0, 3).join('、')} ほか${names.length - 3}件` : names.join('、');
}

function riskOf(pr, files, config) {
  const reasons = [];
  const code = files.filter((file) => !isDocs(file));
  const lines = code.reduce((sum, file) => sum + file.additions + file.deletions, 0);
  const flag = (text, test) => {
    const hit = files.filter(test);
    if (hit.length) reasons.push(`${text}: ${shown(hit)}`);
  };
  if (!files.length || files.length !== pr.changed_files) reasons.push('変えたファイルを全部は読めない');
  if (lines > config.max_lines) reasons.push(`変更が ${lines} 行ある（上限 ${config.max_lines} 行）`);
  if (code.length > config.max_files) reasons.push(`変更が ${code.length} ファイルある（上限 ${config.max_files} ファイル）`);
  for (const [text, test] of DANGER) flag(text, (file) => pathsOf(file).some(test));
  for (const pattern of config.human) {
    const wanted = glob(pattern);
    flag(`リポジトリが人に回すと決めた場所（${pattern}）`, (file) => pathsOf(file).some((path) => wanted.test(path)));
  }
  flag('もとからあるテストの書き換えか削除', (file) => file.status !== 'added' && pathsOf(file).some((path) => TEST.test(path)) && (file.deletions > 0 || file.status !== 'modified'));
  flag('差分の中身を読めないファイル', (file) => !file.patch && !IMAGE.test(file.filename) && !(file.status === 'renamed' && file.changes === 0));
  return { reasons, lines, files: code.length, docs: files.length > 0 && code.length === 0 };
}

const firstVerdictLine = (body) => {
  const rows = body.replace(/\r/g, '').split('\n').map((row) => row.trim()).filter(Boolean);
  return rows[0] === '## Verdict' ? rows[1] ?? '' : null;
};

const known = new Map();
function canWrite(login) {
  if (!login) return false;
  if (!known.has(login)) {
    try {
      known.set(login, ['admin', 'write'].includes(get(`collaborators/${encodeURIComponent(login)}/permission`).permission));
    } catch (error) {
      if (!/HTTP 404/.test(String(error.stderr))) throw error;
      known.set(login, false);
    }
  }
  return known.get(login);
}

function reviewState(pr, docs, labels, reviews, comments) {
  const head = pr.head.sha;
  const verdict = reviews
    .filter((review) => review.submitted_at && firstVerdictLine(review.body ?? '') !== null && canWrite(review.user?.login))
    .sort((a, b) => a.submitted_at.localeCompare(b.submitted_at))
    .at(-1);
  const wait = [];
  const human = [];
  for (const name of ['review', 'reviewing', 'needs-fix']) if (labels.has(name)) wait.push(`${name} ラベルが付いている`);
  if (docs && labels.has('no-review') && !verdict) {
    if (comments.length || reviews.length) human.push('コメントが付いている');
    return { wait, human };
  }
  if (!labels.has('reviewed')) wait.push('reviewed ラベルが無い');
  if (!verdict) {
    wait.push('pr-review の COMMENT が無い');
    return { wait, human };
  }
  const line = firstVerdictLine(verdict.body);
  const seen = line.match(/^`reviewed` · S[0-3] · `([0-9a-f]{7})`/);
  if (verdict.commit_id !== head) wait.push('レビューのあとにコミットが増えた');
  else if (!seen || !head.startsWith(seen[1])) wait.push('最新のレビューが reviewed ではない');
  const later = [...comments, ...reviews].filter((item) => item !== verdict && (item.submitted_at ?? item.created_at) > verdict.submitted_at);
  if (later.length) human.push(`レビューのあとにコメントが ${later.length} 件ある`);
  return { wait, human };
}

const sleep = (ms) => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
function loadPr(number) {
  let pr = get(`pulls/${number}`);
  for (let i = 0; i < 5 && pr.state === 'open' && (pr.mergeable === null || pr.mergeable_state === 'unknown'); i += 1) {
    sleep(Number(process.env.PR_MERGE_WAIT_MS ?? 2000));
    pr = get(`pulls/${number}`);
  }
  return pr;
}

function inspect(number) {
  const pr = loadPr(number);
  if (pr.state !== 'open') die(`#${number} は開いていない`);
  const base = pr.base.repo.default_branch;
  const config = readConfig(base);
  const labels = new Set(pr.labels.map((label) => label.name.toLowerCase()));
  const risk = riskOf(pr, list(`pulls/${number}/files`), config);
  const reviews = list(`pulls/${number}/reviews`);
  const comments = [...list(`issues/${number}/comments`), ...list(`pulls/${number}/comments`)];
  const review = reviewState(pr, risk.docs, labels, reviews, comments);
  const human = [...risk.reasons, ...review.human];
  const wait = [...review.wait];

  if (pr.head.repo?.full_name !== pr.base.repo.full_name) human.push('fork からの PR');
  else {
    const upper = list(`pulls?state=open&base=${encodeURIComponent(pr.head.ref)}`);
    if (upper.length) human.push(`上に積んだ PR がある: ${upper.map((item) => `#${item.number}`).join('、')}`);
  }
  if (labels.has(HOLD)) human.push(`${HOLD} ラベルが付いている`);
  if (pr.draft) wait.push('下書きになっている');
  if (pr.base.ref !== base) wait.push(`向き先が ${base} ではない: ${pr.base.ref}`);
  if (pr.mergeable !== true) wait.push(pr.mergeable === false ? '向き先とコンフリクトしている' : 'マージできるかを GitHub がまだ返さない');
  else if (!pr.draft && !['clean', 'has_hooks'].includes(pr.mergeable_state)) wait.push(`チェックか必須の条件が通っていない（${pr.mergeable_state}）`);

  let next = 'judge';
  if (human.length) next = 'human';
  else if (wait.length) next = 'wait';
  else if (!config.merge) next = 'off';
  return { pr, config, risk, human, wait, next };
}

function report({ pr, config, risk, human, wait, next }) {
  const rows = [
    `head=${pr.head.sha}`,
    `lines=${risk.lines}/${config.max_lines}`,
    `files=${risk.files}/${config.max_files}`,
    `enabled=${config.merge ? 1 : 0}`,
    `next=${next}`,
    ...human.map((text) => `human: ${text}`),
    ...wait.map((text) => `wait: ${text}`),
  ];
  process.stdout.write(`${rows.join('\n')}\n`);
}

function readAnswers(args) {
  const answers = {};
  for (let i = 0; i < args.length; i += 2) {
    const key = args[i].replace(/^--/, '');
    const value = args[i + 1];
    if (key in answers || value === undefined || !args[i].startsWith('--')) usage();
    if (key === 'commit' ? !/^[0-9a-f]{40}$/.test(value) : !(Object.hasOwn(QUESTIONS, key) && /^[01]$/.test(value))) usage();
    answers[key] = value;
  }
  if (!['commit', ...Object.keys(QUESTIONS)].every((key) => key in answers)) usage();
  return answers;
}

function merge(number, args) {
  const answers = readAnswers(args);
  const result = inspect(number);
  if (answers.commit !== result.pr.head.sha) result.wait.push('判定したコミットから進んでいる');
  for (const [key, text] of Object.entries(QUESTIONS)) if (answers[key] === '1') result.human.push(text);
  if (result.human.length) result.next = 'human';
  else if (result.wait.length) result.next = 'wait';
  if (result.next !== 'judge') {
    report(result);
    return;
  }
  const done = JSON.parse(gh('-X', 'PUT', `repos/{owner}/{repo}/pulls/${number}/merge`, '-f', `sha=${answers.commit}`, '-f', `merge_method=${result.config.method}`));
  if (!done.merged) die(`#${number} をマージできなかった: ${done.message}`, 1);
  report({ ...result, next: 'merged' });
  process.stdout.write(`merge_commit=${done.sha}\n`);
  try {
    gh('-X', 'POST', `repos/{owner}/{repo}/issues/${number}/labels`, '-f', `labels[]=${MERGED}`);
  } catch {
    process.stdout.write(`note: ${MERGED} ラベルは付けられなかった\n`);
  }
}

const [command, number, ...rest] = process.argv.slice(2);
if (!/^[1-9][0-9]*$/.test(number ?? '')) usage();
try {
  if (command === 'check' && rest.length === 0) report(inspect(number));
  else if (command === 'merge') merge(number, rest);
  else usage();
} catch (error) {
  die(`gh が失敗した: ${String(error.stderr ?? error.message).trim()}`, 1);
}
