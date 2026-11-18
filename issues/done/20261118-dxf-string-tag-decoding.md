# DXF文字tagのCRLF終端とUnicode escapeを解釈する

Status: done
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

- [x] CRLF/LF・明示CP932・UTF-8で期待codepointsと前後空白を保持する。
- [x] Unicode escapeの正常・不正・混在例を固定上流と比較する。
- [x] EOF後無効bytesやbinary DXFの既存12回帰を3targetで維持する。

## テスト計画

自作fixtureを同一固定upstream/candidate、明示font条件で比較する。
`moon test convert/dxf --target js`、wasm-gc、nativeと既存phase5回帰を実行する。

## リスク

上流の出力を仕様上の唯一の正解とせず、既存の正常入力やlegacy挙動を壊さない。

## 変更履歴

`CHANGES.md` impact: yes（CRLF終端とUnicode escape解釈の修正・制限を記録済み）。

## 注記

実装済み。原本や派生画像はGitに含めず、以下の検証は自作入力だけで行った。
- 2026-11-18: 原3条件を固定3targetと独立20case exact比較で確認。未知方式と他描画差は範囲外として保持。

## 2026-11-18 実装・受入

- 固定runtime/test候補 `3e421331`。ASCII tagをLFで分割した後、value末尾のCRを1個だけ除去する。前後のspace/tab、内部CRはtrimしない。
- 文字tagの `\U+XXXX` / `\u+XXXX` を単一passで解釈する。不正hex・桁不足・未知escapeはliteralを保持し、追加桁は通常文字として残す。surrogateはGo固定上流と同様に各escapeをU+FFFDにし、pairを結合しない。生成backslashを再帰解釈しない。
- M/m multibyte interchange、binary DXFの解読、既存encoding推定、共有font/renderer、polyfaceは変更しない。Unicode escape全方式や全DXFの互換完了とは主張しない。
- 同日の公式latest検証済みmoon 0.1.20261117 / moonc v0.10.21+06da1ed44とlocal版の一致を確認。standard core使用、global SDK/core変更なし。
- 固定候補でDXF JS/wasm-gc/native各15/15 PASS。既存EOF・binary等12回帰を維持し、新3テストで単一pass/malformed/surrogate、CRLFとspace、CP932を検証。
- browser/native_converter_worker JS build成功。既存phase5実Worker比較16fixture成功。既知draw.io自動fit差は同回帰の対象範囲として残り、全形式parityを主張しない。
- 独立20case probeは固定npm0.2.1上流との全文codepointが20/20一致。normal/malformed/mixed、前後空白・tab、CRLF/LF、CP932/UTF8、NUL/内部CR、補助面、surrogateを含み、trimやUnicode正規化なしで比較した。上流WASMのSHA256と配布者gitHead `4f9af52d` provenanceは親調査記録を参照。source再現buildは行っていない。
- [公開synthetic Worker回帰](../../compat/dxf/string-tags/README.md) に独立生成fixture・上流期待文字列・実行scriptを整理。出力はignored scratchのみ。実原本は不要。
- 固定runtime独立レビューAPPROVE。元3条件を満たしたためdoneとし、font/appearance/polyfaceは別open issueに残す。full aggregate、全CAD、release gate、npm公開の成功を意味しない。
