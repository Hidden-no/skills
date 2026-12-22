---
name: verify-skills
description: Hidden-no/skills の plugin（no-comments、pr-why、pr-media、pr-format）を、使い捨てのサンプルへ各 README の手順で入れ、シェルから lint とスクリプトの効き目を確かめる。UI は無い。plugin を変えたあとに使う。
metadata:
  internal: true
---

# Hidden-no/skills を検証する

このリポジトリの表面は、プロジェクトへ埋め込んで使う plugin である。サーバは無い。検証は、空のディレクトリへ README の手順で入れ、コメントの lint と、スキルのスクリプトを実行し、終了コードと出力を残す。

対象は次の4つだけである。

- `no-comments`
- `pr-why`
- `pr-media`
- `pr-format`

マップは `features/` にある。1 plugin が 1 ファイルである。

## Launch

起動は、使い捨てのサンプルを空のディレクトリに作ることである。常駐プロセスは残さない。

リポジトリのルートで次を実行する。

```sh
.cursor/skills/verify-skills/scripts/verify.sh
```

準備ができた状態は、doctor が終了コード 0 で、サンプルの中で次が返ることである。

- `pnpm exec eslint --version` が返る（サンプルに ESLint を入れたあと）
- `swiftlint version` が返る
- 入れた `related-prs.sh` が実行できる

`verify.sh` はサンプルを `/tmp/verify-skills-$RUN_ID` に作る。`RUN_ID` の既定は UTC の時刻と PID である。同じ検証を重ねてもディレクトリは共有しない。このリポジトリの作業ツリーには入れない。

`origin/main` と `no-comments`、`pr-why`、`pr-media`、`pr-format` の差分が空なら、導入元は README の公開コマンドである。差分があるときは、その公開コマンドは main を入れてしまい、このチェックアウトを証明しない。そのときは導入元だけをチェックアウトに替える。形は README のままである。

- no-comments: `npx --yes skills add "$ROOT" --skill create-no-comments-lint --skill maintain-no-comments-lint -a cursor -y`
- pr-why: `npx --yes skills add "$ROOT" --skill pr-why -a cursor -y`
- pr-media: `npx --yes skills add "$ROOT" --skill create-pr-media-skill --skill maintain-pr-media-skill -a cursor -y`
- pr-format: `npx --yes skills add "$ROOT" --skill pr-format -a cursor -y`

## Doctor

読むだけである。サンプルは作らない。

```sh
.cursor/skills/verify-skills/scripts/doctor.sh
```

終了コード 0 のときだけ、その環境で drive してよい。次が揃っていることを見る。

- `git`、`node`、`pnpm`、`npx`、`swift`、`swiftlint` が PATH にある
- `swift --version` と `swiftlint version` が返る
- 上の4 plugin の README と、導入に使うファイルがある

`swiftlint` は SourceKit を使うバイナリである。`swiftlint-static` は `match_kinds` を飛ばすか、落ちる。Linux では `swift` が同じ PATH から見え、ツールチェインの `libsourcekitdInProc.so` を読めること。doctor が失敗したら、直し方を plugin の中に書かず、足りないコマンドを報告して止まる。

## Drive

`scripts/verify.sh` が、マップの4機能をすべて drive する。1機能だけ見るときは、対応する `features/*.md` のコマンドを、空のサンプルでそのまま実行する。

どの機能も、次を両方残す。

- やって見せたコマンド、標準出力、標準エラー、終了コード
- その結果として残った状態（lint のエラー文、空の出力、導入されたファイル）

禁止コメントのエラー文は、ESLint も SwiftLint もこれである。

```text
コメントは禁止です。回避策を説明したくなったら、まず症状を再現して根本原因を直してください。
```

判定は次だけである。

- コメントのあるファイルは、終了コードが 0 以外で、この文が出る
- コメントの無いファイルは、終了コード 0 で、この文が出ない
- pr-why は、足しただけの差分では何も出さず、消した行または書き換えた行については、その行を入れたコミットを出す。日付が古くても出す
- pr-media と pr-format は、入れたスキルに対する `check.sh` が終了コード 0 である

## Evidence

証拠のディレクトリは次である。

```text
.cursor/skills/verify-skills/evidence/<run-id>/
```

1コマンドにつき、次の4ファイルを書く。

- `<name>.command` — 実行時の cwd と、引用符付きのコマンド
- `<name>.stdout`
- `<name>.stderr`
- `<name>.exit` — 終了コードだけ

`summary.txt` に `PASS` と `FAIL` を足し、最後に plugin ごとの `pass` または `fail` と、`result: pass` または `result: fail` を書く。`source.txt` に、導入元が `readme` か `checkout` かと、HEAD を書く。

モックは使わない。pnpm、ESLint、SwiftLint、`npx skills`、`git blame` を、サンプルの中で本当に動かす。

## Cleanup

`verify.sh` は終了時に、その実行が作ったサンプルディレクトリだけを `rm -rf` する。プロセス名では殺さない。常駐はさせない。

証拠ディレクトリは消さない。

cleanup のあと、証拠の `summary.txt` と、各 lint の `.exit` が残っていることを確認する。残っていなければ、その実行は失敗である。

## Helpers

どちらも実行できる。引数は無い。リポジトリのルートから、次のパスで呼ぶ。

```sh
.cursor/skills/verify-skills/scripts/doctor.sh
.cursor/skills/verify-skills/scripts/verify.sh
```

`EVIDENCE` と `SAMPLE` と `RUN_ID` を置くと、その場所を使う。置かないときは、上の既定である。

マップが古くなったら `/maintain-verification-skill` を使う。
