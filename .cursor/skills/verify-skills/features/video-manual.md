# video-manual

`/create-video-manual` を実行すると、プロジェクトに `video-manual/` ができ、日本語の AI ナレーションが付いた操作マニュアルの動画と、目次の時間を押すと飛べるページができる。`/maintain-video-manual` は、アプリの変更でずれたセクションだけを作り直す。

## Sub-features

- `create`: プロジェクトを調べて台本を書き、動画とページを作る。
- `check`: 台本どおりに操作できないところと、画面が変わったところを、セクションごとに見つける。
- `build`: 変わったセクションだけを撮り直す。
- `player`: 目次の時間を押すと、そのセクションに飛ぶ。
- `external`: ソースコードの無い外部のサイトを、規約とログインの決まりを守って撮る。
- `maintain`: 今の画面に合わない台本を直し、動画を作り直す。

## How to get to it (user POV)

- `npx skills add Hidden-no/skills --skill create-video-manual --skill maintain-video-manual` で入れる。
- `/create-video-manual` か `/maintain-video-manual` を実行する。
- `video-manual/site/index.html` を開く。

## Driving it with shell

Preconditions:

- `ffmpeg` と、全体に入れた `playwright` がある。
- `create` と `maintain` には、音声の道具を取りに行けるネットワークと、Python 3.10 以上か `uv` が要る。

- **スクリプトを見る。** `$V/verify.sh` を実行する。`video-manual` が `pass` になる。
- **サンプルで作る。** `$V/sample.sh video-manual $S` を実行し、`$S/app` で `create-video-manual` を実行する。`$V/judge.sh video-manual $S` が全部 `ok` になる。続きは `video-manual-maintain` で見る。
- **動画を見る。** `video-manual/.work/<id>.jpg` のコマを見て、文が言っているものが画面にあり、カーソルが押すものの上にあることを確かめる。
- **Proof.** `judge.sh` の出力と、コマの画像を残す。

## Gotchas

- `check.sh` は音声を合成しない。`setup.mjs` と `voice.py` は、`create` を実行しないと確かめられない。
- 声の聞こえ方と読みの正しさは、人が聞かないと分からない。
- `external` のサンプルは無い。規約で許されたサイトで、手で確かめる。
- 録画には動画と同じ時間がかかる。並べて動かしすぎると、コマが飛ぶ。
