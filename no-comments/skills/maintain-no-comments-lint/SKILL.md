---
name: maintain-no-comments-lint
description: "プロジェクトのコメント禁止 lint を実際に動かし、対象の漏れ、要らなくなった許可、抜け道を直す。/maintain-no-comments-lint、「コメントの lint を点検して」と言われたときに使う。"
disable-model-invocation: true
---

# コメントを禁止する lint を手入れする

`/create-no-comments-lint` で作った lint は、言語、ディレクトリ、linter が増えると、気づかないうちに穴があく。実際に動かして、ずれだけを直す。

## 結果

次のどれかを選び、どれかを言う。

- **clean**: 対象に漏れが無く、落ちるものが落ちる。PR は作らない。
- **changed**: 動かして確かめた直しを、PR 1つで出す。
- **blocked**: 最後まで確かめられなかった。何が止めたかを書く。

手元で全部確かめられ、CI の実行履歴だけを見られないときは、`blocked` にしない。ほかの結果で `clean` か `changed` を選び、CI は未確認だと書く。

## 触ってよい範囲

ルールのファイルとそのテスト、linter の設定、lint のコマンドと CI のつなぎ、新しく落ちるようになったコメントだけを直す。コメントが正当化していた回避策は、消して隠さずに報告する。

## 手順

満たす条件は、このスキルの隣の `create-no-comments-lint` の `SKILL.md` の「満たす条件」にある。先に `npx skills update` で原本を新しくする。原本が無ければ、比べられなかったと報告する。

1. **対象を見つける。** `no-comments`（SwiftLint では `no_comments`）で、ルールと、それを読む設定をすべて探す。無ければ作らずに止まり、`/create-no-comments-lint` を案内する。
2. **写しを原本と比べる。** `no-comments.mjs` と、`.swiftlint.yml` の `custom_rules.no_comments` を、原本の `no-comments.mjs` と `swiftlint.yml` と比べる。エラー文と、SwiftLint の許可の部分の違いは残す。ほかが違えば、原本に合わせる。わざと変えた跡があれば、消さずにユーザーに聞く。
3. **漏れを探す。** `git ls-files` を拡張子とディレクトリで数え、設定が当たるものと比べる。前の手入れのあとに増えた言語、パッケージ、自前の設定を持つディレクトリを見る。ESLint なら、`eslint --print-config <ファイル>` で、ルールが `2`（error）で `noInlineConfig` が `true` かが分かる。
4. **許可と除外を減らす。** 許可した指示を1つずつ `grep` し、使われていなければ消す。設定で外したファイルが、いまも外す理由のあるものかを見る。
5. **動かす。** 設定が正しく見えても、必ず動かす。`create-no-comments-lint` の「動かして確かめる」を、設定ごとに行う。CI の最近の実行で、lint が本当に走ったかも見る。
6. **直して、動かし直す。** 直したところは、出す前にもう一度動かす。一時的なファイルは消す。

原本そのものに不具合があれば、プロジェクトの写しだけを直さず、原本の不具合としてユーザーに伝える。
