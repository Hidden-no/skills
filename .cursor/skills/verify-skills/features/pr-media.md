# pr-media

`npx skills add` で `create-pr-media-skill` と `maintain-pr-media-skill` を入れると、サンプルにスキルが置かれる。`create-pr-media-skill` の `publish.sh` は、画像を足すコミットと消すコミットを push し、本文に貼る画像の行と、リンクの行を出す。

## Sub-features

- `install-skill` は、README の `npx skills add` で2つのスキルを入れる。
- `publish` は、作業中の変更に触らずに画像を載せ、本文に貼る行を出す。
- `refuse` は、main、無いファイル、既にある `.github/pr-media` のとき、push せずに失敗する。

## How to get to it (user POV)

- プロジェクトで `npx skills add Hidden-no/skills --skill create-pr-media-skill --skill maintain-pr-media-skill` を実行する。
- `/create-pr-media-skill` を実行し、プロジェクトに `pr-media` スキルを作らせる。
- PR のブランチで、`pr-media` に写った `publish.sh` に題とファイルを渡す。

## Driving it with shell

Preconditions:

- doctor が終了コード 0 である。

- **スキルを入れる。** 導入元が readme のときは `npx --yes skills add Hidden-no/skills --skill create-pr-media-skill --skill maintain-pr-media-skill -a cursor -y` である。checkout のときは、ソースをリポジトリのパスに替える。終了コードは 0 である。
- **載せる。** `<skills>/pr-media/check.sh .agents/skills/create-pr-media-skill` を実行する。終了コードは 0 で、`ng` の行が無い。
- **Proof.** 導入と `check.sh` の command、stdout、stderr、exit を残す。

## Gotchas

- `gh` の `--attach` で動画を貼る道は、この検証では動かない。本物の PR と `gh` のログインが要る。
- `check.sh` の push 先は、使い捨ての bare リポジトリである。GitHub の画面での表示は証明しない。
- エージェントが `pr-media` スキルを作る流れと、手入れする流れは、この検証では動かない。スキルの文や `cursor.js` を変えたら、画面のあるプロジェクトの写しで実行し、動画のコマを目で見る。
