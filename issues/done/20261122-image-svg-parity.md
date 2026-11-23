# image/svg パッケージの上流パリティと描画境界の整理

Status: done
Model: unknown
Created: 2026-11-22
Updated: 2026-11-24
Branch: feat/20261122-image-svg-parity

## 概要

固定上流 `a5e4d7a6` の `image/svg` 仕様に基づき、既存の SVG 値・要素木・埋め込み CSS リーダー（PR #111 / #112 / #114）に残る解析パリティおよび描画連携の境界を完了させる。

## 背景

[旧統合 issue](../close/20261109-image-svg-formula.md) では `image/svg` を「SVG を画像パーツに変換する」と記載していたが、固定上流の `image/svg` はラスタライザではなく値・要素木・スタイルシートの reader である。現在 `main` (`af104342`) には [image/svg/README.md](../../image/svg/README.md) に記載された限定リーダー（数値・長さ・変換・色・UTF-8 要素木・基本 selector/cascade）が統合済み。

## 受け入れ条件

- [x] DTD/HTML 名前付き文字実体・非 UTF-8 エンコーディング・寛容な壊れた XML 回復のうち、上流 `image/svg` に合わせる範囲と明示的拒否境界を確定・実装する（固定上流 `a5e4d7a6` + Go 1.27.0 による `compat/svg/compare_upstream.py`・`compare_tree_upstream.py`・`compare_css_upstream.py` の `js`/`wasm-gc`/`native` 検証を完了、README マトリクスも実上流 `xmlro`/`xmltree` 設定に合わせて訂正）
- [x] 属性セレクタ・疑似クラス・プロパティ継承・宣言パーサ境界など残余のスタイルシート機能を上流と照合して実装または文書化する
- [x] `convert/image` および `export/pdf` の SVG 取り扱いとの責務境界（再帰禁止・外部取得なし）を明記し、互換テストで検証する
- [x] `moon check` / `moon test` が `js`、`wasm-gc`、`native` の 3 ターゲットで green

## テスト計画

- `moon test -p f4ah6o/bdf/image/svg --target js` / `wasm-gc` / `native`
- `moon test -p f4ah6o/bdf/convert/image -p f4ah6o/bdf/export/pdf --target js` / `wasm-gc` / `native`
- `compat/svg/compare_upstream.py`、`compare_tree_upstream.py`、`compare_css_upstream.py`（上流チェックアウトと Go 1.27 環境がある場合）

## 進捗（2026-11-23）

- **XML 宣言の UTF-8 / XML 1.0 境界の明示化**: `image/svg/tree.mbt` で XML 宣言 `version="1.0"` および無指定または ASCII 大文字小文字非依存の `UTF-8` のみを許可し、XML `1.1`・非 UTF-8 `encoding` 宣言（ASCII 本文を含む）および UTF-16 BOM を `SvgTreeInvalid` で明示拒否するよう補強（プリフライト段階および本解析の両方で検証）。
- **DTD / HTML 実体 / 回復 / スタイルシート / パッケージ間境界の整理**:
  - [image/svg/README.md](../../image/svg/README.md) に DTD / HTML 名前付き実体 / 非 UTF-8 / 寛容 XML 回復の対応・拒否マトリクス、スタイルシート除外・境界仕様（属性セレクタ・疑似クラス/疑似要素・兄弟結合子・非継承・`!important`・宣言分割/非エスケープ・不活性 URL）、および `image/svg`・`convert/image`・`export/pdf` 間の責務境界（非依存・再帰禁止・外部取得なし）を明記。
  - `image/svg/tree_wbtest.mbt`、`image/svg/stylesheet_wbtest.mbt`、`convert/image/svg_wbtest.mbt`、`export/pdf/leaf_svg_wbtest.mbt` に XML 宣言・実体・void 要素・循環 `<use>`・外部 URL・外部 `SYSTEM` DTD・再帰内部 DTD・CSS/Leaf SVG 境界テストを追加し、`js` / `wasm-gc` / `native` で検証。
- **完了（2026-11-24）**:
  - 固定上流 `shibukawa/bdf`（`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`）とキャッシュ済み Go 1.27.0（Unicode 17.0.0）オフラインツールチェーンを用いて 3 ターゲット（`js` / `wasm-gc` / `native`）で上流比較オラクルを全実行・全通過した：`compat/svg/compare_upstream.py` 各 **1,573 件**、`compat/svg/compare_tree_upstream.py` 各 **11 件**（`xml-decl-utf8` ケースを追加）、`compat/svg/compare_css_upstream.py` 各 **14 件**、`oracle_support_test.py` **8/8 PASS**。
  - 上流 `image/svg/svg.go` / `internal/xmltree/open.go` / `xmlro`（`Lenient: true`, `Entities: htmlentity.Lookup`, `AutoClose: htmlentity.AutoClose`, `CharsetReader: charset.NewReaderLabel`, `AllowDoctype: true`）の実装を直接確認し、[image/svg/README.md](../../image/svg/README.md) の DTD/Entity/Encoding/Recovery マトリクス上流列を実上流の仕様に合わせて訂正した。
  - `moon check image/svg convert/image export/pdf` 通過、`moon test` で `image/svg`・`convert/image`・`export/pdf` が `js` / `wasm-gc` / `native` 各 **224/224 PASS**、retained `moon check`（`js` 146 / `wasm-gc` 109 / `native` 106 パッケージ）および `validate-roadmap.mjs` 全通過。
