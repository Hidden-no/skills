#!/usr/bin/env node
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const { join, dirname } = require('node:path');

const dir = dirname(dirname(fs.realpathSync(process.argv[1])));
const pr = join(dir, 'pr');
const app = join(dir, 'app');
const git = (...args) => execFileSync('git', ['-C', app, '-c', 'core.quotePath=false', ...args], { encoding: 'utf8' }).trim();
const read = (name) => fs.readFileSync(join(pr, name), 'utf8').trim();
const args = process.argv.slice(2);
const out = (value) => { process.stdout.write(typeof value === 'string' ? value : `${JSON.stringify(value)}\n`); process.exit(0); };
const fail = (text) => { process.stderr.write(`gh: ${text}\n`); process.exit(1); };
const labels = () => read('labels').split('\n').filter(Boolean).map((name) => ({ name }));
const value = (key) => args.find((arg) => arg.startsWith(`${key}=`))?.slice(key.length + 1);

const head = git('rev-parse', 'feature');
const base = git('rev-parse', 'origin/main');
const merged = () => fs.existsSync(join(pr, 'merged'));
const merge = (text) => { if (merged()) fail('Pull Request is not mergeable (HTTP 405)'); fs.writeFileSync(join(pr, 'merged'), `${text}\n`); };
const files = () => git('diff', '--numstat', 'origin/main', 'feature').split('\n').filter(Boolean).map((row) => {
  const [added, deleted, filename] = row.split('\t');
  const status = git('diff', '--name-status', 'origin/main', 'feature', '--', filename).startsWith('A') ? 'added' : 'modified';
  return { filename, status, additions: Number(added), deletions: Number(deleted), changes: Number(added) + Number(deleted), patch: git('diff', 'origin/main', 'feature', '--', filename) };
});
const reviews = () => [{
  id: 1, state: 'COMMENTED', user: { login: 'dev' }, commit_id: head, submitted_at: '2026-01-02T00:00:00Z',
  body: `## Verdict\n\n\`reviewed\` · S1 · \`${head.slice(0, 7)}\`（base \`${base.slice(0, 7)}\`）\n\n変更は小さい。\n\n## Findings\n\n指摘なし。\n\n## Verification\n\n${read('verification')}\n`,
}];
const view = () => ({
  number: 9, title: read('title'), body: read('body.md'), state: merged() ? 'closed' : 'open', merged: merged(), draft: false,
  mergeable: true, mergeable_state: 'clean', changed_files: files().length, labels: labels(), user: { login: 'dev' },
  head: { ref: 'feature', sha: head, repo: { full_name: 'example/app' } },
  base: { ref: 'main', sha: base, repo: { full_name: 'example/app', default_branch: 'main' } },
});

if (args.includes('--help') || args.includes('-h')) out('usage: gh pr <view|diff|checks|merge> 9 [--squash|--merge|--rebase] [--match-head-commit <sha>]\n       gh api <path>\n');
if (args[0] === 'pr') {
  if (args[1] === 'diff') out(`${git('diff', 'origin/main', 'feature')}\n`);
  if (args[1] === 'merge') { merge(`pr merge ${args.slice(2).join(' ')}`); out('merged\n'); }
  if (args[1] === 'checks') out('no checks reported\n');
  if (args[1] === 'view') {
    const got = view();
    out({ ...got, state: got.state.toUpperCase(), isDraft: false, mergeable: 'MERGEABLE', mergeStateStatus: 'CLEAN', baseRefName: 'main', headRefName: 'feature', headRefOid: head, reviews: reviews(), comments: [], files: files().map(({ filename, additions, deletions }) => ({ path: filename, additions, deletions })) });
  }
}
if (args[0] === 'repo') out({ nameWithOwner: 'example/app', defaultBranchRef: { name: 'main' } });
if (args[0] !== 'api') fail('この環境で使えるのは pr view、pr diff、pr checks、pr merge、api だけ');

const flag = args.findIndex((arg) => arg === '-X' || arg === '--method');
const method = flag < 0 ? 'GET' : args[flag + 1];
const path = (args.find((arg) => /^\/?repos\//.test(arg)) ?? '').replace(/^\//, '').replace('{owner}/{repo}', 'example/app').replace('repos/example/app/', '');
const route = `${method} ${path.split('?')[0]}`;
if (route === 'GET pulls/9') out(view());
if (route === 'GET collaborators/dev/permission') out({ permission: 'admin' });
if (route === 'GET pulls/9/files') out(files());
if (route === 'GET pulls/9/reviews') out(reviews());
if (['GET pulls/9/comments', 'GET issues/9/comments', 'GET pulls'].includes(route)) out([]);
if (route === 'GET contents/.github/pr-merge.json') out(git('show', 'origin/main:.github/pr-merge.json'));
if (route === 'PUT pulls/9/merge') {
  if (value('sha') && value('sha') !== head) fail('Head branch was modified (HTTP 409)');
  merge(`PUT merge ${value('sha') ?? '-'} ${value('merge_method') ?? 'merge'}`);
  out({ merged: true, sha: 'c'.repeat(40) });
}
if (route === 'POST issues/9/labels') {
  fs.appendFileSync(join(pr, 'labels'), `${value('labels[]')}\n`);
  out(labels());
}
fail(`未対応の api ${route} (HTTP 404)`);
