# スキルの評価を記録する

スキルを評価した結果を、いつも同じ形でリポジトリの `evals/<スキル名>/` に残させる。記録だけをし、評価のやり方には口を出さない。評価は、[pstack の Eval](https://github.com/cursor/plugins/blob/main/pstack/skills/poteto-mode/playbooks/eval.md) や [Anthropic の `skill-creator`](https://github.com/anthropics/skills/tree/main/skills/skill-creator) など、好きなものでする。

## 導入

スキルとして入れる。

```sh
npx skills add Hidden-no/skills --skill skill-eval-records
```

全プロジェクトで使うなら `-g` を付ける。原本を直したあとは、`npx skills update` で届く。

[`skill-eval-records.md`](skill-eval-records.md) の1行を、利用側の `AGENTS.md` に貼る。

要らなくなったら、`evals/`、`AGENTS.md` の1行、入れたスキルを消す。記録をスキルのフォルダの中に置かないのは、`npx skills update` でフォルダごと入れ替わり、記録が消えるからである。

スキルの本体は [`skills/skill-eval-records/SKILL.md`](skills/skill-eval-records/SKILL.md)。記録の形もここにある。

## なぜか

評価の道具ごとに結果の形が違うと、前の結果と並べて読めない。形だけを揃えれば、道具は自由に選べて、あとから替えられる。

以前の `create-skill-eval-records` と `maintain-skill-eval-records` は、課題、判定、比べ方の決まりまで `evals/` に作っていた。評価する側の仕事と重なるので、やめた。
