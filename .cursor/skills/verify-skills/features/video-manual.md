# video-manual

`/create-video-manual` を実行すると、プロジェクトに `video-manual/` ができ、日本語の AI ナレーションが付いた操作マニュアルの動画と、目次の時間を押すと飛べるページができる。`/maintain-video-manual` は、アプリの変更でずれたセクションだけを作り直す。

## Sub-features

- `create`: プロジェクトを調べて台本を書き、動画とページを作る。
- `check`: 台本どおりに操作できないところと、画面が変わったところを、セクションごとに見つける。
- `build`: 変わったセクションだけを撮り直す。
- `player`: 1本の動画のように続けて再生でき、目次、検索、文章、リンクから場面に飛べる。
- `ask`: Artifact に置くと、AI に質問して、答えに付いた時間から場面に飛べる。
- `new`: 前に見たあとに増えた項目に NEW、作り直した項目に「更新」が付き、見終わると消える。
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

- **スクリプトを見る。** `$V/verify.sh` を実行する。`video-manual` と `video-manual-page` が `pass` になる。
- **見るページを見る。** `tools/page.html` を変えたら `video-manual/check-page.sh` を実行する。全部が `ok` になる。操作を足したら、使う人と同じ押し方の検査も足す。証拠のフォルダの `video-manual-page/` にある画像を開き、部品の重なりと文字の切れが無いことを目で見る。
- **サンプルで作る。** `$V/sample.sh video-manual $S` を実行し、`$S/app` で `create-video-manual` を実行する。`$V/judge.sh video-manual $S` が全部 `ok` になる。続きは `video-manual-maintain` で見る。
- **動画を見る。** `video-manual/.work/<id>.jpg` のコマを見て、文が言っているものが画面にあり、カーソルが押すものの上にあることを確かめる。
- **Proof.** `judge.sh` の出力と、コマの画像を残す。

## Gotchas

- 画面の検査では、関数を直接呼ばずに、ボタンを押す。再生ボタンの絵を押すと2回押したことになる不具合は、画面を押す確認では見つからなかった。
- `check-page.sh` は Chromium だけで動く。Safari と iPhone は手で確かめる。
- `ask` の答えの中身と、人ごとの記録は、Artifact に載せて手で確かめる。
- `check.sh` は音声を合成しない。`setup.mjs` と `voice.py` は、`create` を実行しないと確かめられない。
- 声の聞こえ方と読みの正しさは、人が聞かないと分からない。
- `external` のサンプルは無い。規約で許されたサイトで、手で確かめる。
- 録画には動画と同じ時間がかかる。並べて動かしすぎると、コマが飛ぶ。
