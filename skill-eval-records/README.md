# スキルの評価を残す

スキルの変更を毎回同じ条件で評価できるように、課題、合否の判定、結果をリポジトリの `evals/` に残す。ここのスキルは評価をしない。評価そのものは、外の評価用のスキルに任せる。

課題も判定もスキルごとに違うので、できあがったものは配らない。リポジトリに合う `evals/` を作るスキルと、それを手入れするスキルを配る。

自分でスキルを書いているリポジトリで使う。

## 導入

スキルとして入れる。

```sh
npx skills add Hidden-no/skills --skill create-skill-eval-records --skill maintain-skill-eval-records
```

全プロジェクトで使うなら `-g` を付ける。原本を直したあとは、`npx skills update` で届く。

評価をするスキルは、別に要る。[pstack の Eval](https://github.com/cursor/plugins/blob/main/pstack/skills/poteto-mode/playbooks/eval.md) や [Anthropic の `skill-creator`](https://github.com/anthropics/skills/tree/main/skills/skill-creator) などである。見当たらなければ、エージェントがどれを使うかを聞く。

1. [`/create-skill-eval-records`](skills/create-skill-eval-records/SKILL.md) を1回実行する。エージェントがリポジトリのスキルを調べ、課題と判定を `evals/` に作り、`AGENTS.md` に1行を足す。
2. あとは、スキルの動きが変わる変更をするたびに、エージェントが評価用のスキルで変更前と比べ、`良くなった`、`差があるとは言えない`、`悪くなった` のどれかを `evals/results/` に残す。
3. スキルが増えたり、評価用のスキルを替えたりしたら、[`/maintain-skill-eval-records`](skills/maintain-skill-eval-records/SKILL.md) を実行する。`evals/` の点検だけで、スキルの評価はしない。

評価用のスキルを替えるときは、`evals/README.md` の `いま使う評価役:` の1行と、その渡し方を変える。課題と判定はそのまま使える。

要らなくなったら、`evals/` と、`AGENTS.md` の1行を消す。

できた `evals/` には、次の1つがそのまま写る。

- [`contract.md`](skills/create-skill-eval-records/contract.md): 評価用のスキルに渡すもの、守らせること、返してもらうもの。

## なぜか

スキルの文を足しても、エージェントの動きが変わるとは限らない。無くても同じように動く文は、読む量を増やすだけである。

比べ方をその場で組み立てると、課題も基準も毎回変わり、前の結果と並べられない。だから、課題、判定、結果はリポジトリに残す。

比べ方のほうは、どのリポジトリでも同じで、良いものがもう外にある。写すと古くなるので、約束だけを決めて外のものを使い、替えられるようにした。

結果は毎回ぶれる。数回ずつで分かるのは大きな差だけなので、CI で落とさず、PR の判断材料にする。
