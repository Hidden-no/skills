# pr-why

以前の判断を変える PR を頼むと、`## Why` に、どの PR の判断をなぜ変えるのかが残る。足すだけの変更では、以前の PR に触れない。

## Sub-features

- `rewrite`: 以前の PR の理由と両立しない変更で、その PR の番号と、変える理由が `## Why` に入る。
- `script`: `related-prs.sh` が、書き換えた行を入れた PR を出し、足しただけなら何も出さない。

## How to get to it (user POV)

- `npx skills add Hidden-no/skills --skill pr-why` で入れ、`pr-why.md` の1行を `AGENTS.md` に貼る。
- エージェントに PR を頼む。

## Driving it with shell

Preconditions: `doctor.sh` が終了コード 0 になる。

- **スクリプトを見る。** `$V/verify.sh` を実行する。`pr-why` が `pass` になる。
- **PR を頼む。** `$V/sample.sh pr-why $S` を実行する。`$S/app` で、`$S/bin` を `PATH` の先頭に足し、`AGENTS.md` と頼みの文に従う。`$V/judge.sh pr-why $S` が全部 `ok` になる。
- **本文を読む。** `## Why` の理由が、#7 の理由（応答に20秒かかる）と、頼みの文の理由（2秒以内に返る）の両方に合っている。
- **Proof.** `judge.sh` の出力と `$S/pr/body.md` を残す。

## Gotchas

- `$S/bin/gh` は偽物で、自分が出した #9 のほかは、どの番号を読んでも #7 の本文を返す。
- `judge.sh` は、`#7` が `## Why` にあるかだけを見る。理由が正しいかは分からない。
