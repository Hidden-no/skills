# pr-why

`npx skills add` で `pr-why` を入れると、サンプルにスキルが置かれる。`related-prs.sh` は、消した行または書き換えた行を入れたコミットを出し、足しただけの変更では何も出さない。古い日付の行を変えても出す。

## Sub-features

- `install-skill` は、README の `npx skills add` で `pr-why` を入れ、`AGENTS.md` に1行を貼る。
- `add-only` は、行を足しただけのブランチで、スクリプトの出力が空である。
- `rewrite-old` は、2020年の行を書き換えたブランチで、その行を入れたマージを出す。
- `subdir` は、リポジトリの下のフォルダから実行しても、`rewrite-old` と同じマージを出す。
- `base-ahead` は、ブランチを切ったあとに `main` が先に進んでも、`rewrite-old` と同じマージを出す。

## How to get to it (user POV)

- プロジェクトで `npx skills add Hidden-no/skills --skill pr-why` を実行する。
- `pr-why/pr-why.md` の1行を、利用側の `AGENTS.md` に貼る。
- リポジトリの中で、入れたスキルの `related-prs.sh` に、PR の向き先（`origin/main`）を渡す。

## Driving it with shell

Preconditions:

- doctor が終了コード 0 である。
- サンプルは空の git リポジトリで、このリポジトリの外にある。
- サンプルの local の `commit.gpgsign` は false である。`user.name` は `verify`、`user.email` は `verify@example.invalid` である。

- **履歴を作る。** `main` に `README.md` をコミットする。ブランチ `old-decision` で `decision.txt` に `keep this decision` を書き、author date と committer date を `2020-01-15T00:00:00Z` にしてコミットする。`main` へ `--no-ff` でマージする。メッセージは `Merge pull request #7 from example/old-decision` である。`refs/remotes/origin/main` を、そのマージに合わせる。
- **足し算のブランチを作る。** `add-only` で `decision.txt` の末尾に `added only` を足してコミットする。既存の行は残す。
- **書き換えのブランチを作る。** `rewrite` で `decision.txt` を `replaced the decision` だけにしてコミットする。
- **スキルを入れる。** `main` に戻してから実行する。導入元が readme のときは `npx --yes skills add Hidden-no/skills --skill pr-why -a cursor -y` である。checkout のときは、ソースをリポジトリのパスに替える。終了コードは 0 である。`.agents/skills/pr-why/related-prs.sh` が実行できる。
- **1行を貼る。** `pr-why/pr-why.md` を、サンプルの `AGENTS.md` にコピーする。2つのファイルは一致する。
- **足し算では何も出ない。** `add-only` をチェックアウトし、`.agents/skills/pr-why/related-prs.sh origin/main` を実行する。終了コードは 0 である。標準出力も標準エラーも空である。
- **古い行の書き換えは PR を出す。** `rewrite` をチェックアウトし、同じスクリプトを実行する。終了コードは 0 である。標準出力に `Merge pull request #7 from example/old-decision` がある。`git log -1 --format=%cI old-decision` は `2020-01-15` で始まる。
- **下のフォルダからでも同じ PR を出す。** `rewrite` のまま、`sub` フォルダの中から同じスクリプトを実行する。終了コードは 0 で、標準出力は書き換えのときと同じである。
- **main が先に進んでも同じ PR を出す。** `main` で `decision.txt` の先頭に3行を足し、`docs: add lines above (#8)` でコミットして、`refs/remotes/origin/main` を合わせる。`rewrite` に戻って同じスクリプトを実行する。終了コードは 0 で、標準出力は書き換えのときと同じである。
- **Proof.** 導入、足し算、書き換え、下のフォルダ、先に進んだ main、古いコミットの日付の command、stdout、stderr、exit を残す。空の出力は、失敗ではなく、足し算の証明である。

## Gotchas

- `-y` と `-a cursor` が無いと、スキルの導入は確認で止まる。ソースと `--skill pr-why` は README のままである。
- スクリプトは、サンプルの git リポジトリの中で実行する。このリポジトリの中で実行すると、別の履歴を見る。
- 足しただけの差分は、出力が空で終了コード 0 である。空であることを、未実行と書かない。
- 日付では区切らない。`old-decision` が 2020年でも、書き換えの出力に #7 が出る。
- グローバルな `commit.gpgsign` が true だと、サンプルのコミットが署名を求めて止まる。サンプルの local 設定だけを false にする。
- 導入が書いたファイルは、ブランチをチェックアウトしても残る未追跡ファイルである。コミットしない。
