# image/formula の数式組版拡張と変換器接続

Status: open
Model: unknown
Created: 2026-11-22
Updated: 2026-11-23
Branch: feat/20261122-image-formula-markdown

## 概要

[旧統合 issue](../close/20261109-image-svg-formula.md) から `image/formula` を分離し、PR #267 で導入した V1 ネイティブベクター `obj` 組版（[image/formula/README.md](../../image/formula/README.md)）を上流相当の数式表現・フォントメトリクス・`convert/markdown` 接続へ拡張する。

## 背景

- PR #267（`1accc910`）で V1 ネイティブベクター `obj` 組版と [互換検証](../../compat/formula/README.md) を統合。
- PR #284（`5becf8e2`, merged）で 2 次/3 次ベジェ輪郭（自己交差輪郭含む）、TrueType `glyf` / OpenType `CFF` 対応 `font_glyph_provider` / `layout_object_with_font`（`OS/2.fsType` 埋め込み・サブセット可否検証付き）、`-` / `=` / 単項 `-` / `(...)` グループ / `\frac{num}{den}` を統合。
- 拡張スライスで `\sqrt`（任意 index `[n]` 含む）・`\left`..`\right` 伸縮区切り括弧・大型演算子（`\sum` / `\prod` / `\int`）・ギリシャ文字・関係演算子と `convert/markdown`（`formula_font` / `formula_glyph` オプション + 未供給・未対応時フォールバック）を実装中。

## 受け入れ条件

- [ ] 分数・根号・大型演算子・区切り括弧・単項演算子など上流 `image/formula` サブセットの組版を追加し、固定上流と出力構造・座標を検証する（組版実装と MoonBit 3 ターゲット単体テストは完了、固定上流 `a5e4d7a6` との拡張比較は未実行）
- [x] 実フォントメトリクス・グリフアウトライン供給経路と接続し、テキスト変換時の線形化と共存させる
- [x] `convert/markdown` 等の数式ブロックから BDF `obj` として出力できる経路（未供給フォント時の既存フォールバック保持を含む）を実装・検証する
- [x] `moon check` / `moon test` が `js`、`wasm-gc`、`native` の 3 ターゲットで green

## テスト計画

- `moon test -p f4ah6o/bdf/image/formula --target js` / `wasm-gc` / `native`
- `moon test -p f4ah6o/bdf/convert/markdown --target js` / `wasm-gc` / `native`
- `compat/formula/readback.go` および `compat/formula/viewer-test.mjs` の拡張検証（固定上流 Go オラクル・Chromium 実行環境が必要）

## 残課題 / 注記

- `PDF`/`PS` エクスポート時のベクター数式パス対応および OpenType `MATH` テーブルメトリクスは引き続き対象外。
- 固定上流 `a5e4d7a6` に対する `compat/formula/readback.go` の拡張比較および `compat/formula/viewer-test.mjs` は、上流チェックアウトとビルド済み Pages 環境が揃った時点で再検証する（V1 `formula_fixture` 704 bytes の決定性は維持）。
