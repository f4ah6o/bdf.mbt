# Markdown 出力の表・画像・添付ファイルの互換差

Status: open
Created: 2026-11-21
Updated: 2026-11-21
Branch: fix/20261121-markdown-export-tables-images

## 概要

ページ・シートの表、関連 DATA、CSV、画像の配置と代替テキストを対象とする。`testdata/xlsx/basic.bdf` のセル、`testdata/pptx/features.bdf` の図・関連データ、`testdata/parquet/*.bdf` の CSV と診断を比較する。

## 受け入れ条件

- [ ] 疎な表・結合セル・入れ子の図と、画像を含む本文の順序を合成入力と固定コーパスで検証する。
- [ ] 関連 DATA と画像のファイル名・バイト列・警告を照合し、コーデックや暗号化入力の制限を記録する。

[移植・比較の記録](../done/20261109-text-markdownbdf.md) · [固定上流との比較手順](../../compat/markdown/export-audit.md)
