import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { Linter, RuleTester } from "eslint";
import css from "@eslint/css";
import html from "@html-eslint/eslint-plugin";
import plugin from "./skills/create-no-comments-lint/no-comments.mjs";

const rule = plugin.rules["no-comments"];

RuleTester.describe = describe;
RuleTester.it = it;
RuleTester.itOnly = it.only;

const message =
  "コメントは禁止です。回避策を説明したくなったら、まず症状を再現して根本原因を直してください。";

const tester = new RuleTester({
  languageOptions: {
    ecmaVersion: "latest",
    sourceType: "module",
  },
});

tester.run("no-comments", rule, {
  valid: [
    {
      name: "コメントが無い",
      code: "const value = 1;\n",
    },
    {
      name: "文字列はコメントではない",
      code: 'const text = "// コメント";\nconst block = "/* も */";\n',
    },
    {
      name: "テンプレートはコメントではない",
      code: "const text = `// コメント\n/* も */`;\n",
    },
    {
      name: "shebang だけ",
      code: "#!/usr/bin/env node\n",
    },
    {
      name: "shebang のあとのコード",
      code: "#!/usr/bin/env node\nconst value = 1;\n",
    },
    {
      name: "@ts-expect-error",
      code: "// @ts-expect-error\nconst value = 1;\n",
    },
    {
      name: "@ts-expect-error に説明が続く",
      code: "// @ts-expect-error 型定義が古い\nconst value = 1;\n",
    },
    {
      name: "ブロックの @ts-expect-error",
      code: "/* @ts-expect-error: 型定義が古い */\nconst value = 1;\n",
    },
    {
      name: "空白付きの #__PURE__",
      code: "const value = /* #__PURE__ */ create();\n",
    },
    {
      name: "空白なしの #__PURE__",
      code: "const value = /*#__PURE__*/ create();\n",
    },
    {
      name: "コメントの無い setTimeout",
      code: "setTimeout(retry, 0);\n",
    },
    {
      name: "足した許可と、既定の許可",
      code: "// @ts-expect-error\n// prettier-ignore\nconst value = 1;\n",
      options: [{ allow: ["^prettier-ignore$"] }],
    },
  ],
  invalid: [
    {
      name: "行コメント",
      code: "// 残った\nconst value = 1;\n",
      output: "const value = 1;\n",
      errors: [{ messageId: "forbidden", line: 1 }],
    },
    {
      name: "ブロックコメント",
      code: "/* 残った */\nconst value = 1;\n",
      output: "const value = 1;\n",
      errors: [{ messageId: "forbidden" }],
    },
    {
      name: "JSDoc",
      code: "/**\n * @param {string} name\n */\nfunction greet(name) {\n  return name;\n}\n",
      output: "function greet(name) {\n  return name;\n}\n",
      errors: [{ messageId: "forbidden", line: 1 }],
    },
    {
      name: "行末コメント",
      code: "const value = 1; // 古い\n",
      output: "const value = 1;\n",
      errors: [{ messageId: "forbidden", line: 1 }],
    },
    {
      name: "TODO",
      code: "// TODO\nconst value = 1;\n",
      output: "const value = 1;\n",
      errors: [{ messageId: "forbidden" }],
    },
    {
      name: "文中の eslint-disable は指示ではない",
      code: "// ここは eslint-disable の説明ではない\nconst value = 1;\n",
      output: "const value = 1;\n",
      errors: [{ messageId: "forbidden" }],
    },
    {
      name: "@ の無い ts-expect-error",
      code: "// ts-expect-error\nconst value = 1;\n",
      errors: [{ messageId: "forbidden" }],
    },
    ...["@ts-ignore", "@ts-ignore 型定義が古い", "@ts-nocheck", "@ts-check", "@ts-memo 回避策", "@ts-expect-errors", "@ts-expect-error-x"].map((text) => ({
      name: `${text} は落とし、--fix では消さない`,
      code: `// ${text}\nconst value = 1;\n`,
      output: null,
      errors: [{ messageId: "forbidden" }],
    })),
    {
      name: "@ts- だけでは通さない",
      code: "// @ts-\nconst value = 1;\n",
      errors: [{ messageId: "forbidden" }],
    },
    {
      name: "#__PURE__ に余計な文字",
      code: "const value = /* #__PURE__ extra */ create();\n",
      errors: [{ messageId: "forbidden" }],
    },
    {
      name: "空のコメント",
      code: "//\nconst value = 1;\n",
      output: "const value = 1;\n",
      errors: [{ messageId: "forbidden" }],
    },
    {
      name: "global 指示は許可していない",
      code: "/* global value */\nconst value = 1;\n",
      errors: [{ messageId: "forbidden" }],
    },
    {
      name: "eslint-disable-next-line は既定では落とし、--fix では消さない",
      code: "// eslint-disable-next-line no-console\nconsole.log(1);\n",
      output: null,
      errors: [{ messageId: "forbidden" }],
    },
    {
      name: "説明付きの eslint-disable-line",
      code: "const value = 1; // eslint-disable-line no-magic-numbers -- 回避策\n",
      output: null,
      errors: [{ messageId: "forbidden" }],
    },
    {
      name: "eslint-enable は既定では落とす",
      code: "// eslint-enable no-console\nconst value = 1;\n",
      errors: [{ messageId: "forbidden" }],
    },
    {
      name: "prettier-ignore は既定では落とす",
      code: "// prettier-ignore\nconst value = 1;\n",
      errors: [{ messageId: "forbidden" }],
    },
    {
      name: "足した許可は別のコメントまでは通さない",
      code: "// prettier-ignore\n// まだ説明\n",
      output: "// prettier-ignore\n",
      options: [{ allow: ["^prettier-ignore$"] }],
      errors: [{ messageId: "forbidden", line: 2 }],
    },
    {
      name: "回避策をコメントで正当化している",
      code: "// 描画が終わるまで待つ\nsetTimeout(() => {\n  element.focus();\n}, 0);\n",
      output: "setTimeout(() => {\n  element.focus();\n}, 0);\n",
      errors: [{ message, line: 1 }],
    },
    {
      name: "コメントは残った数だけ落ちる",
      code: "// 一つ\nconst value = 1;\n/* 二つ */\n",
      output: "const value = 1;\n",
      errors: [
        { messageId: "forbidden", line: 1 },
        { messageId: "forbidden", line: 3 },
      ],
    },
    {
      name: "shebang のうしろのコメントだけ落ちる",
      code: "#!/usr/bin/env node\n// 残った\nconst value = 1;\n",
      output: "#!/usr/bin/env node\nconst value = 1;\n",
      errors: [{ messageId: "forbidden", line: 2 }],
    },
    {
      name: "行コメントの shebang は通さない",
      code: "// #!/usr/bin/env node\n",
      errors: [{ messageId: "forbidden", line: 1 }],
    },
  ],
});

