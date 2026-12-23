# Hidden-no-Skills

プロジェクトに入れて使うスキルです。もとになる考え方は [Hidden-no-Sho](https://github.com/Hidden-no/sho) にあります。

## 基本の考え方

どのプロジェクトでも使えるように、プロジェクトごとに形が変わるものは、できあがったものを配りません。プロジェクトを調べて、そこに合うものを作るスキルを配ります。

1. **最初に `create-〇〇` を実行する。** エージェントがコードを調べ、そのプロジェクトに合うスキルや lint を作ります。
2. **`maintain-〇〇` を定期的に実行する。** コードが変わると、作ったものは少しずつ合わなくなります。週に1回などの定期実行にしておくと、いまのコードに合わせて手入れされます。直すところが無ければ、何も変えません。
   [`maintain.md`](maintain.md) の中身を定期実行のエージェントにそのまま貼ると、入っている `maintain-〇〇` を全部まとめて実行します。`maintain-〇〇` が増えても、貼り直しは要りません。

どのプロジェクトでも同じ形で使えるものは、`create-〇〇` と `maintain-〇〇` に分けていません。入れて、README にある1行を `AGENTS.md` に貼れば使えます。

## 導入

```sh
npx skills add Hidden-no/skills
```

一部だけ入れるときは、それぞれの README のコマンドを使います。

## スキル

### 作って、手入れする

- [コメントを禁止する](no-comments/README.md)  
  コメントを lint で落とし、回避策を言い訳のコメントで残せないようにする。リポジトリの言語と linter に合わせた lint を作り、手入れする。
- [PR に画面を載せる](pr-media/README.md)  
  画面を変えた PR に、変更後の画像とカーソル付きの操作の動画を貼らせる。リポジトリに合わせた `pr-media` スキルを作り、手入れする。
- [スキルの評価を残す](skill-eval-records/README.md)  
  スキルの変更を毎回同じ条件で評価できるように、課題、合否の判定、結果をリポジトリに残す。その置き場所をリポジトリのスキルに合わせて作り、手入れする。評価そのものは、[pstack の Eval](https://github.com/cursor/plugins/blob/main/pstack/skills/poteto-mode/playbooks/eval.md) など外のスキルに任せる。

### そのまま使う

- [PR の Why](pr-why/README.md)  
  以前の判断を変える PR を `git blame` で見つけ、変える理由を `## Why` に書かせる。
- [コミットと PR の形](pr-format/README.md)  
  コミットの1行目、PR のタイトル、本文の見出しの形を、スクリプトで判定する。
