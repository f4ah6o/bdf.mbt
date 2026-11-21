# Markdown 出力のビュー選択と running textの互換差

Status: done
Created: 2026-11-21
Updated: 2026-11-21
Branch: fix/20261121-markdown-export-view-running

## 概要

ページ・連続・シートビューの選択、反復ヘッダー・フッター・ページ番号の抽出を対象とする。`testdata/docx/basic.bdf` の既定出力と `keep-running` を比較する。タグなし本文を保持する方針はタグ付き本文と別の合成入力で検証する。

## 受け入れ条件

- [x] 既定・明示ビュー順、重複選択、空の除外ロールを固定 Go と照合する。
- [x] running text の扱いを照合し、タグなし本文を誤って削除しない回帰テストを通す。

## 検証結果

- 固定 Go 版 `a5e4d7a6` と、連続ビューの既定順・連続ビューがない場合のページとシートの順・明示順と重複選択・空の除外ロールの出力を照合した。
- `testdata/docx/basic.bdf` の既定ビューでは、Go と MoonBit の両方で `keep-running` の有無による出力差がなく、本文を含む。ページビューを明示し、除外ロールを空にすると、反復ヘッダーとページ番号は `keep-running` を指定した場合に含まれる。
- ページ番号の内側でフォームフィードを認識し、ラベル両端では Go と同じ Unicode 空白を取り除く。タグなしの合成入力では余白にある文字列も本文として保持する。

[移植・比較の記録](20261109-text-markdownbdf.md) · [固定上流との比較手順](../../compat/markdown/export-audit.md)
