# PR に画面を載せる

画面を変えた PR に、変更後の画像と、カーソル付きの操作の動画を、本文に直接貼らせる。撮り方はプロジェクトごとに違うので、できあがったスキルは配らない。リポジトリに合う `pr-media` スキルを作るスキルと、それを手入れするスキルを配る。

## 導入

スキルとして入れる。

```sh
npx skills add Hidden-no/skills --skill create-pr-media-skill --skill maintain-pr-media-skill
```

全プロジェクトで使うなら `-g` を付ける。原本を直したあとは、`npx skills update` で届く。

リポジトリは github.com にあり、`origin` がそれを指していること。

1. [`/create-pr-media-skill`](skills/create-pr-media-skill/SKILL.md) を1回実行する。エージェントがリポジトリを調べ、いまある操作の道具に合わせて `pr-media` スキルを作り（道具が無ければ、撮影に要る分だけをその中に作る）、`AGENTS.md` に1行を足す。
2. あとは、画面を変えた PR を出すたびに、エージェントが `pr-media` を使う。手順が今のアプリと違っていたら、同じ PR で `pr-media` も直す。
3. 起動の方法だけを変えたときのように、`pr-media` を使わない変更でずれたものは残る。ときどき、[`/maintain-pr-media-skill`](skills/maintain-pr-media-skill/SKILL.md) を実行する。

要らなくなったら、`pr-media/` フォルダと、`AGENTS.md` の1行を消す。録画の仕組みはフォルダの中にまとまっている。

できたスキルには、次の3つがそのまま写る。

- [`paste.md`](skills/create-pr-media-skill/paste.md): 本文に貼る手順。1つずつの上に、どの画面で何をしているかの題を付ける。`gh` の `--attach`（2.99 以上）が使えれば、動画のまま貼る。使えなければ GIF を画像として貼る。それも書き換えられるときは、リンクだけを置く。
- [`publish.sh`](skills/create-pr-media-skill/publish.sh): PR のブランチに画像を一度置いて消し、題と画像の、本文に貼る行を出す。
- [`cursor.js`](skills/create-pr-media-skill/cursor.js): web の画面に、カーソルとクリックの印を描く。

## なぜか

画面の変更は、差分を読んでも分からない。PR を開いて見られれば、手元で動かさなくてよい。

リポジトリに置いた mp4 は、本文でも md の中でも再生できない。本文で再生できるのは、GitHub に添付した動画だけである。`--attach` は `gh` のログインの権限で添付するので、クラウドの環境では使えないことがある。だから GIF の道も残す。

GIF は、置いたコミットの SHA を指すので、次のコミットで消しても、マージしてブランチを消しても開ける。squash でマージすれば、main の履歴に画像は残らない。merge commit や rebase でマージすると残る。

静止画をつないだ動画では、どこを押したかが分からない。だからカーソルを描いて録画する。モバイルアプリにはカーソルが無いので、タップした場所の印を写す。

録画の道具は配らない。画面を動かす方法はプロジェクトごとに違い、web でないものもある。決めた道具を持ち込むと、もうある検証の手順と二重になる。リポジトリを調べて合うものを作る進め方は、[pstack](https://github.com/Hidden-no/sho/blob/main/guides/pstack.md) の `create-verification-skill` と `maintain-verification-skill` にならった。

## 確認

このディレクトリで `./check.sh`。`publish.sh` を、使い捨てのリポジトリで動かす。引数にスキルのフォルダを渡すと、入れたあとの `create-pr-media-skill` を見る。要るのは `git` だけである。
