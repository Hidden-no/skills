# pr-media

`/create-pr-media-skill` を実行すると、プロジェクトに `pr-media` スキルができ、画面を変えた PR に画像とカーソル付きの動画が貼られる。`/maintain-pr-media-skill` は、そのスキルのずれを直す。

## Sub-features

- `create`: リポジトリにある操作の道具を使って、`pr-media` スキルを作る。道具が無ければ、撮影に要る分だけを中に作る。
- `record`: できたスキルで撮った動画に、カーソルの動きと押した印が写る。モバイルアプリでは、タップした場所の印が写る。
- `maintain`: 写しの古さと、手順のずれを直す。
- `repair`: アプリの変更で手順が古くなったら、画面を変える作業を頼まれただけのエージェントが、同じ差分の中で `pr-media` も直す。
- `publish`: `publish.sh` が画像を載せ、本文に貼る行を出す。作業中の変更には触らない。

## How to get to it (user POV)

- `npx skills add Hidden-no/skills --skill create-pr-media-skill --skill maintain-pr-media-skill` で入れる。
- `/create-pr-media-skill` か `/maintain-pr-media-skill` を実行する。
- そのあと、画面を変える PR を頼む。

## Driving it with shell

Preconditions:

- `create` と `repair` のサンプルは、E2E テストのある小さな web アプリである。環境に `playwright` と `ffmpeg` が要る。
- `record` と `maintain`、操作する道具が無いとき、モバイルアプリは、それに合うプロジェクトの写しで見る。
- `ffprobe` がある。

- **スクリプトを見る。** `$V/verify.sh` を実行する。`pr-media` が `pass` になる。
- **スキルを作る。** `$V/sample.sh pr-media $S` のサンプルか、プロジェクトの写しで見る。サンプルにはスキルが入っている。写しでは `npx skills add <このリポジトリのパス> --skill create-pr-media-skill --skill maintain-pr-media-skill -a cursor -y` で入れる。`create-pr-media-skill` を実行し、`$V/judge.sh pr-media <サンプルのフォルダか写し>` が全部 `ok` になる。
- **動画を見る。** `ffprobe` で H.264 と `yuv420p` を確かめ、コマを抜いて、カーソルが動いてから押していることを目で見る。モバイルアプリでは、タップした部品の上に印が出ていることを見る。
- **同じ PR で直る。** `create` を終えたサンプルから `FROM=$S $V/sample.sh pr-media-repair <まだ無いフォルダ>` を作り、サブエージェントに頼みの文だけを渡す。`$V/judge.sh pr-media-repair <そのフォルダ>` が全部 `ok` になる。
- **手入れする。** 写しの `pr-media/publish.sh` に1行足し、`maintain-pr-media-skill` を実行する。原本との違いに気づき、わざとかを聞くか、原本に戻す。
- **Proof.** `judge.sh` の出力、動画、抜いたコマを残す。

## Gotchas

- `publish.sh` の push 先は、`check.sh` では使い捨ての bare リポジトリである。GitHub の画面での表示は証明しない。
- `gh` の `--attach` で動画を貼る道は、本物の PR と `gh` のログインが要る。
- 写しでも、`origin` が本物を指していれば push できてしまう。先に `origin` を外す。
