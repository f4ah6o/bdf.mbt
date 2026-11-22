# Markdown 出力の表・画像・添付ファイルの互換差

Status: open
Created: 2026-11-21
Updated: 2026-11-22
Branch: fix/20261121-markdown-export-tables-images

## 概要

ページ・シートの表、関連 DATA、CSV、画像の配置と代替テキストを対象とする。`testdata/xlsx/basic.bdf` のセル、`testdata/pptx/features.bdf` の図・関連データ、`testdata/parquet/*.bdf` の CSV と診断を比較する。

## 受け入れ条件

- [ ] 疎な表・結合セル・入れ子の図と、画像を含む本文の順序を合成入力と固定コーパスで検証する。
- [ ] 関連 DATA と画像のファイル名・バイト列・警告を照合し、コーデックや暗号化入力の制限を記録する。

[移植・比較の記録](../done/20261109-text-markdownbdf.md) · [固定上流との比較手順](../../compat/markdown/export-audit.md)

## 2026-11-21–22 進捗

- **PR #263 (`6f231070`)**: `export/markdown/images.mbt` で PDF の soft mask (`MaskBegin` / `MaskEnd`) 内の画像・子オブジェクト・グラフィックス状態が Markdown の添付ファイル・警告・配置座標に混入しないようにした（`images_dedup_wbtest.mbt` 等で回帰追加済み）。
- **2026-11-22 再検証（`main` `6c83b751`, `moon 0.1.20261119` / `moonc v0.10.22+124d61d05`）**: `moon test -p f4ah6o/bdf/export/markdown` が `js` / `wasm-gc` / `native` の 3 ターゲットで各 **227/227 PASS**、`moon build compat/markdown/export-audit --target js && node compat/markdown/export-audit-test.mjs` も PASS。固定上流 `shibukawa/bdf` (`a5e4d7a6`) の展開済みチェックアウトおよび Go 1.27 オフライン実行環境が本ホストに未配置のため、`compat/markdown/export-audit.mjs` / `related-data-test.py` による全 134 フィクスチャ再監査は外部前提待ちとして `open` を維持する。
