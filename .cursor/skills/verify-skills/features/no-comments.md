# no-comments

`npx skills add` で `create-no-comments-lint` と `maintain-no-comments-lint` を入れると、サンプルにスキルが置かれる。`create-no-comments-lint` の `no-comments.mjs` を ESLint の設定に、`swiftlint.yml` を SwiftLint の設定に写すと、コメントのあるファイルは lint が落ち、コメントの無いファイルは通る。文字列の中の `//` と `/* */` はコメントではない。

## Sub-features

- `install-skill` は、README の `npx skills add` で2つのスキルを入れる。
- `lint-forbidden` は、コメントのあるファイルを、禁止のエラー文で落とす。ESLint 9、ESLint 10、SwiftLint で見る。
- `lint-clean` は、コメントの無いファイルを、終了コード 0 で通す。同じ3つで見る。
- `lint-inline-disable` は、`/* eslint-disable */` で始まるファイルも、同じエラー文で落とす。
- `lint-fix` は、ESLint の `--fix` でコメントだけを消す。
- `swift-fixtures` は、`no-comments/fixtures` の禁止と許可のサンプルを、`only_rules` の無い設定とある設定で見る。

## How to get to it (user POV)

- プロジェクトで `npx skills add Hidden-no/skills --skill create-no-comments-lint --skill maintain-no-comments-lint` を実行する。
- `/create-no-comments-lint` を実行し、エージェントに lint を作らせる。
- いつもの lint のコマンドを実行する。

## Driving it with shell

Preconditions:

- doctor が終了コード 0 である。
- `swiftlint version` が返り、バイナリは `swiftlint-static` ではない。
- サンプルは空で、このリポジトリの外にある。

- **スキルを入れる。** 導入元が readme のときは `npx --yes skills add Hidden-no/skills --skill create-no-comments-lint --skill maintain-no-comments-lint -a cursor -y` である。checkout のときは、ソースをリポジトリのパスに替える。終了コードは 0 である。下の写しは、入れたあとの `.agents/skills/create-no-comments-lint` から取る。
- **ESLint のサンプルを作る。** ESLint 9 と 10 で、別の空ディレクトリに作る。`no-comments.mjs` を `tools/eslint/` に写し、`pnpm add -D eslint@9`（または `eslint@10`）を実行する。`eslint.config.mjs` は次である。

```js
import noComments from "./tools/eslint/no-comments.mjs";

export default [noComments.configs.recommended];
```

- **コメントを落とす。** `// 残った` と `/* 残った */` のある `src/commented.js` に `pnpm exec eslint` を実行する。終了コードは 0 以外で、`コメントは禁止です。回避策を説明したくなったら、まず症状を再現して根本原因を直してください。` が出る。
- **止める指示が効かない。** 1行目が `/* eslint-disable */`、2行目が `// 残った` の `src/disabled.js` も、同じエラー文で落ちる。
- **きれいなコードを通す。** `const value = 1` と、文字列 `"// コメント"` と `"/* も */"` だけの `src/clean.js` は、終了コード 0 で、エラー文が無い。
- **コメントを消す。** `src/commented.js` の写しに `eslint --fix` を実行する。終了コードは 0 で、`const value = 1;` の1行だけになる。
- **SwiftLint で同じことを見る。** `swiftlint.yml` を `.swiftlint.yml` に写し、コメントのある `Forbidden.swift` と、文字列に URL のある `Clean.swift` に、`swiftlint lint --config .swiftlint.yml <ファイル> --no-cache` を実行する。落ち方と通り方は同じである。
- **SwiftLint のサンプルをすべて見る。** `<skills>/no-comments/check-swift.sh .agents/skills/create-no-comments-lint` を実行する。終了コードは 0 である。
- **Proof.** それぞれのコマンドの command、stdout、stderr、exit を残す。

## Gotchas

- エージェントがリポジトリを調べて lint を作る流れと、手入れする流れは、この検証では動かない。スキルの文を変えたら、本物のプロジェクトの写しで実行し、できた lint を動かす。
- CSS と HTML は、言語プラグインを入れた `npm test`（`no-comments`）で確かめる。このサンプルでは動かさない。
- 違反の終了コードは 0 以外であれば足りる。ESLint は 1、SwiftLint 0.65.1 では 2 だった。
- `swiftlint-static` は SourceKit を切ってあり、このルールを飛ばすか、落ちる。`swiftlint version` が返ることだけでは、SourceKit 付きとは限らない。コメントが黙って通ったら、バイナリを疑う。
- SwiftLint の既定のルールは残る。きれいなファイルに、行の長さや余分な空白で落ちるものを書かない。
