# 検証する機能

使う人から見たスキルの動きの正本である。先にこの索引を読み、変えたスキルのファイルを開く。

## Baseline preconditions

- リポジトリのルートで `doctor.sh` が終了コード 0 になる。
- サンプルは、`sample.sh` でリポジトリの外に新しく作る。使い回さない。

## Driving conventions

- コマンドの `$V` は `.cursor/skills/verify-skills/scripts`、`$S` はサンプルのフォルダである。
- スキルは、サンプルに入った `.agents/skills/` のものを読む。リポジトリの原本を読まない。
- 使う人の頼みは、`sample.sh` が出した文だけである。足りないことを、検証する側の知識で補わない。

## Proof and skip reporting

- スクリプトと実行を分けて報告する。片方が通っても、もう片方を確かめたことにしない。
- `verify.sh` の `skip` は、未確認として理由と一緒に書く。
- 作る人と確かめる人が同じエージェントなら、そう書く。

## Feature entry contract

見出しのあとに、使う人から見た動きを1段落で書く。そのあとの H2 は、`Sub-features`、`How to get to it (user POV)`、`Driving it with shell`、`Gotchas` の4つを、この順に置く。

## Features

- [no-comments](no-comments.md): コメントを禁止する lint を作り、手入れする。
- [pr-format](pr-format.md): コミットと PR の形を判定する。
- [pr-why](pr-why.md): 以前の判断を変える PR に、理由を書かせる。
- [pr-media](pr-media.md): PR に画面を載せるスキルを作り、手入れする。
- [skill-eval-records](skill-eval-records.md): スキルの評価に使う課題、判定、結果を残す `evals/` を作り、手入れする。
