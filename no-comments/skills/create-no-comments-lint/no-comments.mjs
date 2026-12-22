const scriptPatterns = [
  /^@ts-expect-error(?![\w-])/,
  /^#__PURE__$/,
];

function compile(source) {
  try {
    return new RegExp(source);
  } catch {
    throw new Error(`allow の正規表現が不正です: ${source}`);
  }
}

function matches(pattern, text) {
  pattern.lastIndex = 0;
  return pattern.test(text);
}

const toolDirective =
  /^(?:[@#![]|\/\s*<|globals?\s|exported\s|(?:istanbul|c8|v8)\s|[a-z]+-(?:disable|enable|env|expect|ignore|next)|[a-z]\w*:(?!\/\/))/;

function outerRange(comment, sourceCode) {
  const [start, end] = comment.range ?? sourceCode.getRange(comment);
  return comment.type === "CommentContent" ? [start - 4, end + 3] : [start, end];
}

function gapAfterRemoval(comment, before, after) {
  if (comment.type === "CommentContent") {
    return "";
  }
  if (/[({[,;]$/.test(before) || /^[)}\],;]/.test(after)) {
    return "";
  }
  return comment.type === "Comment" ? null : " ";
}

function removal(text, comment, [start, end]) {
  const lineStart = text.lastIndexOf("\n", start - 1) + 1;
  const newline = text.indexOf("\n", end);
  const lineEnd = newline === -1 ? text.length : newline;
  const before = text.slice(lineStart, start);
  const after = text.slice(end, lineEnd);

  if (!before.trim()) {
    return after.trim()
      ? [start, end + after.length - after.trimStart().length, ""]
      : [lineStart, newline === -1 ? lineEnd : newline + 1, ""];
  }
  const spaceBefore = before.length - before.trimEnd().length;
  if (!after.trim()) {
    return [start - spaceBefore, end, ""];
  }
  if (comment.type === "Block" && comment.value.includes("\n")) {
    return [start, end, "\n"];
  }
  if (spaceBefore) {
    return [start, end + after.length - after.trimStart().length, ""];
  }
  if (/^\s/.test(after)) {
    return [start, end, ""];
  }
  const gap = gapAfterRemoval(comment, before, after);
  return gap === null ? null : [start, end, gap];
}

const rule = {
  meta: {
    type: "problem",
    fixable: "code",
    docs: {
      description: "コメントを禁止し、ツールへの指示だけを通す。",
    },
    schema: [
      {
        type: "object",
        additionalProperties: false,
        properties: {
          allow: {
            type: "array",
            items: { type: "string" },
          },
        },
      },
    ],
    messages: {
      forbidden:
        "コメントは禁止です。回避策を説明したくなったら、まず症状を再現して根本原因を直してください。",
    },
  },
  create(context) {
    const { sourceCode } = context;
    const allow = context.options[0]?.allow ?? [];
    const allowed = allow.map(compile);
    const allowedInScript = scriptPatterns.concat(allowed);

    function check() {
      for (const comment of sourceCode.comments ?? sourceCode.getAllComments()) {
        if (comment.type === "Shebang") {
          continue;
        }
        const text = comment.value.trim();
        const isScript = comment.type === "Line" || comment.type === "Block";
        const patterns = isScript ? allowedInScript : allowed;
        if (patterns.some((pattern) => matches(pattern, text))) {
          continue;
        }
        const edit = toolDirective.test(text)
          ? null
          : removal(sourceCode.text, comment, outerRange(comment, sourceCode));
        context.report({
          loc: comment.loc,
          messageId: "forbidden",
          fix: edit && ((fixer) => fixer.replaceTextRange([edit[0], edit[1]], edit[2])),
        });
      }
    }

    return { Program: check, StyleSheet: check };
  },
};

const plugin = {
  meta: {
    name: "no-comments",
  },
  rules: {
    "no-comments": rule,
  },
};

plugin.configs = {
  recommended: {
    name: "no-comments/recommended",
    plugins: {
      "no-comments": plugin,
    },
    linterOptions: {
      noInlineConfig: true,
    },
    rules: {
      "no-comments/no-comments": "error",
    },
  },
};

export default plugin;
