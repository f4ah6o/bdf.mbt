# Markdown 出力のビュー選択と running textの互換差

Status: open
Created: 2026-11-21
Updated: 2026-11-21
Branch: fix/20261121-markdown-export-view-running

## 概要

ページ・連続・シートビューの選択、反復ヘッダー・フッター・ページ番号の抽出を対象とする。`testdata/docx/basic.bdf` の既定出力と `keep-running` を比較する。タグなし本文を保持する方針はタグ付き本文と別の合成入力で検証する。

## 受け入れ条件

- [ ] 既定・明示ビュー順、重複選択、空の除外ロールを固定 Go と照合する。
- [ ] running text の扱いを照合し、タグなし本文を誤って削除しない回帰テストを通す。

[移植・比較の記録](../done/20261109-text-markdownbdf.md) · [固定上流との比較手順](../../compat/markdown/export-audit.md)
