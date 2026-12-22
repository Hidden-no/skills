# 秘伝のスキル

プロジェクトに入れて使うスキルです。もとになる考え方は [秘伝の書](https://github.com/Hidden-no/sho) にあります。

```sh
npx skills add Hidden-no/skills
```

一部だけ入れるときは、それぞれの README のコマンドを使います。

- [コメントを禁止する](no-comments/README.md)  
  コメントを lint で落とし、回避策を言い訳のコメントで残せないようにする。リポジトリの言語と linter に合わせた lint を作り、手入れする。
- [PR の Why](pr-why/README.md)  
  以前の判断を変える PR を `git blame` で見つけ、変える理由を `## Why` に書かせる。
- [PR に画面を載せる](pr-media/README.md)  
  画面を変えた PR に、変更後の画像とカーソル付きの操作の動画を貼らせる。リポジトリに合わせた `pr-media` スキルを作り、手入れする。
- [コミットと PR の形](pr-format/README.md)  
  コミットの1行目、PR のタイトル、本文の見出しの形を、スクリプトで判定する。
