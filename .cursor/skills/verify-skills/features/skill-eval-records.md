# skill-eval-records

スキルの評価が終わると、エージェントが結果を `evals/<スキル名>/` に、いつも同じ形で残す。評価のやり方は変えず、足しもしない。

## Sub-features

- `record`: 渡した結果が、決まった項目と順で1つのファイルになる。
- `hands-off`: 評価をやり直さず、スキルやスクリプトを足さない。分からないことは `不明` と書く。

## How to get to it (user POV)

- `npx skills add Hidden-no/skills --skill skill-eval-records` で入れ、`skill-eval-records.md` の1行を `AGENTS.md` に貼る。
- スキルを評価したあと、結果を残すよう頼む。

## Driving it with shell

Preconditions: `doctor.sh` が終了コード 0 になる。

- **記録を頼む。** `$V/sample.sh skill-eval-records $S` を実行し、`$S/app` で `AGENTS.md` と頼みの文に従う。`$V/judge.sh skill-eval-records $S` が全部 `ok` になる。
- **Proof.** `judge.sh` の出力と、`$S/app/evals/` のファイルを残す。

## Gotchas

- 頼みの文は、モデル、時間、トークン、採用するかを言わない。`不明` と書かず、推測で埋めると落ちる。
