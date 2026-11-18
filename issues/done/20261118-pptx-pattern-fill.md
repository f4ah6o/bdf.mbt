# PPTX: features.pptx のパターン塗り未描画を調査する

Status: done
Model: unknown
Created: 2026-11-18
Updated: 2026-11-18
Branch: fix/20261118-pptx-pattern-fill

## 概要

`features.pptx` の「Fills and lines」スライドで、ドット背景と青黄チェッカーのパターン塗りが bdf.mbt では表示されず、upstream bdf では表示されるとの報告を調査する。欠落する処理段階を特定し、再現・回帰条件を固定する。

## 背景

2026-11-18 の利用者報告。提示された比較画像は左が bdf.mbt（パターン未描画）、右が upstream bdf（描画あり）。比較先は次のとおり。

- [bdf.mbt Viewer](https://f4ah6o.github.io/bdf.mbt/viewer/?file=samples/features.pptx)
- [upstream bdf Viewer](https://shibukawa.github.io/bdf/viewer/?file=samples/features.pptx)

対象は同名サンプルの「Fills and lines」スライド。双方の配信サンプルが同一bytesか、配信版・ブラウザー条件が一致するかは調査時に確認する。

## 問題

報告ではドットと青黄チェッカーの領域で模様が欠け、塗りの意味が失われる。PPTX の pattern 定義読み取り、BDF への変換、ブラウザー描画、配信版の差のいずれが原因かは未確定。

## 目標

報告された2種類のパターン欠落を固定入力・実装版で再現し、上流との差が生じる処理段階と必要な修正範囲を特定する。

## 対象外

- この起票作業での実装修正・デプロイ・npm公開。
- PDF書き出しのタイルパターン対応（`20261109-vector-pdfbdf` は別方向の課題）。
- XLSXのパターン塗り、全PPTX互換性、今回の2種類以外の網羅的対応。

## 提案する方針

1. 両URLの実装版とサンプルSHA-256、ブラウザー・倍率・対象スライド番号を記録する。
2. 元PPTX内の該当図形・塗り指定（pattern指定や前景/背景色、theme参照を含む）を確認する。具体的なOOXML preset名は推測せず実データから確定する。
3. 上流と候補の変換後BDFの塗り情報と描画結果を比較し、変換時欠落か描画時欠落かを分離する。
4. 対象2種類を含む最小の合成入力、または権利確認済み既存サンプルによる回帰手順を用意する。
5. 原因・修正対象・互換性影響が確定したら、独立して実装できる修正課題へ引き継ぐ。

## 受け入れ条件

- [x] 入力SHA・双方の実装版・表示条件・対象スライドを固定して、ドットと青黄チェッカーの差を個別に再現した記録がある。
- [x] 両サンプルの同一性を確認し、入力違いや配信版の違いによる場合もその根拠を記録する。
- [x] 該当図形の塗り定義と変換後BDFを照合し、欠落する処理段階を特定する。
- [x] 期待する前景/背景色・模様・位置/範囲を検査できる回帰条件があり、単色近似をパターン対応と誤認しない。
- [x] 根拠付きの修正方針と対象範囲を記録し、実装修正が必要なら後続課題へ引き継ぐ。

## テスト計画

- 上記2URLで「Fills and lines」を同条件で表示し、対象領域を比較する。
- サンプルSHA、PPTX内部XML、BDF塗り命令を読み取り確認する。
- 調査で変換コードを実行する場合は固定版とコマンドを記録する。未実行のテストを成功扱いにしない。
- 後続修正では `moon test convert/pptx --target js` / `--target wasm-gc` / `--target native` と、対象2模様のブラウザー描画回帰を計画する。

## リスク

同名サンプル・配信版・ブラウザーの差が原因特定を曖昧にする。theme色、変換座標、模様の周期、透明度の差を切り分ける必要がある。比較画像だけで内部原因を断定しない。

## 変更履歴

`CHANGES.md` impact: yes（限定修正を継続実施し、Fixedに記録）。

## 注記

起票時の最新remote mainは `9be8469b6a30eb50d5054f41d159a9031834a61f`（PR #94マージ済み）。同一症状の専用ローカルIssueは見つからなかった。報告内容を記録したもので、起票時に新たな表示再現・画像解析・実装修正は実施していない。
- 2026-11-18: 原5調査条件を固定配信・入力・BDF・画素比較で満たし、限定PPTX-local修正と回帰を記録。全PPTX互換や配信更新は対象外。


## 調査・限定修正の結果

詳細・再現コマンド・配信assetの固定SHAは [PPTX pattern fill record](../../compat/pptx/pattern-fill.md) に記録した。

- 両公開sampleは59,819 bytes、SHA-256 `e813bdd7cf7e896b5c4176dc5dfb53965d06197e66d3e9bfcd142826ef9cdc88` で一致。両公開ViewerをChromium 156、1400×1200、dpr1、100%でslide5表示し、欠落を再現した。配信版はasset SHAで固定し、別のnpm 0.2.1 oracleと同一視しない。
- dotsはroundRect id3の `pattFill`（prst欠落、固定上流default pct5）、青黄checkerはellipse id4のembedded PNG `blipFill` stretchだった。両者を別機能として特定した。
- baseline `776f1a76` のbodyにはPattern/image resourceが無く、固定上流には存在。同一rendererでの再現により変換段階の欠落と確定した。
- 継続実装として `94819e95` に direct pct5/default と埋込PNG/JPEG stretchのrect/roundRect/ellipse clipを追加した。全preset・継承・画像効果対応ではない。unsupported direct modeは警告付き省略で単色代用しない。`rotWithShape=false/0`も明示的に対象外。
- 3targetで216/216ずつPASS、phase15 Worker回帰PASS。独立確認でdots5,775/checker7,150 interior pixelsとtile/image RGBAが固定oracleに完全一致。既存solid/gradient領域はbaselineから不変。
- 半透明tileはRGBA一致を確認し、共通白背景＋effect除去で合成画素も完全一致。元の背景gradient/shape shadow差は残る。offsetの22画素差もeffect除去で消えるため、全slide parityや影対応は主張しない。
- public sample用compare/verify、XML変種・背景/effect対照生成scriptを公開可能な再現手順として追加。原本派生画像や利用者のスクリーンショットは追加していない。

原5条件は調査・回帰・修正範囲の確定として完了した。当初の起票だけの範囲から、別途継続指示により限定修正まで実施したため、同じ修正内容の重複issueは作らない。未対象の一般PPTX互換性は [remaining parity](../open/20261109-parity-remaining.md) に残る。PDF tiling、全preset、shadow/gradient、全PPTX parity、配信更新・npm公開の完了を意味しない。


### 最新main追従

`1c0cd32a` を通常mergeした `38a74b93` でも `convert/pptx` 全fileは独立検証版 `94819e95` と同一。統合後にPPTX3target各216/216、phase15、公開sample tile/clip/画素検証を再実行し成功した。CHANGESの両追記を保持し、roadmapの重複open行をdoneへ統一した。その他のmain変更を本issueの成果と混同しない。

統合版でも公開probeの15入力を再実行してexit0。`verify-variants.mjs` の影なし対照の画素一致と警告付き省略検証が成功した。元のeffect付きalpha/offset例は診断差分として残し、parity PASSへ数えない。
