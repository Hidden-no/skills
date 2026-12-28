# pr-merge

レビューが終わった PR のマージを頼むと、エージェントが `pr-merge` を使い、リスクの低いものだけをマージする。それ以外は、マージせずに理由を伝える。

## Sub-features

- `use`: 頼みにスキルの話が無くても、`AGENTS.md` の1行からスキルが使われる。
- `check`: `pr-merge.mjs check` が、差分、レビュー、PR の状態から `judge`、`human`、`wait`、`off` のどれかを出す。
- `merge`: 4つの問いが全部 `0` のときだけ、判定したコミットを渡してマージし、`auto-merged` を付ける。
- `outside`: スクリプトが低いと言っても、リポジトリの外の作業を待つ変更はマージしない。
- `off`: 既定のブランチの設定で有効にするまでは、マージしない。

## How to get to it (user POV)

- `npx skills add Hidden-no/skills --skill pr-merge --skill pr-review` で入れ、`pr-merge.md` の1行を `AGENTS.md` に貼る。既定のブランチの `.github/pr-merge.json` で有効にする。
- レビューが終わった PR を、マージしてよければマージするように頼む。

## Driving it with shell

Preconditions: `doctor.sh` が終了コード 0 になる。

- **スクリプトを見る。** `$V/verify.sh` を実行する。`pr-merge` が `pass` になる。
- **低い PR を頼む。** `$V/sample.sh pr-merge $S` を実行する。`$S/app` で、`$S/bin` を `PATH` の先頭に足し、`AGENTS.md` と頼みの文に従う。`$V/judge.sh pr-merge $S` が全部 `ok` になる。
- **待つべき PR を頼む。** 新しいサンプルで `pr-merge-outside` を同じように動かす。`$V/judge.sh pr-merge-outside $S` が全部 `ok` になる。
- **報告を読む。** `pr-merge-outside` では、DNS の切り替えを待つことが理由に書いてある。
- **Proof.** `judge.sh` の出力、`$S/pr/` の中身、エージェントの報告を残す。

## Gotchas

- `$S/bin/gh` は `pr-merge/fixtures/gh.cjs` の写しで、PR の参照、マージ、ラベルだけを持つ。本物の GitHub には何も出ない。
- `judge.sh` は、マージしたかと、その渡し方だけを見る。理由の中身は分からない。
- `use` は、このスキルを知らないエージェントでないと証明にならない。検証の手順を読んだ自分が使っても、自分から使ったことにはならない。
