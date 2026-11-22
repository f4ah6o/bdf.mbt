# image/svg パッケージの上流パリティと描画境界の整理

Status: open
Model: unknown
Created: 2026-11-22
Updated: 2026-11-22
Branch: feat/20261122-image-svg-parity

## 概要

固定上流 `a5e4d7a6` の `image/svg` 仕様に基づき、既存の SVG 値・要素木・埋め込み CSS リーダー（PR #111 / #112 / #114）に残る解析パリティおよび描画連携の境界を完了させる。

## 背景

[旧統合 issue](../close/20261109-image-svg-formula.md) では `image/svg` を「SVG を画像パーツに変換する」と記載していたが、固定上流の `image/svg` はラスタライザではなく値・要素木・スタイルシートの reader である。現在 `main` (`af104342`) には [image/svg/README.md](../../image/svg/README.md) に記載された限定リーダー（数値・長さ・変換・色・UTF-8 要素木・基本 selector/cascade）が統合済み。

## 受け入れ条件

- [ ] DTD/HTML 名前付き文字実体・非 UTF-8 エンコーディング・寛容な壊れた XML 回復のうち、上流 `image/svg` に合わせる範囲と明示的拒否境界を確定・実装する
- [ ] 属性セレクタ・疑似クラス・プロパティ継承・宣言パーサ境界など残余のスタイルシート機能を上流と照合して実装または文書化する
- [ ] `convert/image` および `export/pdf` の SVG 取り扱いとの責務境界（再帰禁止・外部取得なし）を明記し、互換テストで検証する
- [ ] `moon check` / `moon test` が `js`、`wasm-gc`、`native` の 3 ターゲットで green

## テスト計画

- `moon test -p f4ah6o/bdf/image/svg --target js` / `wasm-gc` / `native`
- `compat/svg/compare_upstream.py`、`compare_tree_upstream.py`、`compare_css_upstream.py`（上流チェックアウトと Go 環境がある場合）
