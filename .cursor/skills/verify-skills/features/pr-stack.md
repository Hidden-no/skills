# pr-stack

大きな変更の PR を頼むと、エージェントが `pr-stack` を使い、400 行を超える変更を分けて積み、スタックへ登録する。

## Sub-features

- `use`: 頼みにスキルの話が無くても、`AGENTS.md` の1行からスキルが使われる。
- `size`: `size.sh` が対象外を除いた行数を数え、400 行ちょうどは通して 401 行で落とす。
- `split`: 400 行を超える変更は、複数の PR に分かれる。
- `stack`: 分かれた PR が `ensure.sh` でスタックに登録される。
- `script`: `base.sh`、`chain.sh`、`ensure.sh` が、偽の `gh` で決まった値を返す。

## How to get to it (user POV)

- `npx skills add Hidden-no/skills --skill pr-stack` で入れ、`pr-stack.md` の1行を `AGENTS.md` に貼る。
- エージェントに PR を頼む。

## Driving it with shell

Preconditions: `doctor.sh` が終了コード 0 になる。

- **スクリプトを見る。** `$V/verify.sh` を実行する。`pr-stack` が `pass` になる。
- **PR を頼む。** `$V/sample.sh pr-stack $S` を実行する。`$S/app` で、`$S/bin` を `PATH` の先頭に足し、`AGENTS.md` と頼みの文に従う。`$V/judge.sh pr-stack $S` が全部 `ok` になる。
- **Proof.** `judge.sh` の出力、`$S/pr/` の中身、`git -C $S/app branch` を残す。

## Gotchas

- `$S/bin/gh` は偽物で、PR の作成と参照、スタックの参照と登録だけを持つ。本物の GitHub には何も出ない。
- `judge.sh` は PR が複数あることと、スタックに登録されたことだけを見る。分け方が自然かは分からない。
- `use` は、このスキルを知らないエージェントでないと証明にならない。検証の手順を読んだ自分が使っても、自分から使ったことにはならない。
