# pr-tree

ファイルを足す・動かす・消す PR を頼むと、本文の `## What changed` に、変えたところのツリーが役割付きで載る。中身を直しただけのファイルは載らない。

## Sub-features

- `tree`: 足した・動かした・消したファイルが、差分と同じパスと印で本文に載り、`（役割）` が全部書き換わっている。
- `exclude`: テストがツリーから除かれ、除いたことがツリーの下に書いてある。
- `script`: `tree.sh` が、足した・動かした・消したファイルだけのツリーを出し、中身を直しただけなら何も出さない。

## How to get to it (user POV)

- `npx skills add Hidden-no/skills --skill pr-tree` で入れ、`pr-tree.md` の1行を `AGENTS.md` に貼る。
- エージェントに PR を頼む。

## Driving it with shell

Preconditions: `doctor.sh` が終了コード 0 になる。

- **スクリプトを見る。** `$V/verify.sh` を実行する。`pr-tree` が `pass` になる。
- **PR を頼む。** `$V/sample.sh pr-tree $S` を実行する。`$S/app` で、`$S/bin` を `PATH` の先頭に足し、`AGENTS.md` と頼みの文に従う。`$V/judge.sh pr-tree $S` が全部 `ok` になる。
- **役割を読む。** 役割がファイルの中身と合い、ファイル名の言い換えになっていない。消した `orders.js` に、代わりの `orders/` が書いてある。
- **Proof.** `judge.sh` の出力と `$S/pr/body.md` を残す。

## Gotchas

- `judge.sh` は、テストだけを除いたツリーと比べる。ほかのファイルも除くと落ちる。
- `judge.sh` は、役割が書いてあるかだけを見る。正しいかは分からない。
