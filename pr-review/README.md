# PR をレビューする

PR の差分を、規模に合わせて確かめ、見たコミットに固定した COMMENT を1件残し、`needs-fix` か `reviewed` のラベルを付けさせる。approve と merge とコードの変更はしない。手順とスクリプトは `pr-review` スキルに置き、プロジェクトには `AGENTS.md` の1行だけを置く。

## 導入

スキルとして入れる。

```sh
npx skills add Hidden-no/skills --skill pr-review
```

全プロジェクトで使うなら `-g` を付ける。原本を直したあとは、`npx skills update` で届く。

[`pr-review.md`](pr-review.md) の1行を、利用側の `AGENTS.md` に貼る。

スキルの本体は [`skills/pr-review/SKILL.md`](skills/pr-review/SKILL.md)。分かれ目、変更行数、ファイル数、段階の初期判定は、同じフォルダの [`measure.sh`](skills/pr-review/measure.sh) がする。状態ラベルの付け替えは [`label.sh`](skills/pr-review/label.sh) がする。測るのに要るのは `git`、COMMENT の投稿とラベルの更新には `gh` が要る。

閾値、重要領域のパス、チェックのコマンド、ラベルの名前は、導入先の `AGENTS.md` か呼び出し元で指定できる。指定が無ければ、変更行 80、ファイル 5、変更行 400、状態ラベル `needs-fix` と `reviewed`、依頼ラベル `review` を使う。

## 何をするか

- ベースとの分かれ目の SHA と、対象外（生成物、lock、`*.md`、画像など）を除いた変更行数 `L` とファイル数 `F` を測る
- `L = 0` なら S0。小さければ S1。中規模か重要領域なら S2。大規模、deep-review、重要領域の大きい変更なら S3
- S2 では `blast-radius`、S3 では `blast-radius` と `interrogate` を使う。導入先のビルド、lint、テストと、検証スキルがあればそれも使う
- 指摘は、この PR が入ることで起きる不具合と決まり違反だけにする
- 2回目以降は前回レビューしたコミットからの差分だけを見る
- 見たコミットに固定した COMMENT を1件投稿する
- 新しい指摘、未解消の前回指摘、チェック失敗、確かめられなかったことがあるときは `needs-fix`、直す指摘が無いときは `reviewed` を付ける。依頼ラベル `review` と反対側の状態ラベルは外す
- レビュー中に head が進んだときは、状態ラベルを付けず、古い状態ラベルがあれば外す

## なぜか

人が毎回差分を読む前提だと、変更の量が増えるほどレビューが滞る（[人が見る前提を捨てる](https://github.com/Hidden-no/sho/blob/main/principles/drop-the-review-assumption.md)）。規模と対象外は機械で測れるので、スクリプトが測る（[ハーネス原則](https://github.com/Hidden-no/sho/blob/main/principles/harness.md) 3、4）。レビューで何を見て、何を書かないかは [PR のレビュー](https://github.com/Hidden-no/sho/blob/main/principles/pr-review.md) にある。

検証は、導入先にもともとあるビルド、lint、テストと、pstack で作った検証スキルを使う。プロジェクトごとにレビュー用の検証スキルを作り直さない。

## 確認

このディレクトリで `./check.sh`。`measure.sh` と `label.sh` を、使い捨てのリポジトリで動かす。引数にスキルのフォルダを渡すと、入れたあとのスキルを見る。
