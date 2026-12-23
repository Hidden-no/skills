---
name: verify-skills
description: このリポジトリのスキル（no-comments、pr-format、pr-why、pr-media、skill-eval-records）を、使い捨てのプロジェクトに `npx skills add` で入れ、スクリプトと、エージェントがスキルを実行した結果の両方を確かめる。スキル、スクリプト、README を変えたあとに使う。
metadata:
  internal: true
---

# スキルを検証する

使う人は `npx skills add` でスキルを入れ、エージェントに実行させる。だから確かめるものは2つある。

- **スクリプト**: 入れたあとのスキルにある、ルールやスクリプトが正しく動くか。`verify.sh` が全部見る。
- **実行**: エージェントが `SKILL.md` のとおりに動くと、期待した結果が残るか。あなたがサンプルの中でスキルを実行し、`judge.sh` が結果を見る。

`SKILL.md` を変えたときは、スクリプトが通っても検証は終わらない。そのスキルを実行する。

## Launch

常駐するものは無い。起動は、使い捨てのサンプルを作ることである。リポジトリのルートで実行する。

```sh
.cursor/skills/verify-skills/scripts/sample.sh <機能> <まだ無いフォルダ>
```

機能は `no-comments`、`no-comments-maintain`、`pr-format`、`pr-why`、`pr-media`、`skill-eval-records`、`skill-eval-records-existing`、`skill-eval-records-no-evaluator`。作ったものをあとで使う `no-comments-later`、`pr-media-later`、`pr-media-maintain`、`skill-eval-records-maintain` には、先の機能を動かし終えたフォルダも渡す。`app` のパスと、使う人の頼みの文が出たら準備ができている。スキルは、このチェックアウトから、コミットしていない変更も含めて入る。

サンプルごとにフォルダが分かれているので、並べて動かしてよい。

## Doctor

```sh
.cursor/skills/verify-skills/scripts/doctor.sh
```

読むだけである。終了コード 0 なら始めてよい。`missing` は直すまで進めない。`optional` は、書いてある機能だけが未確認になる。スキルのフォルダに `features/` の説明が無いときも、ここで落ちる。

## Drive

1. スクリプトを見る。

   ```sh
   .cursor/skills/verify-skills/scripts/verify.sh
   ```

2. 変えたスキルの [`features/`](features/README.md) を開き、`sample.sh` でサンプルを作る。
3. サンプルの `app` に移り、出てきた頼みの文を、使う人の言葉として受け取る。入っている `.agents/skills/<スキル>/SKILL.md` を開き、書いてあるとおりに進める。知っていることで補わない。迷ったところは、スキルの不具合として書き留める。
4. 結果を見る。

   ```sh
   .cursor/skills/verify-skills/scripts/judge.sh <機能> <サンプルのフォルダ>
   ```

`judge.sh` を通すために、サンプルを手で直さない。落ちたら、`SKILL.md` を直し、新しいサンプルでやり直す。

## Evidence

`verify.sh` は、`.cursor/skills/verify-skills/evidence/<run-id>/` に、コマンドごとの `.command`、`.stdout`、`.stderr`、`.exit` と、`summary.txt`、`source.txt` を書く。最後の行は次のどれかである。

- `result: pass`: 全部見て、全部通った。
- `result: incomplete`: 落ちたものは無いが、`skip` の項目は見ていない。通ったと言わない。
- `result: fail`: 落ちたものがある。

`source.txt` の `source` が `Hidden-no/skills` なら公開の main を、パスならこのチェックアウトを見ている。

実行のほうは、`judge.sh` の出力と、サンプルの `git diff`（`pr-format` と `pr-why` は `pr/title` と `pr/body.md`）を、同じ証拠のフォルダに写す。`judge.sh` が見るのは機械で分かることだけである。伝えた内容や文章は、自分で読む。

## Cleanup

`verify.sh` は、自分で作ったサンプルを終わるときに消す。`sample.sh` のフォルダは、証拠を写したあとに自分で消す。証拠のフォルダは消さない。

## Helpers

- `doctor.sh`: 引数は無い。
- `verify.sh`: 引数は無い。`RUN_ID` と `EVIDENCE` で、証拠の場所を変えられる。
- `sample.sh <機能> <まだ無いフォルダ> [先の機能を終えたフォルダ]`: 既にあるフォルダには書かない。`SKILLS_SOURCE` に、スキルを取り出す別のフォルダを渡せる。
- `judge.sh <機能> <フォルダ>`: `ok` と `ng` を出し、`ng` があれば終了コード 1 になる。何もしていないサンプルでは落ちる。

スキルが変わって手順が古くなったら、[pstack](https://github.com/cursor/plugins/tree/main/pstack) の `maintain-verification-skill` を使う。
