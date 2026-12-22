---
name: pr-format
description: コミットするとき、PR を出すとき、PR のタイトルや本文を直すときに使う。コミットの1行目、PR のタイトル、PR の本文の見出しの形を、スクリプトで調べる。
---

# コミットと PR の形

コミットの1行目と PR のタイトルは、`type(scope): subject` の形にする。type は `feat`・`fix`・`perf`・`docs`・`refactor`・`test`・`chore` のどれかで、`(scope)` は省ける。

PR の本文の `##` の見出しは、次の中から書くことがあるものだけを、この順に使う。`#` は使わない。`###` から下は自由である。

`## Why`、`## What changed`、`## Scope`、`## Tradeoffs`、`## Blast Radius`、`## Verification`

形は、このスキルのフォルダにある `check-format.sh` が判定する。リポジトリの中で実行し、終了コードが 0 になるまで直す。

push する前に、コミットを調べる。引数は PR の向き先にする（`origin/main`、`origin/develop` など）。

```sh
<このスキルのフォルダ>/check-format.sh commits origin/main
```

PR を作る前と、タイトルか本文を直す前に、GitHub に渡すタイトルと本文をそのまま調べる。本文のファイルは、リポジトリの外に置く。

```sh
<このスキルのフォルダ>/check-format.sh pr "<タイトル>" <本文のファイル>
```

もう push したコミットが形に合わないときは、履歴を書き換えてよいかをリポジトリの決まりで確かめる。書き換えられなければ、そのコミットを PR に書いて残す。
