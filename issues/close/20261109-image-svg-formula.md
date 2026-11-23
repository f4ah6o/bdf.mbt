# image/svg と image/formula の移植

Status: close
Model: unknown
Created: 2026-11-09
Updated: 2026-11-22
Branch: feat/20261109-image-svg-formula

## 概要

上流 `image/svg`（937 行）と `image/formula`（503 行）を移植する。

## 背景

`convert/image/svg.mbt` は SVG のサイズとメタデータを読む。固定上流の `image/svg` は SVG の値・要素木・stylesheet を読む層で、単独のラスタライザーではない。`image/formula` は数式を描く層で、`convert/markdown` の数式は現在テキストに線形化している。

## 問題

SVG を画像として描く経路が無い。数式を組版する経路が無い。

## 目標

SVG と数式が BDF の画像パーツとして描かれる。

## 対象外

完全な SVG 仕様。完全な数式組版（上流もサブセット）。

## 提案する方針

`image/svg` はパス、図形、テキストのサブセットを実装する。`image/formula` は上流のレイアウトを移植する。

## 受け入れ条件

- [ ] `image/svg` が SVG を画像パーツに変換する
- [ ] `image/formula` が数式を画像パーツに変換する
- [ ] `moon test --target js`、`--target wasm-gc`、`--target native` が green

## テスト計画

- `moon test --target js`
- `moon test --target wasm-gc`
- `moon test --target native`
- 上流 fixture の SVG と数式を変換する

## リスク

SVG のラスタライズは `convert/image` の既存デコーダと責務が重なる。境界を Issue 内で決める。

## 変更履歴

`CHANGES.md` impact: no

## 注記

上流の行数は `image/svg` 937 と `image/formula` 503 の合計 1,440。

## 2026-11-18 SVG value reader の限定移植

固定上流 `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22` の `image/svg` は
ラスタライザーではなく、SVG の要素木・CSS と属性値を読む reader である。
このスライスは `image/svg` に数値・長さ・変換行列・CSS 色・簡易宣言の
読み取りを追加する。固定上流の Go 関数を実行する比較を `compat/svg` に置く。
外部 entity の展開、ネットワーク取得、SVG 描画は行わない。

要素木、XML 入力、ID、名前空間、stylesheet selector・cascade、制限と警告、
encoding、壊れた文書の回復、および `image/formula` は未実装。既存の受け入れ
条件は未達であり、この Issue は open のままとする。構文詳細と比較方法は
`image/svg/README.md` を参照。

## 2026-11-18 SVG tree reader の限定移植

UTF-8・整形式 XML を基本とする bounded tree、namespace local name と属性、
最初の ID、対象要素の text / CDATA、入力・深さ・ノード上限と警告を追加。
XML parser の二次時間属性検査と entity event の蓄積を抑えるため、
入力中の `=` と `&` も事前に上限を設ける。
DOCTYPE を parser に渡す前に拒否し、外部 entity と network fetch は行わない。
不正 XML・text 上限・encoding・HTML 回復は上流と異なる限定仕様として
`image/svg/README.md` に記録する。stylesheet selector/cascade、描画、formula、
DTD・HTML entity と非 UTF-8 対応は未完了。受け入れ条件は未達、open を維持。

## 2026-11-18 SVG stylesheet の限定移植

`parse_styled_tree` で embedded stylesheet の type・ID・class・compound・
descendant selector、限定 cascade、inline style / presentation 属性、match budget
と警告を追加。既存 `parse_tree` の公開型は変更せず、描画や外部取得へ接続しない。
属性 selector・疑似クラス・完全 CSS・継承・DTD 等は未対応。処理量上限による
stylesheet 不適用を明記し、formula と画像出力も未達のため open のままとする。

## 2026-11-18 現状と元条件の区別

PR #111 / #112 / #114 の限定 reader は main に統合済み。値解析・UTF-8 要素木・embedded stylesheet の読み取りは存在するが、画像パーツ化と formula は未実装。原提案にあった上流 package の責務説明は上で訂正した。画像出力を要求する元の受け入れ条件を、reader 実装だけで満たしたとは扱わず open を維持する。

## 2026-11-21: 数式のネイティブベクター部品 V1

`image/formula` で限定 ASCII 数式の変数・数字・加算・上付き・下付きを、
提供された合成グリフのパスとメトリクスから独立した BDF `obj` に組版する。
固定 Go 版で生成部品を読み戻し、単体でインクを描画できることと、既存
Chromium Viewer で同じ部品を異なる位置に配置して描画できることを確認する。
[対応範囲](../../image/formula/README.md)と[比較手順](../../compat/formula/README.md)を参照。

`obj` は `img` ではない。画像パーツ化、SVG 描画、完全な数式組版、
既存変換器への接続は未対応のため、受け入れチェックは変更しない。

## 2026-11-22 トリアージ処置 (close / 分割)

`main` (`af104342`) 時点のトリアージにより、固定上流の責務（`image/svg` は要素木・CSS reader、`image/formula` は独立 BDF `obj` 組版）と乖離していた「SVG・数式を画像パーツ (`img`) 化する」旧統合 issue を `close` に移し、実態と独立優先度に沿った 2 件へ分割する。

- 引き継ぎ先（`image/svg` reader パリティと描画境界）: [20261122-image-svg-parity.md](../done/20261122-image-svg-parity.md)
- 引き継ぎ先（`image/formula` 組版拡張と変換器接続）: [20261122-image-formula-layout.md](../open/20261122-image-formula-layout.md)
