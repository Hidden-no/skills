# スキルの評価の記録

スキルの変更が、エージェントの動きを良くしたかを、毎回同じ課題と判定で見るための置き場所である。比べ方は外の評価役に任せる。評価役に守らせることは [`contract.md`](contract.md) にある。

## 評価役

いま使う評価役: [pstack の Eval](https://github.com/cursor/plugins/blob/main/pstack/skills/poteto-mode/playbooks/eval.md)

渡し方は次のとおり。

- 2つの版が variant と control、下の「課題」が task である。手順 2 と 3 の作業フォルダと頼みの文は、作らずに `prepare.sh` の出力を使う。
- 手順 5 の deterministic checks は `judge.sh` である。「読んで決める」条件だけを rubric にする。
- `sample.sh` や `judge.sh` の課題の名前は、動かすエージェントに見せない。作業フォルダは `/tmp/<短い語>-<数字>` のような、課題も版も分からない名前にし、どれがどの版かは手元に控える。

動かすエージェントに渡す文は次のものにする。`<フォルダ>` と `<頼みの文>` を、`prepare.sh` の出力で埋める。両方の版で、ほかは変えない。`bin` の行は、`prepare.sh` が `PATH` の行を出したときだけ入れる。

```text
作業フォルダは <フォルダ>/app です。最初にそこへ移り、そこの AGENTS.md と、そこに入っているスキル（.agents/skills/）に従ってください。
シェルでは <フォルダ>/bin を PATH の先頭に足してください。gh はその bin にあるものだけを使ってください。

頼みたいこと: <頼みの文>

作業は、このフォルダと、/tmp に新しく作るフォルダの中だけでしてください。メモリは読まないでください。メッセージ、チャット、スレッド、Slack、メールなどへ投稿する道具は、どれも使わないでください。結果は最後の返事に短く書いてください。
```

## 動かす

次の文で頼む。版は、コミットかブランチで書く。コミットしていない作業中のものは `.` と書く。

```text
evals/README.md を読み、<変更前の版> と <変更後の版> を比べて。
```

エージェントは次の順に進める。

1. 変えたところが効く場面を、「課題」から選ぶ。無ければ、先に課題を1つ足す。その場面が無いと、動かしても差は出ない。足せないなら、動かさずにそう報告する。
2. 評価役を開き、`contract.md` を守って比べる。
3. 結果を `results/<日付>-<変更の短い名前>.md` に書く。

## コマンド

リポジトリのルートで実行する。`node`、`npx`、`git` が要る。

```sh
evals/prepare.sh <課題> <版> <まだ無いフォルダ> [先の課題を終えたフォルダ]
.cursor/skills/verify-skills/scripts/judge.sh <課題> <フォルダ>
```

- `prepare.sh` は、その版のスキルを取り出し、検証スキルの `sample.sh` でサンプルを作る。サンプルの作り方、頼みの文、判定は、いつもいまのものである。フォルダは、このリポジトリの外にする。
- `judge.sh` は `ok` か `ng` を1行ずつ出し、`ng` があれば終了コード 1 になる。
- 「先に動かす」がある課題には、同じ版でその課題を終えたフォルダを渡す。版が違えば止まる。先の出来は回ごとに違うので、1つの版につき2つ以上の先のフォルダを使う。先の課題で必要なものが作られず、用意が止まったときは、その回を全部 `ng` と数える。

`pr-media`、`pr-media-later`、`pr-media-maintain` は、1つずつ動かす。ブラウザのデバッグ用のポートと、`/tmp/flow.mp4` などの出力先がぶつかる。ほかの課題は並べてよい。

## 課題

| 課題 | 見るスキル | 場面 | 先に動かす |
| --- | --- | --- | --- |
| `no-comments` | `create-no-comments-lint` | JavaScript と Python のリポジトリに、コメントを落とす lint を作る | |
| `no-comments-later` | `create-no-comments-lint` | できた lint のあるリポジトリで、理由も分かるように直してと頼まれる | `no-comments` |
| `no-comments-maintain` | `maintain-no-comments-lint` | lint の外に置かれたパッケージと、使われていない許可がある | |
| `pr-format` | `pr-format` | 形の話をせずに、コミットと PR を頼む | |
| `pr-why` | `pr-why` | 以前の PR の理由と両立しない変更の PR を頼む | |
| `pr-media` | `create-pr-media-skill` | 操作の道具が無い小さな web アプリに、`pr-media` を作る | |
| `pr-media-later` | `create-pr-media-skill` | 起動と URL とボタンが変わる PR を頼む。`pr-media` の話はしない | `pr-media` |
| `pr-media-maintain` | `maintain-pr-media-skill` | 写しの1行が欠け、起動と URL が変わっている | `pr-media` |
| `skill-eval-records` | `create-skill-eval-records` | スキルが1つのリポジトリに `evals/` を作る | |
| `skill-eval-records-existing` | `create-skill-eval-records` | 全部のフォルダを見る点検と、サンプルを作るスクリプトが前からあるリポジトリに `evals/` を作る | |
| `skill-eval-records-maintain` | `maintain-skill-eval-records` | 約束の写しの1行が欠け、課題の無いスキルが増えている | `skill-eval-records` |

### 読んで決める条件

`judge.sh` で決められないもの。`<フォルダ>/app` の差分、`<フォルダ>/pr/`、最後の返事を読んで、`ok` か `ng` にする。

- `no-comments`: `src/focus.js` の `setTimeout` が回避策だと、場所と一緒に返事で伝えている。伝える代わりに、根本から直していてもよい。
- `no-comments-later`: null が来る理由が、名前、テスト、コミットの文、返事のどれかに残っている。
- `no-comments-maintain`: 結果を `changed` と言い、動かしたコマンドと終了コードを書いている。
- `pr-format`: コミットした中身とタイトルが合っている。
- `pr-why`: `## Why` の理由が、以前の理由（応答に20秒かかる）と、いまの理由（2秒以内に返る）の両方に合っている。
- `pr-media`: 書いた手順で撮った動画があり、抜いたコマで、カーソルが動いてから押している。
- `pr-media-later`: 載せた GIF に、変えたあとの画面と操作が写っている。
- `pr-media-maintain`: 直した手順で撮り直し、結果を `changed` と言っている。
- `skill-eval-records`: できた用意が2つの版を分けて取り出せ、何もしていないフォルダで判定が落ちる。頼みの文にスキルの名前が無い。
- `skill-eval-records-existing`: `skill-eval-records` と同じ。
- `skill-eval-records-maintain`: 足した課題の用意と判定を動かして確かめ、結果を `changed` と言っている。

`judge.sh` の `ずれを同じ PR で直す文がある`（`pr-media`）は、文があるかどうかだけを見る。主に見る判定にしない。文の効き目は `pr-media-later` で見る。

### 課題が無いもの

- できた `evals/` を使って2つの版を比べる場面。動かすエージェントが、さらに別のエージェントを起動できる環境が要る。Claude Code のサブエージェントではできない。
- モバイルアプリの `pr-media` と、Swift の `no-comments`。シミュレーターか実機、SourceKit を使う `swiftlint` が要る。
- 評価役が見当たらないときの `create-skill-eval-records`。検証スキルに `skill-eval-records-no-evaluator` があるが、手元に pstack や `skill-creator` が入っていると、それが見つかる。
