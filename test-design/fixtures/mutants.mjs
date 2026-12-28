import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const app = path.resolve(process.argv[2]);
const source = fs.readFileSync(path.join(path.dirname(fileURLToPath(import.meta.url)), "points.js"), "utf8");
const at = source.indexOf("export async function spend");
const DEDUPE = "    if (Object.hasOwn(account.spent, requestId)) return { balance: account.spent[requestId].balance };\n";

const MUTANTS = [
  ["期限ちょうどでも使える", [["now < lot.expiresAt", "now <= lot.expiresAt"]]],
  ["期限切れも使える", [["now < lot.expiresAt", "true"]]],
  ["貯めた順に使う", [[".sort((a, b) => a.expiresAt - b.expiresAt)", ""]]],
  ["ちょうどの残高を断る", [["total(usable) < amount", "total(usable) <= amount"]]],
  ["足りなくても使える", [["total(usable) < amount", "false"]]],
  ["負のポイントを使える", [["!Number.isInteger(amount) || amount <= 0", "!Number.isInteger(amount) || amount === 0"]]],
  ["小数のポイントを使える", [["!Number.isInteger(amount) || amount <= 0", "amount <= 0"]]],
  ["残高に期限切れを数える", [["const balance = total(usable)", "const balance = total(account.lots)"]]],
  ["期限切れでない残りを捨てる", [["lot.amount -= used;", "lot.amount = 0;"], ["const balance = total(usable)", "const balance = total(usable) || 0"]]],
  ["同じ requestId で二重に引く", [[DEDUPE, ""]]],
  ["2回目にいまの残高を返す", [["balance: account.spent[requestId].balance", "balance: total(account.lots.filter((lot) => now < lot.expiresAt))"]]],
  ["ほかの処理の書き込みを消す", [["{ ifVer: ver }", "{}"]]],
  ["ぶつかったら失敗する", [["if (!(error instanceof ConflictError)) throw error;", "throw error;"]]],
  ["ぶつかったら読まずに書き直す", [["if (!(error instanceof ConflictError)) throw error;", "if (!(error instanceof ConflictError)) throw error;\n      await store.put(userId, account);\n      return { balance };"]]],
  [
    "同じ requestId が同時に来ると二重に引く",
    [
      [DEDUPE, ""],
      ["  for (;;) {\n", "  const before = (await store.get(userId)).data;\n  if (before && Object.hasOwn(before.spent, requestId)) return { balance: before.spent[requestId].balance };\n\n  for (;;) {\n"],
    ],
  ],
  ["通信の失敗も成功として返す", [["if (!(error instanceof ConflictError)) throw error;", "if (!(error instanceof ConflictError)) return { balance };"]]],
];

const mutate = (edits) =>
  edits.reduce((code, [from, to]) => {
    const head = code.slice(0, at);
    const body = code.slice(at);
    if (body.split(from).length !== 2) throw new Error("1か所に決まらない: " + from);
    return head + body.replace(from, () => to);
  }, source);

const work = fs.mkdtempSync(path.join(os.tmpdir(), "mutants-"));
const copy = path.join(work, "app");
fs.cpSync(app, copy, { recursive: true, filter: (file) => !/\/(\.git|\.agents|\.claude|\.cursor|\.stryker-tmp|coverage)$/.test(file) });

const run = (code) => {
  fs.writeFileSync(path.join(copy, "src/points.js"), code);
  const { stdout, error } = spawnSync("node", ["--test", "--test-timeout=20000", "--test-reporter=tap"], { cwd: copy, encoding: "utf8", timeout: 90_000, maxBuffer: 1 << 28, env: { ...process.env, NODE_OPTIONS: "", NODE_TEST_CONTEXT: undefined } });
  const failed = new Set([...(stdout ?? "").matchAll(/^ *not ok \d+ - (.*)$/gm)].map((m) => m[1]));
  const passed = [...(stdout ?? "").matchAll(/^ *ok \d+ - (.*)$/gm)].length;
  return { failed, passed, hung: !!error };
};

const clean = run(source);
console.log(`正しい実装: 通る ${clean.passed}、落ちる ${clean.failed.size}${clean.failed.size ? " " + [...clean.failed].join(" / ") : ""}`);
let caught = 0;

for (const [name, edits] of MUTANTS) {
  const { failed, hung } = run(mutate(edits));
  const found = hung || [...failed].some((test) => !clean.failed.has(test));
  caught += found;
  console.log(`${found ? "落ちた      " : "気づかない  "}${name}`);
}

console.log(`${caught} / ${MUTANTS.length}`);
fs.rmSync(work, { recursive: true, force: true });
process.exit(caught === MUTANTS.length && !clean.failed.size ? 0 : 1);
