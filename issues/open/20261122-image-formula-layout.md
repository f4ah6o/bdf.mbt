# image/formula の数式組版拡張と変換器接続

Status: open
Model: unknown
Created: 2026-11-22
Updated: 2026-11-22
Branch: feat/20261122-image-formula-layout

## 概要

[旧統合 issue](../close/20261109-image-svg-formula.md) から `image/formula` を分離し、PR #267 で導入した V1 ネイティブベクター `obj` 組版（[image/formula/README.md](../../image/formula/README.md)）を上流相当の数式表現・フォントメトリクス・`convert/markdown` 接続へ拡張する。

## 背景

PR #267（`1accc910`）により、限定 ASCII 数式（変数・数字・二項 `+`・`^`/`_`）を供給グリフパスから独立した BDF `obj` パーツへ組版し、Go リーダーと Chromium Viewer で確認する [互換検証](../../compat/formula/README.md) まで統合済み。上流の残る構文（分数・根号・演算子・区切り括弧等）と、`convert/markdown` 等の数式ブロックとの接続が未着手。

## 受け入れ条件

- [ ] 分数・根号・大型演算子・区切り括弧・単項演算子など上流 `image/formula` サブセットの組版を追加し、固定上流と出力構造・座標を検証する
- [ ] 実フォントメトリクス・グリフアウトライン供給経路と接続し、テキスト変換時の線形化と共存させる
- [ ] `convert/markdown` 等の数式ブロックから BDF `obj` として出力できる経路（未供給フォント時の既存フォールバック保持を含む）を実装・検証する
- [ ] `moon check` / `moon test` が `js`、`wasm-gc`、`native` の 3 ターゲットで green

## テスト計画

- `moon test -p f4ah6o/bdf/image/formula --target js` / `wasm-gc` / `native`
- `compat/formula/readback.go` および `compat/formula/viewer-test.mjs` の拡張検証
