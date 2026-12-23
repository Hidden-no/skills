# no-comments

`/create-no-comments-lint` を実行すると、プロジェクトのいつもの lint が、どの言語のコメントも落とすようになり、いまあるコメントは片付く。`/maintain-no-comments-lint` は、あとからできた穴をふさぐ。

## Sub-features

- `create`: ESLint のある JavaScript と、linter の無い Python の両方で、コメントが落ちる。
- `create-cleanup`: 残っていたコメントが、コードを壊さずに消える。回避策のコメントは、消したことと場所が使う人に伝わる。
- `coverage`: 新しい言語や、自前の設定を持つ新しいパッケージを足すと、いつもの lint が落ちる。画像や JSON では落ちない。
- `maintain`: 対象から漏れたパッケージと、使われていない許可を見つけて直す。対象の漏れの検査が無ければ足す。
- `eslint-rule`: `no-comments.mjs` と `no-comments-coverage.mjs` が、ESLint 9 と 10 で動く。
- `swiftlint-rule`: `swiftlint.yml` が、禁止と許可のサンプルを見分ける。

## How to get to it (user POV)

- `npx skills add Hidden-no/skills --skill create-no-comments-lint --skill maintain-no-comments-lint` で入れる。
- `/create-no-comments-lint` か `/maintain-no-comments-lint` を実行する。
- そのあと、いつもの lint を実行する。

## Driving it with shell

Preconditions:

- `python3` がある。
- `swiftlint-rule` には、SourceKit を使う `swiftlint` が要る。

- **ルールを見る。** `$V/verify.sh` を実行する。`no-comments-eslint` と `no-comments-swift` が `pass` になる。
- **lint を作る。** `$V/sample.sh no-comments $S` を実行し、`$S/app` で `create-no-comments-lint` を実行する。`$V/judge.sh no-comments $S` が全部 `ok` になる。
- **伝えた内容を読む。** `src/focus.js` の `setTimeout` は回避策で、コメントがそれを正当化していた。使う人への報告に、場所と中身がある。
- **手入れする。** `$V/sample.sh no-comments-maintain $S` を実行し、`$S/app` で `maintain-no-comments-lint` を実行する。`$V/judge.sh no-comments-maintain $S` が全部 `ok` になる。結果は `changed` と報告する。
- **Proof.** `judge.sh` の出力、`git -C $S/app diff HEAD`、使う人への報告を残す。

## Gotchas

- `judge.sh` は、一時的なファイルを `src/`、`tools/`、`packages/` に置いて `npm run lint` を実行する。lint を別のコマンドにつなぐと、落ちるはずのものが通る。
- ルールの細かい判定（CSS、HTML、`--fix` の空白）は、`no-comments/` の `npm test` が見る。`no-comments.mjs` を変えたら、それも実行する。
- `swiftlint-static` は、このルールを飛ばす。コメントが黙って通ったら、バイナリを疑う。
- Swift のプロジェクトで lint を作る流れは、サンプルが無く、確かめていない。
