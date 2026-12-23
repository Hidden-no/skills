# 使う評価役

**いま使うもの: pstack の Eval**

替えるときは、上の1行を下の表の名前に変える。1回だけ替えるなら、頼むときに名前を言う。課題と判定は変えなくてよい。

| 名前 | 読むもの | このリポジトリでの使い方 |
|---|---|---|
| pstack の Eval | [`playbooks/eval.md`](https://github.com/cursor/plugins/blob/main/pstack/skills/poteto-mode/playbooks/eval.md) | 手順の「deterministic checks」に `judge.sh` を、「rubric」に `cases.md` の「読んで決める」を使う。 |
| skill-creator | [Anthropic の `skill-creator`](https://github.com/anthropics/skills/tree/main/skills/skill-creator) の「Running and evaluating test cases」 | 下の「skill-creator に渡す形」に写して、集計させる。 |

ほかのものを足すときは、[約束](README.md#評価役との約束)を守れるかを確かめてから、表に1行足す。

## skill-creator に渡す形

動かし終えてから、結果を次の形に写す。`evals.json`、grader、結果を見る画面（viewer）は使わない。

```text
<集計用のフォルダ>/eval-<課題>/new_skill/run-1/grading.json
<集計用のフォルダ>/eval-<課題>/old_skill/run-1/grading.json
```

- `new_skill` が変更後、`old_skill` が変更前である。集計は名前の順で引くので、`with_skill` にすると差の符号が逆になる。
- `grading.json` には `expectations`（`judge.sh` の1行ずつ。`text`、`passed`、`evidence` に元の行）と、`summary`（`passed`、`failed`、`total`、`pass_rate`）を書く。`summary` が無いと 0% になる。
- 集計は合格率の平均だけを出す。主に見る判定の回数と結論は、[約束](README.md#返してもらうもの)のとおりに自分で書く。
