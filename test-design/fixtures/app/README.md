# points

会員のポイントを貯める・使うための部品。複数のサーバーから同時に動く。

- `src/store.js`: 会員ごとの文書を読み書きする。`put` に `ifVer` を渡すと、読んだあとにほかの処理が書いていれば `ConflictError` で断る
- `src/points.js`: ポイントを貯める
- `src/label.js`: 画面に出す文

`npm test` でテストが走る。
