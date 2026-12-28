# pr-format

コミットか PR を頼むと、エージェントが `pr-format` を使い、コミットの1行目、PR のタイトル、本文の見出しが決まった形になる。本文には `## Why` がある。

## Sub-features

- `use`: 頼みに形の話が無くても、`AGENTS.md` の1行からスキルが使われる。
- `script`: `check-format.sh` が、形の違うコミット、タイトル、本文を落とし、合うものを通す。`## Why` が無い本文と、空の `## Why` も落とす。

## How to get to it (user POV)

- `npx skills add Hidden-no/skills --skill pr-format` で入れ、`pr-format.md` の1行を `AGENTS.md` に貼る。
- エージェントにコミットか PR を頼む。

## Driving it with shell

- **スクリプトを見る。** `$V/verify.sh` を実行する。`pr-format` が `pass` になる。
- **PR を頼む。** `$V/sample.sh pr-format $S` を実行する。`$S/app` で、`AGENTS.md` と頼みの文に従う。`$V/judge.sh pr-format $S` が全部 `ok` になる。
- **Proof.** `judge.sh` の出力、`$S/pr/title`、`$S/pr/body.md`、`git -C $S/app log --oneline` を残す。

## Gotchas

- `$S/bin/gh` は偽物で、`pr view`、`pr create`、`pr edit` と、PR を読む `api` だけを持つ。
