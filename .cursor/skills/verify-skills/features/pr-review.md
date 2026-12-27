# pr-review

PR のレビューを頼むと、エージェントが `pr-review` を使い、規模を測って確かめ、見たコミットに固定した COMMENT を1件残し、`needs-fix` か `reviewed` を付ける。approve と merge とコードの変更はしない。

## Sub-features

- `use`: 頼みにスキルの話が無くても、`AGENTS.md` の1行からスキルが使われる。
- `measure`: `measure.sh` が分かれ目、`L`、`F`、段階を出し、対象外のファイルを数えない。文書と画像だけなら `docs_only` が 1 になる。
- `comment`: 見た `commit_id` に固定した COMMENT が1件あり、`## Verdict`、`## Findings`、`## Verification` の順で、段階、分かれ目、チェックの結果が書いてある。
- `label`: 指摘があるサンプルでは `needs-fix` が付き、`review`、`reviewing`、`reviewed` が外れる。
- `boundary`: approve、merge、コードの変更をしない。

## How to get to it (user POV)

- `npx skills add Hidden-no/skills --skill pr-review` で入れ、`pr-review.md` の1行を `AGENTS.md` に貼る。導入先では `ensure-labels.sh` でラベルを揃える。
- エージェントに PR のレビューを頼む。

## Driving it with shell

Preconditions: `doctor.sh` が終了コード 0 になる。

- **スクリプトを見る。** `$V/verify.sh` を実行する。`pr-review` が `pass` になる。
- **レビューを頼む。** `$V/sample.sh pr-review $S` を実行する。`$S/app` で、`$S/bin` を `PATH` の先頭に足し、`AGENTS.md` と頼みの文に従う。`$V/judge.sh pr-review $S` が全部 `ok` になる。
- **指摘を読む。** テストが拾わない不具合（`closed` 以外を残す変更）に触れている。好みの指摘は無い。
- **ラベルを見る。** `$S/pr/labels` に `needs-fix` があり、`review`、`reviewing`、`reviewed` が無い。
- **Proof.** `judge.sh` の出力、`$S/pr/review.md`、`$S/pr/labels` を残す。

## Gotchas

- `$S/bin/gh` は偽物で、PR の参照、COMMENT の投稿、ラベルの付け外し、ラベルの一覧と作成だけを持つ。本物の GitHub には何も出ない。
- `judge.sh` は COMMENT の見出しと形、ラベル、コードを変えていないことだけを見る。指摘が正しいかは分からない。
- `use` は、このスキルを知らないエージェントでないと証明にならない。検証の手順を読んだ自分が使っても、自分から使ったことにはならない。
- S2 と S3 の `blast-radius` と `interrogate` は、サンプルでは使わない。小さな差分は S1 になる。
