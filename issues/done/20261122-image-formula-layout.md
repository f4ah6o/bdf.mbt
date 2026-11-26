# image/formula の数式組版拡張と変換器接続

Status: done
Model: unknown
Created: 2026-11-22
Updated: 2026-11-26
Branch: feat/20261122-image-formula-markdown

## 概要

[旧統合 issue](../close/20261109-image-svg-formula.md) から `image/formula` を分離し、PR #267 で導入した V1 ネイティブベクター `obj` 組版（[image/formula/README.md](../../image/formula/README.md)）を上流相当の数式表現・フォントメトリクス・`convert/markdown` 接続へ拡張する。

## 背景

- PR #267（`1accc910`）で V1 ネイティブベクター `obj` 組版と [互換検証](../../compat/formula/README.md) を統合。
- PR #284（`5becf8e2`, merged）で 2 次/3 次ベジェ輪郭（自己交差輪郭含む）、TrueType `glyf` / OpenType `CFF` 対応 `font_glyph_provider` / `layout_object_with_font`（`OS/2.fsType` 埋め込み・サブセット可否検証付き）、`-` / `=` / 単項 `-` / `(...)` グループ / `\frac{num}{den}` を統合。
- 拡張スライスで `\sqrt`（任意 index `[n]` 含む）・`\left`..`\right` 伸縮区切り括弧・大型演算子（`\sum` / `\prod` / `\int`）・ギリシャ文字・関係演算子と `convert/markdown`（`formula_font` / `formula_glyph` オプション + 未供給・未対応時フォールバック）を実装中。

## 受け入れ条件

- [x] 分数・根号・大型演算子・区切り括弧・単項演算子など上流 `image/formula` サブセットの組版を追加し、固定上流と出力構造・座標を検証する（`compat/formula/fixture.mbt` の V1 `704` bytes 決定性維持に加え `formula_extended_fixture` を追加し、固定上流 `a5e4d7a6` + Go 1.27.0 での `compat/formula/readback.go` および Playwright Chromium での `compat/formula/viewer-test.mjs` 検証を完了）
- [x] 実フォントメトリクス・グリフアウトライン供給経路と接続し、テキスト変換時の線形化と共存させる
- [x] `convert/markdown` 等の数式ブロックから BDF `obj` として出力できる経路（未供給フォント時の既存フォールバック保持を含む）を実装・検証する
- [x] `moon check` / `moon test` が `js`、`wasm-gc`、`native` の 3 ターゲットで green

## テスト計画

- `moon test -p f4ah6o/bdf/image/formula --target js` / `wasm-gc` / `native`
- `moon test -p f4ah6o/bdf/convert/markdown --target js` / `wasm-gc` / `native`
- `compat/formula/readback.go` および `compat/formula/viewer-test.mjs` の拡張検証（固定上流 Go オラクル・Chromium 実行環境が必要）

## 残課題 / 注記

- `PDF`/`PS` エクスポート時のベクター数式パス対応および OpenType `MATH` テーブルメトリクスは引き続き対象外。
- **完了（2026-11-26）**:
  - `compat/formula/fixture.mbt`（V1 `formula_fixture` `704` bytes の決定性を維持し、記号を区別できる `formula_extended_fixture` `3,679` bytes / `6` placed pages / `8` raw objects を追加）、`compat/formula/readback.go`、および `compat/formula/viewer-test.mjs` を拡張。
  - 固定上流 `shibukawa/bdf`（`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`）+ Go 1.27.0 オフライン環境で V1 `formula.bdf` および拡張 6 構文（`\frac{a+b}{c-d}` + `size=64` 2 倍スケール・`\sqrt[3]{x+1}`・`\sum_{i=1}^{n} i`・`\int_0^1 x`・`\left(\frac{x}{y}\right)` vs `(x)`・`-\alpha \le \beta`）の上流 `imagebdf` 読み戻し・構造座標検証に通過（`extended candidate BDF OK (6 pages / 8 raw objs); upstream Go verified all 6 extended constructs`）。
  - Go readback で記号の識別、総和の上下限の水平中央揃え、分数のグリフと分数線の座標の 2 倍拡大を確認。上下限の位置ずれ、分数の拡大漏れ、関係演算子と根号次数の取り違えをそれぞれ検出した。
  - Playwright Chromium で V1 2 ページと拡張 6 ページを描画。拡張ページは構成要素ごとの画素と四隅の白を検査し、分子だけを描いたページを検出した。
  - `moon check image/formula convert/markdown` 通過、`moon test`（`image/formula`・`convert/markdown`）`js` / `wasm-gc` / `native` 各 **100/100 PASS**、retained `moon check`（`js` 146 / `wasm-gc` 109 / `native` 106 パッケージ）および `validate-roadmap.mjs` 通過。
