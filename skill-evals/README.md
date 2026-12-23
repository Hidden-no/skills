# スキルの変更を比べる

スキルを変えたとき、その変更に意味があったかを、変更前と同じ課題で比べて確かめる。課題も判定もスキルごとに違うので、できあがったものは配らない。リポジトリに合う `evals/` を作るスキルと、それを手入れするスキルを配る。

自分でスキルを書いているリポジトリで使う。

## 導入

スキルとして入れる。

```sh
npx skills add Hidden-no/skills --skill create-skill-evals --skill maintain-skill-evals
```

全プロジェクトで使うなら `-g` を付ける。原本を直したあとは、`npx skills update` で届く。

比べ方を決める評価用のスキルは、別に要る。[pstack の Eval](https://github.com/cursor/plugins/blob/main/pstack/skills/poteto-mode/playbooks/eval.md) や [Anthropic の `skill-creator`](https://github.com/anthropics/skills/tree/main/skills/skill-creator) などである。見当たらなければ、エージェントがどれを使うかを聞く。

1. [`/create-skill-evals`](skills/create-skill-evals/SKILL.md) を1回実行する。エージェントがリポジトリのスキルを調べ、課題と判定を `evals/` に作り、`AGENTS.md` に1行を足す。
2. あとは、スキルの動きが変わる変更をするたびに、エージェントが変更前と比べ、`良くなった`、`差があるとは言えない`、`悪くなった` のどれかを `evals/results/` に残す。
3. スキルが増えたり、評価用のスキルを替えたりしたら、[`/maintain-skill-evals`](skills/maintain-skill-evals/SKILL.md) を実行する。点検だけで、変更前との比較はしない。

評価用のスキルを替えるときは、`evals/README.md` の `いま使う評価役:` の1行と、その渡し方を変える。課題と判定はそのまま使える。

要らなくなったら、`evals/` と、`AGENTS.md` の1行を消す。

できた `evals/` には、次の1つがそのまま写る。

- [`contract.md`](skills/create-skill-evals/contract.md): 評価用のスキルに渡すもの、守らせること、返してもらうもの。

## なぜか

スキルの文を足しても、エージェントの動きが変わるとは限らない。無くても同じように動く文は、読む量を増やすだけである。

比べ方をその場で組み立てると、課題も基準も毎回変わり、前の結果と並べられない。だから、課題、判定、結果はリポジトリに残す。

比べ方のほうは、どのリポジトリでも同じで、良いものがもう外にある。写すと古くなるので、約束だけを決めて外のものを使い、替えられるようにした。

結果は毎回ぶれる。数回ずつで分かるのは大きな差だけなので、CI で落とさず、PR の判断材料にする。
