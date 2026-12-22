# pr-format

`npx skills add` で `pr-format` を入れると、サンプルに `check-format.sh` が置かれる。`check-format.sh` は、コミットの1行目、PR のタイトル、PR の本文の見出しの形を調べ、合わないものを出して終了コード 1 で終わる。

## Sub-features

- `install-skill` は、README の `npx skills add` でスキルを入れる。
- `commits` は、base より後のコミットの1行目を調べる。merge コミットは見ない。
- `pr` は、タイトルと、本文の `##` の見出しの名前、順、重複、空を調べる。

## How to get to it (user POV)

- プロジェクトで `npx skills add Hidden-no/skills --skill pr-format` を実行する。
- `pr-format/pr-format.md` の1行を `AGENTS.md` に貼る。
- PR のブランチで、入れた `check-format.sh` に `commits origin/main` か、`pr` とタイトルと本文のファイルを渡す。

## Driving it with shell

Preconditions:

- doctor が終了コード 0 である。

- **スキルを入れる。** 導入元が readme のときは `npx --yes skills add Hidden-no/skills --skill pr-format -a cursor -y` である。checkout のときは、ソースをリポジトリのパスに替える。終了コードは 0 である。
- **調べる。** `<skills>/pr-format/check.sh .agents/skills/pr-format` を実行する。終了コードは 0 で、`ng` の行が無い。
- **Proof.** 導入と `check.sh` の command、stdout、stderr、exit を残す。

## Gotchas

- エージェントがコミットや PR の前にスキルを使うことは、この検証では証明しない。
