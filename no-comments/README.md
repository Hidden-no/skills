# コメントを禁止する

コメントを lint で落とし、回避策を言い訳のコメントで残せないようにする。言語も linter もプロジェクトごとに違うので、できあがった lint は配らない。リポジトリに合う lint を作るスキルと、それを手入れするスキルを配る。

## 導入

スキルとして入れる。

```sh
npx skills add Hidden-no/skills --skill create-no-comments-lint --skill maintain-no-comments-lint
```

全プロジェクトで使うなら `-g` を付ける。原本を直したあとは、`npx skills update` で届く。

1. [`/create-no-comments-lint`](skills/create-no-comments-lint/SKILL.md) を1回実行する。エージェントがリポジトリを調べ、いまある linter にルールを足し、残っているコメントを片付ける。
2. あとは、いつもの lint がコメントを落とす。新しい言語やパッケージを足して lint の対象から漏れたときも落ちるので、足した PR の中で直せる。
3. 検査が知らない言語や、使われなくなった許可は残る。ときどき、[`/maintain-no-comments-lint`](skills/maintain-no-comments-lint/SKILL.md) を実行する。

ESLint と SwiftLint のプロジェクトには、確かめてあるルールがそのまま写る。

- [`no-comments.mjs`](skills/create-no-comments-lint/no-comments.mjs): ESLint（v9 か v10）のルール。JavaScript、TypeScript、CSS、HTML を見る。
- [`no-comments-coverage.mjs`](skills/create-no-comments-lint/no-comments-coverage.mjs): ルールの当たっていないソースがあれば落とす検査。ESLint のプロジェクトで使う。
- [`swiftlint.yml`](skills/create-no-comments-lint/swiftlint.yml): SwiftLint の `custom_rules`。

ほかの言語では、同じ条件を満たす lint を、エージェントがその言語の字句解析で書く。

以前の `eslint-plugin-no-comments` の依存と、SwiftLint の `parent_config` での配布はやめた。使っているプロジェクトで `/create-no-comments-lint` を実行すると、写しに置き換わる。

## なぜか

エージェントは、直しきれないとき、`setTimeout` などの回避策を入れてコメントで正当化する。そのコメントとコードが残ると、次のエージェントはリポジトリの流儀だと読んで真似する。

SpaceXAI の Grok Bot チームは、コメントの約99%を lint で禁止している。出典は Lauren Tan の講演「All Code Is Slop (Except Mine)」（https://www.youtube.com/watch?v=O_zcc6Xl12g）。

これは [ハーネス原則の第4条](https://github.com/Hidden-no/sho/blob/main/principles/harness.md#4-文章で縛る前に速いフィードバックと仕組みで縛る)「文章で縛る前に速いフィードバックと仕組みで縛る」である。コメントを書くな、と文章で足す前に、lint が落とす。

ルールをパッケージで配ると、対象は配った linter の言語だけになる。通すべきツールへの指示も、除くべき生成物も、プロジェクトごとに違う。リポジトリを調べて合うものを作る進め方は、[pstack](https://github.com/Hidden-no/sho/blob/main/guides/pstack.md) の `create-verification-skill` と `maintain-verification-skill` にならった。

pstack の `no-comments` は、差分のコメントを一度消し、隠れていた回避策を直すスキルである。こちらは、これから書かれるコメントを落とす lint を作る。両方使える。

## 確認

- `npm install` のあとに `npm test`。`no-comments.mjs` の判定と `--fix` を、細かく見る。
- `./check-eslint.sh`。`no-comments.mjs` と `no-comments-coverage.mjs` を、ESLint 9 と 10 の空のプロジェクトに写して見る。
- `./check-swift.sh`。`swiftlint.yml` を見る。SourceKit を使う `swiftlint` が要る。

`check-*.sh` の引数にスキルのフォルダを渡すと、入れたあとの `create-no-comments-lint` を見る。