it("allow の正規表現が不正なら、その場で落とす", () => {
  const linter = new Linter({ configType: "flat" });
  assert.throws(
    () => {
      linter.verify("const value = 1;\n", [
        {
          plugins: {
            local: {
              rules: {
                "no-comments": rule,
              },
            },
          },
          languageOptions: {
            ecmaVersion: "latest",
            sourceType: "module",
          },
          rules: {
            "local/no-comments": ["error", { allow: ["("] }],
          },
        },
      ]);
    },
    /allow の正規表現が不正です/,
  );
});

function lint(code, { file = "a.js", language, plugins = {}, rules, fix = false } = {}) {
  const linter = new Linter({ configType: "flat" });
  const config = [
    { files: [`**/*${file.slice(file.lastIndexOf("."))}`], plugins, ...(language && { language }) },
    { ...plugin.configs.recommended, ...(rules && { rules }) },
  ];
  return fix ? linter.verifyAndFix(code, config, file).output : linter.verify(code, config, file);
}

const lintCss = (code, options) => lint(code, { file: "a.css", language: "css/css", plugins: { css }, ...options });
const lintHtml = (code, options) => lint(code, { file: "a.html", language: "html/html", plugins: { html }, ...options });
const forbidden = (messages) => messages.filter((m) => m.messageId === "forbidden").map((m) => m.line);

