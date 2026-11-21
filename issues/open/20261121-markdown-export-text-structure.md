# Markdown 出力の本文構造・書式・リンクの互換差

Status: open
Created: 2026-11-21
Updated: 2026-11-21
Branch: fix/20261121-markdown-export-text-structure

## 概要

段落・見出し・入れ子のリスト・引用・コード、フォント由来の書式、外部・内部リンクを対象とする。`testdata/docx/basic.bdf` と `testdata/markdown/basic.bdf` の既定出力と `internal-links` を比較し、原因となる MARK、フォント、LINK を合成入力で切り分ける。

## 受け入れ条件

- [ ] 入れ子構造と書式・リンクの代表ケースを、Markdown の構文と可視テキストで検証する。
- [ ] リンク先のエスケープと、本文から意図しないリンクを生成しない回帰テストを通す。

[移植・比較の記録](../done/20261109-text-markdownbdf.md) · [固定上流との比較手順](../../compat/markdown/export-audit.md)
