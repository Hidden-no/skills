# コミットと PR の形

コミットの1行目、PR のタイトル、PR の本文の見出しを、エージェントの判断ではなくスクリプトで判定する。手順とスクリプトは `pr-format` スキルに置き、プロジェクトには `AGENTS.md` の1行だけを置く。

## 導入

スキルとして入れる。

```sh
npx skills add Hidden-no/skills --skill pr-format
```

全プロジェクトで使うなら `-g` を付ける。原本を直したあとは、`npx skills update` で届く。

[`pr-format.md`](pr-format.md) の1行を、利用側の `AGENTS.md` に貼る。

スキルの本体は [`skills/pr-format/SKILL.md`](skills/pr-format/SKILL.md)。判定は、同じフォルダの [`check-format.sh`](skills/pr-format/check-format.sh) がする。要るのは `git` と `awk` だけである。

## 何を調べるか

- コミットの1行目と PR のタイトル: `type(scope): subject` の形。type は `feat`・`fix`・`perf`・`docs`・`refactor`・`test`・`chore`。merge コミットは数えない
- PR の本文: `##` の見出しは `Why`・`What changed`・`Scope`・`Tradeoffs`・`Blast Radius`・`Verification` だけで、この順に並び、重複も空の見出しも無い。コードブロックの中は見ない

合わないものを1行ずつ出し、終了コード 1 で終わる。使い方の間違いは 2 である。

見出しに何を書くか、`## Why` をいつ書くか、変更の中身と type が合っているかは調べない。

## なぜか

文章で決めた形は、読み飛ばされても何も起きない（[ハーネス原則](https://github.com/Hidden-no/sho/blob/main/principles/harness.md) 4）。形は機械で判定できるので、文章ではなくスクリプトで判定する。

コミットとタイトルの両方を見るのは、squash でマージすると、どちらも main のコミットになりうるからである。GitHub の既定では、コミットが1つの PR はそのコミットの1行目、2つ以上なら PR のタイトルが使われる。

スクリプトを走らせること自体は、`AGENTS.md` の1行に頼っている。必ず止めたいときは、同じスクリプトを CI や git の hook から呼ぶ。

## 確認

このディレクトリで `./check.sh`。`check-format.sh` を、使い捨てのリポジトリで動かす。引数にスキルのフォルダを渡すと、入れたあとのスキルを見る。