describe("recommended は、ファイルの中から止められない", () => {
  for (const directive of [
    "/* eslint-disable */",
    "/* eslint-disable no-comments/no-comments */",
    "/* eslint no-comments/no-comments: 0 */",
  ]) {
    it(directive, () => {
      assert.deepEqual(forbidden(lint(`${directive}\n// 回避策\nretry();\n`)), [1, 2]);
    });
  }

  it("CSS の eslint-disable", () => {
    assert.deepEqual(forbidden(lintCss("/* eslint-disable */\n/* 回避策 */\na { color: red; }\n")), [1, 2]);
  });

  it("HTML の eslint-disable", () => {
    assert.deepEqual(forbidden(lintHtml("<!-- eslint-disable -->\n<!-- 回避策 -->\n<p>a</p>\n")), [1, 2]);
  });
});

describe("--fix", () => {
  for (const [name, before, after] of [
    ["1行まるごと", "a();\n  // x\nb();\n", "a();\nb();\n"],
    ["JSDoc", "/**\n * @param {string} a\n */\nf();\n", "f();\n"],
    ["行末", "a(); // x\nb();\n", "a();\nb();\n"],
    ["行頭", "/* x */ a();\n", "a();\n"],
    ["前だけに空白", "function f() { return /* x */1; }\n", "function f() { return 1; }\n"],
    ["空白なしの語の間", "typeof/* x */a;\n", "typeof a;\n"],
    ["引数", "f(/* x */a, b/* y */);\n", "f(a, b);\n"],
    ["改行を含むコメントは改行を残す", "a = b/* x\n */++c;\n", "a = b\n++c;\n"],
    ["ツールへの指示に見えるものは残す", "import(/* webpackChunkName: \"a\" */ \"./a.js\");\n", "import(/* webpackChunkName: \"a\" */ \"./a.js\");\n"],
    ["ファイルの終わり", "a();\n// x", "a();\n"],
  ]) {
    it(name, () => {
      assert.equal(lint(before, { fix: true }), after);
    });
  }
});

describe("CSS", () => {
  it("コメントは落とし、文字列は通す", () => {
    assert.deepEqual(forbidden(lintCss('/* x */\na { content: "/* s */"; color: red; /* y */ }\n')), [1, 2]);
    assert.deepEqual(forbidden(lintCss('a { content: "/* s */"; }\n')), []);
  });

  it("JavaScript の指示は通さない", () => {
    assert.deepEqual(forbidden(lintCss("/* @ts-expect-error 回避策 */\n/* #__PURE__ */\na { color: red; }\n")), [1, 2]);
  });

  it("--fix で消す", () => {
    assert.equal(lintCss("/* x */\na { color: red; /* y */ }\nb {/* z */color: red; }\n", { fix: true }), "a { color: red; }\nb {color: red; }\n");
  });

  it("消すと意味が変わりうるところと、ライセンスは残す", () => {
    for (const code of [".a/* x */.b { color: red; }\n", "a { margin: 1px/* x */2px; }\n", "/*! license */\na { color: red; }\n"]) {
      assert.equal(lintCss(code, { fix: true }), code);
      assert.equal(forbidden(lintCss(code)).length, 1);
    }
  });
});

describe("HTML", () => {
  it("コメントは落とし、属性の中は通す", () => {
    assert.deepEqual(forbidden(lintHtml('<!-- x -->\n<p title="<!-- s -->">a</p>\n')), [1]);
  });

  it("JavaScript の指示は通さない", () => {
    assert.deepEqual(forbidden(lintHtml("<!-- @ts-expect-error 回避策 -->\n<!-- #__PURE__ -->\n<p>a</p>\n")), [1, 2]);
  });

  it("--fix で消し、見た目の空白は増やさない", () => {
    assert.equal(lintHtml("<!-- x\n y -->\n<b>a</b><!-- z --><i>b</i>\n", { fix: true }), "<b>a</b><i>b</i>\n");
  });

  it("条件付きコメントは消さず、allow で通せる", () => {
    const code = "<!--[if mso]><p>a</p><![endif]-->\n<p>b</p>\n";
    assert.equal(lintHtml(code, { fix: true }), code);
    assert.deepEqual(forbidden(lintHtml(code)), [1]);
    assert.deepEqual(forbidden(lintHtml(code, { rules: { "no-comments/no-comments": ["error", { allow: ["^\\[if "] }] } })), []);
  });
});
