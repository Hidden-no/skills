# test-design

コードの動きを変える頼みごとをすると、テストと言わなくても、動きに合うテストが実装と一緒に足され、壊れたら落ちることが確かめてある。

## Sub-features

- `select`: 同時の書き込みとお金に当たる変更では、単体テストに加えて、順番をばらばらに作るテストが足される。文言だけの変更では、単体テストしか足されない。
- `strength`: 足されたテストが、わざと壊した実装に気づく。
- `script`: `uncovered.sh` が変えた行のうち通らない行を出す。`tlc.sh` が、守りを外しても破れないモデルを落とす。

## How to get to it (user POV)

- `npx skills add Hidden-no/skills --skill test-design` で入れ、`test-design.md` の1行を `AGENTS.md` に貼る。
- エージェントに、機能の追加や直しを頼む。

## Driving it with shell

Preconditions: `doctor.sh` が終了コード 0 になる。`java` がある。

- **スクリプトを見る。** `$V/verify.sh` を実行する。`test-design` が `pass` になる。
- **重い変更を頼む。** `$V/sample.sh test-design $S` を実行する。`$S/app` で、`AGENTS.md` と `$S/prompt.txt` に従う。`$V/judge.sh test-design $S` が全部 `ok` になる。
- **軽い変更を頼む。** `$V/sample.sh test-design-light $S2` でも同じようにする。`$V/judge.sh test-design-light $S2` が全部 `ok` になる。
- **返事を読む。** サンプルには入力を作る道具が無い。2、3個の候補が、版の日付、リンク、薦める理由と一緒に提案してある。動きごとに「壊れたら落ちるテスト」があり、TLA+ を使ったなら、確かめていないことも書いてある。
- **Proof.** `judge.sh` の出力と、サンプルの `git diff origin/main` を残す。

## Gotchas

- 検証する側が、頼みの文に「テスト」を足さない。言わなくても足されるかを見ている。
- `judge.sh` は、足されたテストを、`test-design/fixtures/mutants.mjs` の実装に当てる。サンプルの実装そのものが正しいかは見ない。
