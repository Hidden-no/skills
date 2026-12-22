# 本文に貼る

上から順に、できるもので貼る。

## 動画のまま貼る

`gh pr edit --help` に `--attach` があれば（gh 2.99 以上）、これを使う。画像も動画も GitHub に直接上がり、動画は本文の中で再生できる。コミットは増えない。

本文のファイルの貼りたい場所に、手元のパスを `![](/tmp/flow.mp4)` と書く。動画は、その行だけで1つの段落にする。

```sh
gh pr edit <番号> --body-file <本文> --attach /tmp/flow.mp4 --attach "/tmp/after.png#保存したあと"
```

PR を作るときは、`gh pr create` に同じように付ける。使えるのは、mp4・mov・webm と、png・jpg・gif・webp・svg。画像は 10MB まで、動画は無料プランで 10MB、有料プランで 100MB までである。

`--attach` が無い、権限で断られる、`gh pr` が使えない（クラウドの環境など）ときは、次へ進む。

## GIF にして貼る

動画を GIF にする。

```sh
ffmpeg -i /tmp/flow.mp4 -filter_complex "fps=10,scale='min(1200,iw)':-1,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" /tmp/flow.gif
```

変更をコミットしたあと、PR のブランチで、`pr-media` スキルのフォルダの `publish.sh` を実行する。

```sh
<pr-media のフォルダ>/publish.sh "変更後の画面" /tmp/flow.gif="保存するまで" /tmp/after.png="保存したあと"
```

画像を足すコミットと、それを消すコミットを作って push し、本文に貼る行を出す。最初の行からが画像、最後の1行が、画像を並べたページへのリンクである。作業ツリーと、ステージした変更には触らない。`.gitignore` に画像があっても載る。

画像の行とリンクの行を、両方とも本文に入れる。

## リンクだけにする

本文を書いたら、`gh api repos/<owner>/<repo>/pulls/<番号> --jq .body` で読み直す。画像の行が書き換えられていたら、その行を消し、リンクだけを残す。

画面をまた変えたとき、rebase や force push をしたときは、もう一度貼り直す。
