---
name: maintain-video-manual
description: "操作マニュアルの動画を今のアプリと比べ、ずれたセクションの台本と動画だけを作り直す。/maintain-video-manual、「マニュアルの動画を新しくして」と言われたときに使う。"
disable-model-invocation: true
---

# 操作マニュアルの動画を手入れする

`/create-video-manual` で作った `video-manual/` を、今のアプリに合わせる。

## 結果

次のどれかを選び、どれかを言う。

- **clean**: 動画と今の画面が合っていて、足りない用事も無い。PR は作らない。
- **changed**: ずれたところを直し、PR 1つで出す。
- **blocked**: 最後まで確かめられなかった。何が止めたかを書く。

どれを選んでも、`check` の出力を書く。

## 触ってよい範囲

`video-manual/` だけを直す。外部のサイトのマニュアルでは、隣の `create-video-manual` の `external-site.md` の決まりも守る。アプリのコードは直さない。画面が壊れていたら、台本で隠さずに報告する。

## 手順

1. **対象を見つける。** `video-manual/manual.json` を探す。無ければ作らずに止まり、`/create-video-manual` を案内する。
2. **道具を原本と比べる。** 先に `npx skills update` で原本を新しくする。`video-manual/tools/` を、このスキルの隣の `create-video-manual/tools/` と `diff -r` し、違えば原本で置き換える。原本が無ければ、比べられなかったと報告する。
3. **ずれを見つける。** `node video-manual/tools/setup.mjs` のあと、`node video-manual/tools/build.mjs check` を動かす。
   - `✗`: 書いたとおりに操作できない。外部のサイトなら、つながらなかっただけのことがあるので、もう一度動かす。画面と、変わったコードを見て、台本を直す。
   - `●`: 台本か画面が変わった。出た手順の `video-manual/shots/`（前）と `video-manual/.work/shots/`（今）を見比べる。文が今の画面と合わなければ、台本を直す。見た目だけの違いなら、台本はそのままでよい。
   - `○`: 変わりなし。
   ユーザーが直したい文や読み方を言っていれば、それも台本か `readings.json` に入れる。
4. **足りない用事を探す。** 台本が前に変わったあとのアプリの変更を `git log` で読む。使う人が済ませる用事が増えていればセクションを足し、無くなっていれば `manual.json` とファイルから消す。セクションが8つを超えたら、`create-video-manual` の `SKILL.md` の `sections` のとおりに、まとまりに分ける。小さな変更では足さない。外部のサイトなら、`git log` の代わりに、公式のヘルプと更新のお知らせを読む。
5. **作り直して、見る。** 直すものがあったときだけ、`create-video-manual` の `SKILL.md` の「4. 台本を書く」と「5. 作って、見る」に従って作り直す。変わったセクションだけが撮り直される。
6. **公開する。** `video-manual/README.md` に、聞かずに公開してよいと書いてあるときだけ、そこにあるコマンドか手順で上書きする。書いてなければ、公開中の動画はまだ古いと伝え、上書きのしかたを渡す。
