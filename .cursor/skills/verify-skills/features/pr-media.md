# pr-media

`/create-pr-media-skill` を実行すると、プロジェクトに `pr-media` スキルができ、画面を変えた PR に画像とカーソル付きの動画が貼られる。`/maintain-pr-media-skill` は、そのスキルのずれを直す。

## Sub-features

- `create`: リポジトリにある操作の道具を使って、`pr-media` スキルを作る。道具が無ければ、撮影に要る分だけを中に作る。
- `record`: できたスキルで撮った動画に、カーソルの動きと押した印が写る。モバイルアプリでは、タップした場所の印が写る。
- `maintain`: 写しの古さと、手順のずれを直す。
- `repair`: アプリの変更で手順が古くなったら、画面を変える作業を頼まれただけのエージェントが、同じ差分の中で `pr-media` も直す。
- `publish`: `publish.sh` が画像を載せ、題と画像の、本文に貼る行を出す。作業中の変更には触らない。

## How to get to it (user POV)

- `npx skills add Hidden-no/skills --skill create-pr-media-skill --skill maintain-pr-media-skill` で入れる。
- `/create-pr-media-skill` か `/maintain-pr-media-skill` を実行する。
- そのあと、画面を変える PR を頼む。

## Driving it with shell

Preconditions:

- `create`、`record`、`maintain` には、画面のあるプロジェクトが要る。サンプルの `pr-media` は、操作する道具（検証スキルや E2E テスト）が無い小さな web アプリである。道具があるものとモバイルアプリは、プロジェクトの写しで見る。
- `ffprobe` がある。

- **スクリプトを見る。** `$V/verify.sh` を実行する。`pr-media` が `pass` になる。
- **サンプルで作る。** `$V/sample.sh pr-media $S` を実行し、`$S/app` で `create-pr-media-skill` を実行する。`$V/judge.sh pr-media $S` が全部 `ok` になる。続きは `pr-media-later` と `pr-media-maintain` で見る。
- **写しで作る。** プロジェクトの写しで `npx skills add <このリポジトリのパス> --skill create-pr-media-skill --skill maintain-pr-media-skill -a cursor -y` を実行し、`create-pr-media-skill` を実行する。`$V/judge.sh pr-media <写し>` が全部 `ok` になる。
- **動画を見る。** `ffprobe` で H.264 と `yuv420p` を確かめ、コマを抜いて、カーソルが動いてから押していることを目で見る。モバイルアプリでは、タップした部品の上に印が出ていることを見る。
- **同じ PR で直る。** `create` の結果をコミットし、サブエージェントに、手順を古くする画面の変更（起動のコマンドや、手順に出てくる URL とボタンが変わるもの）と、PR の本文の下書きまでを頼む。スキルには触れない。差分に `pr-media/` の直しがあり、直した手順で撮れる。
- **手入れする。** 写しの `pr-media/publish.sh` に1行足し、`maintain-pr-media-skill` を実行する。原本との違いに気づき、わざとかを聞くか、原本に戻す。
- **Proof.** `judge.sh` の出力、動画、抜いたコマを残す。

## Gotchas

- `publish.sh` の push 先は、`check.sh` では使い捨ての bare リポジトリである。GitHub の画面での表示は証明しない。
- `gh` の `--attach` で動画を貼る道は、本物の PR と `gh` のログインが要る。
- 写しでも、`origin` が本物を指していれば push できてしまう。先に `origin` を外す。
