# PR をレビューする

PR の差分を、規模に合わせて確かめ、見たコミットに固定した COMMENT を1件残し、状態ラベルを付け替えさせる。approve と merge とコードの変更はしない。手順とスクリプトは `pr-review` スキルに置き、プロジェクトには `AGENTS.md` の1行だけを置く。

## 導入

スキルとして入れる。

```sh
npx skills add Hidden-no/skills --skill pr-review
```

全プロジェクトで使うなら `-g` を付ける。原本を直したあとは、`npx skills update` で届く。

[`pr-review.md`](pr-review.md) の1行を、利用側の `AGENTS.md` に貼る。

導入先のリポジトリで、ラベルを揃える。

```sh
<このスキルのフォルダ>/ensure-labels.sh
```

`--repo owner/name` で対象を指定できる。`--dry-run` は作らずに予定だけ出す。`AGENTS.md` でラベル名を変えたときは、`label.sh` と同じ `--review` などの指定を `ensure-labels.sh` にも渡す。

スキルの本体は [`skills/pr-review/SKILL.md`](skills/pr-review/SKILL.md)。測るのは [`measure.sh`](skills/pr-review/measure.sh)、ラベルは [`label.sh`](skills/pr-review/label.sh) と [`ensure-labels.sh`](skills/pr-review/ensure-labels.sh)、COMMENT の形は [`check-comment.sh`](skills/pr-review/check-comment.sh)、投稿は [`comment.sh`](skills/pr-review/comment.sh)。測るのに要るのは `git`、COMMENT の投稿とラベルの更新には `gh` が要る。

閾値、重要領域のパス、チェックのコマンド、ラベルの名前は、導入先の `AGENTS.md` か呼び出し元で指定できる。

## 何をするか

- 導入先に、レビュー用のラベルを揃える
- レビュー開始のロックと、古い `reviewing` の掃除は `label.sh` がする
- 分かれ目、変更行、ファイル数、段階、次の動きは `measure.sh` が測る
- 文書と画像だけならレビューしない
- 規模に合わせて確かめ、指摘は、この PR が入ることで起きる不具合と決まり違反だけにする
- COMMENT の形は `check-comment.sh` が判定し、`comment.sh` が投稿する
- 状態ラベルの付け替えは `label.sh` がする

## なぜか

人が毎回差分を読む前提だと、変更の量が増えるほどレビューが滞る（[人が見る前提を捨てる](https://github.com/Hidden-no/sho/blob/main/principles/drop-the-review-assumption.md)）。規模と対象外は機械で測れるので、スクリプトが測る（[ハーネス原則](https://github.com/Hidden-no/sho/blob/main/principles/harness.md) 3、4）。レビューで何を見て、何を書かないかは [PR のレビュー](https://github.com/Hidden-no/sho/blob/main/principles/pr-review.md) にある。COMMENT の形も、文章ではなくスクリプトで判定する。

検証は、導入先にもともとあるビルド、lint、テストと、pstack で作った検証スキルを使う。プロジェクトごとにレビュー用の検証スキルを作り直さない。

## 確認

このディレクトリで `./check.sh`。`measure.sh`、`label.sh`、`ensure-labels.sh`、`check-comment.sh`、`comment.sh` を、使い捨てのリポジトリで動かす。引数にスキルのフォルダを渡すと、入れたあとのスキルを見る。
