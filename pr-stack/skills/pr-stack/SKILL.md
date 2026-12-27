---
name: pr-stack
description: PR を出すとき、または大きな変更を複数の PR に分けて積むときに使う。向き先の base、スタックの並び、400 行を超えるかをスクリプトで測り、隣接する PR を GitHub のスタックへ登録する。
---

# PR を積む

判断の原則は [PR を積む](https://github.com/Hidden-no/sho/blob/main/principles/pr-stack.md) にある。base、並び、行数、登録は、このスキルのフォルダのスクリプトが決める。

リポジトリの中で実行する。

```sh
<このスキルのフォルダ>/base.sh
<このスキルのフォルダ>/size.sh
<このスキルのフォルダ>/chain.sh <番号>
<このスキルのフォルダ>/ensure.sh <下の番号> <上の番号>...
```

`size.sh` の `over` が 1 なら、変更を分けて積む。分けられないときだけ、PR の本文の `## Scope` に、分けられない理由を書く。

積んだ PR は、下から順にマージする。下の PR を直したら、その直しを上のブランチへ取り込む。

`ensure.sh` は、隣り合う PR で上の `base.ref` が下の `head.ref` と違うと失敗する。`--dry-run` は登録せずに予定だけ出す。
