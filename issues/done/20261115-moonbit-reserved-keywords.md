# MoonBit の予約予定語を互換性を保って整理する

Status: done
Model: unknown
Created: 2026-11-15
Updated: 2026-11-15
Branch: refactor/20261115-moonbit-reserved-keywords

## 概要

維持対象の MoonBit ソースで予約予定語として報告される識別子を分類し、互換性を維持できる範囲で改名する。

## 背景

`docs/moon-warnings.md` の固定ツールチェーン・`convert/all` 測定では `reserved_keyword` が 307 件ある。上位の警告整理 Issue から、互換性の判断を独立させる。

## 問題

将来のコンパイラで予約語が有効になると既存の識別子が使えなくなる可能性がある。公開シンボルや保存形式のキーを機械的に変更すると利用者やデータ互換性を壊す。

## 目標

維持対象の警告を発生源と公開範囲で分類し、安全に変更できる識別子を修正する。

## 対象外

BDF や外部形式の JSON/XML キーの変更、利用者への移行方針がない公開 API の破壊的変更、対象外の形式と依存パッケージ。

## 提案する方針

`docs/moon-warnings.md` の手順で対象を測り、内部識別子からパッケージ単位で修正する。公開 API やコード生成への影響は `moon info` と呼び出し元で個別に確認し、安全に変更できないものは理由と移行条件を残す。

## 受け入れ条件

- [x] 維持対象の予約予定語警告を発生箇所と公開範囲で分類する。
- [x] 内部識別子の安全な改名を行い、残る警告の理由と対応方針を記録する。
- [x] 外部形式のキー、公開 API と生成インターフェースに意図しない変更がない。
- [x] 修正対象の js / wasm-gc / native テストと警告計測を実施する。

## テスト計画

対象パッケージの `moon check`、`moon test`、公開 API の `moon info` 差分、および `docs/moon-warnings.md` のクラス別集計を確認する。

## リスク

同名の内部識別子とシリアライズ用文字列を混同すると、保存データや互換性を壊す。公開 API の改名には別途移行設計が必要。

## 変更履歴

`CHANGES.md` impact: no（公開契約を維持する内部改名に限る）

## 注記

Related: `issues/done/20261110-compiler-warning-classes.md`
- 2026-11-15: 公開範囲と対象の検証方針を確認。
- 2026-11-15: 内部識別子を変更し公開 API を維持。
- 2026-11-15: 公開 API の残件を分類し全ターゲットを検証。

## 2026-11-15 実施結果

- 維持対象全体を JS / wasm-gc の structured diagnostics で再計測し、内部の局所変数・private field / method と公開 API を分類した。`convert/all` の `reserved_keyword` は両ターゲットとも 307 件から 6 件、維持対象全体では各 8 件になった。残件は公開 API の `XlsxWorkbook.package`、`ZipEntry.method`、`HttpRequest.method`、`SpecimenNames.local` とその参照である。これらは互換性のある移行方針と利用者への周知が決まるまで維持する。
- 変更した 66 ソースの文字列・文字リテラルを変更前後で照合し一致。公開・生成インターフェースは同じツールチェーンで変更前後の 22 パッケージを生成して全件一致した。過去の toolchain で生成形式だけが変わる既存ファイルは更新していない。
- `node compat/retained-test.mjs` は JS 3,413 / wasm-gc 3,328 / native 3,328 テスト成功。固定 oracle を使う XLSX の layout 1,314 件と workbook 807 件も成功。分類・集計は `docs/moon-warnings.md` に記録。`CHANGES.md` impact: no（内部名のみ）。
