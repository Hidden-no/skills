import { execFileSync } from "node:child_process";
import { closeSync, existsSync, lstatSync, openSync, readFileSync, readSync } from "node:fs";
import { createRequire } from "node:module";
import { extname, resolve } from "node:path";

const sourceExtensions = new Set(
  `
  js jsx mjs cjs ts tsx mts cts vue svelte astro
  css scss sass less html htm
  py pyi rb php pl pm lua r jl
  go rs c h cc cpp cxx hh hpp m mm zig nim d
  java kt kts scala groovy gradle clj cljs cljc
  swift dart cs fs vb
  ex exs erl hrl hs ml mli elm
  sh bash zsh fish ps1
  sql graphql gql proto tf sol
  `
    .trim()
    .split(/\s+/),
);

const settings = JSON.parse(
  readFileSync(new URL("./no-comments-coverage.json", import.meta.url), "utf8"),
);

function listFiles(...patterns) {
  return execFileSync(
    "git",
    [
      "ls-files",
      "-z",
      "--cached",
      "--others",
      "--exclude-standard",
      "--",
      ...patterns.map((pattern) => `:(glob)${pattern}`),
    ],
    { encoding: "utf8", maxBuffer: 1024 ** 3 },
  )
    .split("\0")
    .filter(Boolean);
}

function hasShebang(file) {
  const head = Buffer.alloc(2);
  const descriptor = openSync(file, "r");
  try {
    readSync(descriptor, head);
  } finally {
    closeSync(descriptor);
  }
  return head.toString() === "#!";
}

function isSource(file) {
  if (!existsSync(file) || !lstatSync(file).isFile()) {
    return false;
  }
  const extension = extname(file).slice(1).toLowerCase();
  return extension ? sourceExtensions.has(extension) : hasShebang(file);
}

const listOnly = {
  processor: { preprocess: () => [], postprocess: () => [] },
};

async function openESLint(directory) {
  const cwd = resolve(directory);
  const { ESLint } = createRequire(resolve(cwd, "package.json"))("eslint");
  const eslint = new ESLint({ cwd, overrideConfig: listOnly, errorOnUnmatchedPattern: false });
  const results = await eslint.lintFiles(["."]);
  return { eslint, visited: new Set(results.map((result) => result.filePath)) };
}

async function isLinted({ eslint, visited }, file) {
  const path = resolve(file);
  if (!visited.has(path)) {
    return false;
  }
  const config = await eslint.calculateConfigForFile(path);
  const severity = [config?.rules?.["no-comments/no-comments"]].flat()[0];
  return severity === 2 && config.linterOptions?.noInlineConfig === true;
}

const skipped = new Set(
  [settings.others, settings.excluded]
    .flatMap((patterns) => Object.keys(patterns ?? {}))
    .flatMap((pattern) => listFiles(pattern)),
);
const linters = await Promise.all((settings.eslint ?? []).map(openESLint));
const missing = [];

for (const file of new Set(listFiles("**"))) {
  if (skipped.has(file) || !isSource(file)) {
    continue;
  }
  let linted = false;
  for (const linter of linters) {
    linted ||= await isLinted(linter, file);
  }
  if (!linted) {
    missing.push(file);
  }
}

if (missing.length > 0) {
  console.error(
    [
      "コメント禁止の lint が当たっていないソースがあります。",
      ...missing.map((file) => `  ${file}`),
      "この変更の中で、lint の対象に入れてください。生成物、外から持ってきたコード、字句解析が手元に無い言語だけは、no-comments-coverage.json の excluded に理由を付けて外せます。",
    ].join("\n"),
  );
  process.exitCode = 1;
}
