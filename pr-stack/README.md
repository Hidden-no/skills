# PR を積む

大きな変更を小さな PR に分けて積み、向き先の base、スタックの並び、レビュー対象の行数、スタックへの登録、下の PR が直った・マージされたあとの積み直しをスクリプトで決める。手順とスクリプトは `pr-stack` スキルに置き、プロジェクトには `AGENTS.md` の1行だけを置く。

## 導入

スキルとして入れる。

```sh
npx skills add Hidden-no/skills --skill pr-stack
```

全プロジェクトで使うなら `-g` を付ける。原本を直したあとは、`npx skills update` で届く。

[`pr-stack.md`](pr-stack.md) の1行を、利用側の `AGENTS.md` に貼る。

スキルの本体は [`skills/pr-stack/SKILL.md`](skills/pr-stack/SKILL.md)。base は [`base.sh`](skills/pr-stack/base.sh)、並びは [`chain.sh`](skills/pr-stack/chain.sh)、登録は [`ensure.sh`](skills/pr-stack/ensure.sh)、行数は [`size.sh`](skills/pr-stack/size.sh)、積み直しは [`restack.sh`](skills/pr-stack/restack.sh) がする。行数を測るのに要るのは `git`、PR とスタックを読む・登録する・積み直すには `gh` が要る。

## 何をするか

- 今のブランチに PR があればその向き先、無ければリポジトリのデフォルトブランチを返す。`gh pr view` の失敗は、PR が無いとき以外は失敗にする
- 指定した PR を含むスタックを、GitHub Stacks API があればそれで、無ければ開いている PR の `base.ref` と `head.ref` を優先して辿り、下から出す
- 隣り合う PR の向き先がつながっているかを見てから、スタックを作るか、既存のスタックへ足す。読めない PR では登録しない。同じ登録は繰り返しても状態を変えない
- `pr-review` の `measure.sh` と同じ除外で、向き先からの追加と削除の行数を数え、400 行を超えたかを終了コードで示す。向き先は `origin/<base>` があればそれを先に使う。PR が無い上の枝では、より近い下の枝を推定する
- スタックを下から見て、下の PR がマージ済みか閉じていれば残っている下の open PR かデフォルトブランチへ向き先を付け替え、足りない base を通常の merge で取り込む。rebase と force-push はしない。コンフリクトなら abort して落とす。同じ実行は繰り返しても状態を変えない

## なぜか

一度に大きな差分を出すと、レビューが滞る（[人が見る前提を捨てる](https://github.com/Hidden-no/sho/blob/main/principles/drop-the-review-assumption.md)）。向き先、並び、行数、登録、積み直しは機械で決まるので、スクリプトが決める（[ハーネス原則](https://github.com/Hidden-no/sho/blob/main/principles/harness.md) 3、4）。分け方と積む順番の判断は [PR を積む](https://github.com/Hidden-no/sho/blob/main/principles/pr-stack.md) にある。

## 確認

このディレクトリで `./check.sh`。`base.sh`、`chain.sh`、`ensure.sh`、`size.sh`、`restack.sh` を、偽の `gh` と使い捨てのリポジトリで動かす。引数にスキルのフォルダを渡すと、入れたあとのスキルを見る。
