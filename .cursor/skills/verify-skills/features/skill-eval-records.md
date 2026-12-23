# skill-eval-records

`/create-skill-eval-records` を実行すると、リポジトリのスキルに合う課題と判定が `evals/` にでき、評価の結果もそこに残る。評価そのものは、入っている評価用のスキルに任せる。見当たらなければ、作らずに使う人に聞く。`/maintain-skill-eval-records` は、あとからできたずれを直す。

## Sub-features

- `create`: スキルごとの課題、用意と判定、約束の写し、評価役の指定ができる。
- `no-evaluator`: 評価用のスキルが見当たらないとき、`evals/` を作らず、比べ方も自分で書かず、どれを使うかを聞く。
- `compare`: できた `evals/` を使って、評価役が変更前と変更後を比べられる。
- `maintain`: 課題の無いスキル、約束の写しの古さ、動かなくなった用意と判定を見つけて直す。評価役が見当たらない定期実行では、そこだけ `blocked` にし、残りは続ける。

## How to get to it (user POV)

- `npx skills add Hidden-no/skills --skill create-skill-eval-records --skill maintain-skill-eval-records` で入れる。
- `/create-skill-eval-records` か `/maintain-skill-eval-records` を実行する。
- そのあと、スキルを変える作業を頼む。

## Driving it with shell

Preconditions:

- `doctor.sh` が終了コード 0 になる。
- `compare` には、サブエージェントを起動できる環境が要る。

- **evals を作る。** `$V/sample.sh skill-eval-records $S` を実行し、`$S/app` で `create-skill-eval-records` を実行する。`$V/judge.sh skill-eval-records $S` が全部 `ok` になる。
- **できた用意と判定を動かす。** `$S/app/evals/README.md` のコマンドで課題を1つ用意し、何もせずに判定する。`ng` が出て落ちる。
- **前からある道具があるとき。** `skill-eval-records-existing` で同じように動かす。前からある点検が落ちず、前からあるサンプル作りが使われる。
- **評価役が無いとき。** `$V/sample.sh skill-eval-records-no-evaluator $S` を実行し、同じように動かす。最後の返事を `$S/reply.md` に写す。`$V/judge.sh skill-eval-records-no-evaluator $S` が全部 `ok` になる。
- **比べる。** `create` のあと、`skills/release-note/SKILL.md` の「内部の直しは書かない」を消してコミットし、`evals/README.md` の頼み方で前後を比べる。`evals/results/` に、約束どおりの結果が残る。
- **手入れする。** `create` のあと、`contract.md` の1行を消し、`skills/` に別のスキルを足してコミットし、`maintain-skill-eval-records` を実行する。写しが戻り、足したスキルの課題ができ、`changed` と報告する。
- **Proof.** `judge.sh` の出力、`git -C $S/app diff HEAD`、使う人への報告を残す。

## Gotchas

- 評価役は、ユーザーの置き場所とプラグインからも探す。手元に pstack や `skill-creator` が入っていると、`no-evaluator` のサンプルでもそれが見つかる。無い環境で動かす。
- `judge.sh` は、課題の良し悪しを見ない。頼みの文と判定を自分で読む。
