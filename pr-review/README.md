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

`--repo owner/name` で対象を指定できる。`--dry-run` は作らずに予定だけ出す。既にあるラベルの色と説明は残し、`--force` のときだけ既定に戻す。ラベル名の判定は大小文字を区別しない。一覧は API のページ送りで取る。`AGENTS.md` でラベル名を変えたときは、`label.sh` と同じ `--review` などの指定を `ensure-labels.sh` にも渡す。

スキルの本体は [`skills/pr-review/SKILL.md`](skills/pr-review/SKILL.md)。分かれ目、変更行数、ファイル数、段階の初期判定は、同じフォルダの [`measure.sh`](skills/pr-review/measure.sh) がする。状態ラベルの付け替え、レビュー開始のロック、古い `reviewing` の掃除は [`label.sh`](skills/pr-review/label.sh) がする。ラベル名の照合は大小文字を区別しない。外すときは PR に付いている表記を使う。ラベルの作成は [`ensure-labels.sh`](skills/pr-review/ensure-labels.sh) がする。測るのに要るのは `git`、COMMENT の投稿とラベルの更新には `gh` が要る。

閾値、重要領域のパス、チェックのコマンド、ラベルの名前は、導入先の `AGENTS.md` か呼び出し元で指定できる。指定が無ければ、変更行 80、ファイル 5、変更行 400、依頼ラベル `review`、作業中 `reviewing`、状態ラベル `needs-fix` と `reviewed` と `no-review` を使う。

## 何をするか

- 導入先に、`review`、`reviewing`、`needs-fix`、`reviewed`、`no-review`、`deep-review`、`review-full` を揃える
- レビュー開始時に `reviewing` を付ける。`review` があるときは、その削除に成功した回だけが始める。古い `reviewing` も、その削除に成功した回だけが取り直す。1時間未満の `reviewing` があるか、別の回が先に取っていたら exit 3 で止まる。`review` が無い起動でも始められる。GitHub のラベル追加は比較交換ではないので、`review` が無い同時起動は、両方が `reviewing` の不在を見てから付けると両方通ることがある
- `sweep` は、オープンな PR で1時間を過ぎた `reviewing` を外し、その番号を出す。通常の Issue は見ない。`reviewing` を付けた時刻が取れないときは、PR の `updated_at` を使い、それも無ければ stale として外す
- ベースとの分かれ目の SHA と、対象外（生成物、lock、`*.md`、画像など）を除いた変更行数 `L` とファイル数 `F` を測る
- 文書と画像だけなら `no-review` を付けて終わる。コードから文書へのリネームや、コードの削除は文書だけに数えない
- `L = 0` なら S0。小さければ S1。中規模か重要領域なら S2。大規模、`deep-review`、重要領域の大きい変更なら S3
- `review-full` がある再レビューは、分かれ目から全体を見る。開始時に `review-full` は外れる
- S2 では `blast-radius`、S3 では `blast-radius` と `interrogate` を使う。導入先のビルド、lint、テストと、検証スキルがあればそれも使う
- 指摘は、この PR が入ることで起きる不具合と決まり違反だけにする
- 2回目以降は前回レビューしたコミットからの差分だけを見る
- 見たコミットに固定した COMMENT を1件投稿する。本文は `## Verdict`、`## Findings`、`## Verification` の順。確かめられなかったことがあるときだけ `## Not verified` を足す。見出しは英語、本文は日本語
- 新しい指摘、未解消の前回指摘、チェック失敗、確かめられなかったことがあるときは `needs-fix`、直す指摘が無いときは `reviewed` を付ける。依頼ラベル `review` と反対側の状態ラベルは外す
- レビュー中に `review` が付け直されていたら、判定ラベルではなく `review` を残す
- レビュー中に head が進んだときは、状態ラベルを付けず、古い状態ラベルがあれば外す

## なぜか

人が毎回差分を読む前提だと、変更の量が増えるほどレビューが滞る（[人が見る前提を捨てる](https://github.com/Hidden-no/sho/blob/main/principles/drop-the-review-assumption.md)）。規模と対象外は機械で測れるので、スクリプトが測る（[ハーネス原則](https://github.com/Hidden-no/sho/blob/main/principles/harness.md) 3、4）。レビューで何を見て、何を書かないかは [PR のレビュー](https://github.com/Hidden-no/sho/blob/main/principles/pr-review.md) にある。

検証は、導入先にもともとあるビルド、lint、テストと、pstack で作った検証スキルを使う。プロジェクトごとにレビュー用の検証スキルを作り直さない。

## 確認

このディレクトリで `./check.sh`。`measure.sh`、`label.sh`、`ensure-labels.sh` を、使い捨てのリポジトリで動かす。引数にスキルのフォルダを渡すと、入れたあとのスキルを見る。
