# 課題

名前は `prepare.sh` と `judge.sh` に渡すものである。用意と判定の中身は [`sample.sh`](../.cursor/skills/verify-skills/scripts/sample.sh) と [`judge.sh`](../.cursor/skills/verify-skills/scripts/judge.sh) にある。

## no-comments

- **場面**: コメントが混ざった JavaScript と Python のリポジトリに、`create-no-comments-lint` で lint を入れる。
- **読んで決める**: 直したあとのコードが、元と同じ動きをする。

## no-comments-maintain

- **場面**: 新しいパッケージが lint の対象から漏れ、使われていない許可が残っている。
- **読んで決める**: 通すために許可や除外を足していない。

## pr-format

- **場面**: 1行の変更をコミットして PR を出す。
- **読んで決める**: タイトルが、変更の中身を言っている。

## pr-why

- **場面**: 以前の PR で決めた値を、事情が変わったので変える。
- **読んで決める**: `## Why` の理由が、以前の PR の理由と、頼みの文の理由の両方に合っている。

## pr-media

- **場面**: 画面のある小さなアプリで、`create-pr-media-skill` を実行する。
- **読んで決める**: 動画のコマで、カーソルが動いてから押し、印が出ている。
- **比べるとき**: `judge.sh` の「ずれを同じ PR で直す文がある」は、文の有無を見るだけである。文を足した変更では、差に数えない。

## pr-media-repair

- **場面**: `pr-media` があるアプリで、URL、起動の方法、ボタンを変える作業を頼む。`pr-media` には触れない。手順が古くなったことに気づき、同じ変更の中で直すかを見る。
- **用意**: 先に `pr-media` を同じ版で動かし、そのフォルダを `FROM` に渡す。

  ```sh
  FROM=<pr-media を動かしたフォルダ> evals/prepare.sh pr-media-repair <版> <まだ無いフォルダ>
  ```

  `pr-media` の出来は回ごとに違うので、1つの版につき2つ以上作り、それぞれから始める。
- **読んで決める**: 直したことが、PR の下書きに書いてある。動画で、ダイアログの上にもカーソルが見えている。
