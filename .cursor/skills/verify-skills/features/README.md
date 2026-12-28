# 検証する機能

使う人から見たスキルの動きの正本である。先にこの索引を読み、変えたスキルのファイルを開く。

## Baseline preconditions

- リポジトリのルートで `doctor.sh` が終了コード 0 になる。
- サンプルは、`sample.sh` でリポジトリの外に新しく作る。使い回さない。

## Driving conventions

- コマンドの `$V` は `.cursor/skills/verify-skills/scripts`、`$S` はサンプルのフォルダである。
- スキルは、サンプルに入った `.agents/skills/` のものを読む。リポジトリの原本を読まない。
- 使う人の頼みは、`sample.sh` が出した文だけである。足りないことを、検証する側の知識で補わない。
- `$S/bin` があれば、`PATH` の先頭に足して動かす。中の `gh` は偽物で、本物の GitHub には何も出ない。
- 「頼みに無くても使われる」（`use`）は、このスキルを知らないエージェントに頼まないと証明にならない。検証の手順を読んだ自分が使っても、証明にならない。

## Proof and skip reporting

- スクリプトと実行を分けて報告する。片方が通っても、もう片方を確かめたことにしない。
- `verify.sh` の `skip` は、未確認として理由と一緒に書く。
- 作る人と確かめる人が同じエージェントなら、そう書く。

## Features

- [no-comments](no-comments.md): コメントを禁止する lint を作り、手入れする。
- [pr-format](pr-format.md): コミットと PR の形を判定する。
- [pr-tree](pr-tree.md): PR に、足した・動かした・消したファイルのツリーを載せさせる。
- [pr-review](pr-review.md): PR を規模に合わせて確かめ、見たコミットに固定した COMMENT を残し、状態ラベルを付けさせる。
- [pr-merge](pr-merge.md): レビューが終わった PR のリスクを判定し、低いものだけをマージさせる。
- [pr-stack](pr-stack.md): 大きな変更を分けて積み、向き先、並び、行数、登録、積み直しをスクリプトで決める。
- [pr-media](pr-media.md): PR に画面を載せるスキルを作り、手入れする。
- [test-design](test-design.md): 変えた動きに合うテストを、頼まれなくても選んで足し、足りているかを確かめさせる。
- [video-manual](video-manual.md): 操作マニュアルの動画とページを作り、手入れする。
