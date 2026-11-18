# DXF文字tagのCRLF終端とUnicode escapeを解釈する

Status: open
Model: unknown
Created: 2026-11-18
Updated: 2026-11-18
Branch: fix/20261118-dxf-string-tag-decoding

## 概要

ASCII DXFの文字tagにCRが残り、Unicode escapeがliteralになる独立した解釈差を修正する。

## 背景

[MEGASOFT調査](../done/20261113-dxf-megasoft-parity-investigation.md) のmain `9be8469b` と固定npm0.2.1 WASM比較で分離した。
原本の派生物でない [自作fixture](../../compat/dxf/investigation/README.md) を利用する。

## 問題

`read_tags` はLFで分割したvalueをそのまま保持する。合成CRLF TEXTは上流の日本語文字列に対し候補だけ末尾U+000Dを保持する。合成 `text-unicode-escape.dxf` は上流が日本語3文字、候補はliteral escapeとなる。UTF-8/CP932判定自体の置換文字とは別問題。

## 目標

再現した差を最小範囲で解消し、仕様上の意図差を明記する。

## 対象外

原本の再配布、全CAD対応、DOCX/PDFの変更、根拠のない共有renderer改変。

## 提案する方針

CRLFのCRだけを行終端として取り除き、文字tagのDXF Unicode escapeを仕様に沿って解釈する。意味のある前後空白や未知escape、不正列を無条件trimしない。

## 受け入れ条件

- [ ] CRLF/LF・明示CP932・UTF-8で期待codepointsと前後空白を保持する。
- [ ] Unicode escapeの正常・不正・混在例を固定上流と比較する。
- [ ] EOF後無効bytesやbinary DXFの既存12回帰を3targetで維持する。

## テスト計画

自作fixtureを同一固定upstream/candidate、明示font条件で比較する。
`moon test convert/dxf --target js`、wasm-gc、nativeと既存phase5回帰を実行する。

## リスク

上流の出力を仕様上の唯一の正解とせず、既存の正常入力やlegacy挙動を壊さない。

## 変更履歴

`CHANGES.md` impact: yes（修正実装時。調査登録のみの現在は変更しない）。

## 注記

未実装。今回の調査は公開サンプルをローカルで読むだけで、ソース原本や派生画像はGitに含めない。
