# パリティ: XLSX の印刷ビューと数値書式

Status: open
Model: deepseek-v4-1-flash-1017
Created: 2026-11-09
Updated: 2026-11-17
Branch: fix/20261109-parity-xlsx-print-view

## 概要

XLSX の `views=print` と数値書式のランの分割を上流に合わせる。

## 背景

`docs/parity.md` は XLSX の `views=print` が無視され view id が `sheet1` になること、数値書式のラン分割が不完全であることを挙げている。

## 問題

印刷ビューが生成されず、数値書式のランが上流と違う。

## 目標

XLSX の 7 ケースが pass する。

## 対象外

チャート（別 Issue）。

## 提案する方針

ページ設定、印刷範囲、印刷タイトル、改ページ、ヘッダとフッタ、用紙を実装する。数値書式のラン分割を上流に合わせる。

## 受け入れ条件

- [x] `views=print` が `print1` などの view id を返す
- [ ] 数値書式のランが一致する
- [ ] XLSX の 7 ケースが pass する

## テスト計画

- `node compat/parity/verify.mjs --strict`
- `moon test --target js`
- `moon test --target wasm-gc`

## リスク

印刷ビューはページ幾何に依存する。用紙サイズの既定値を上流と合わせる必要がある。

## 変更履歴

`CHANGES.md` impact: yes

## 注記

`docs/parity.md` の Next gates 6 番目に対応する。


## 2026-11-17 印刷ビュー実装

- `views=print` / `views=both` をAPI・汎用変換・Workerから指定できる。
- 印刷範囲、繰り返しタイトル、用紙、改ページ、拡大縮小、ヘッダー・フッター、見出しを実装。
- 固定上流 a5e4d7a の `xlsx/print#print` と `xlsx/print#both` は canonical 比較で差分0。
- 同一の既定フォント条件で Report 3 / Wide 6 / Fit 1 / Areas 2 / Used 2 ページ。
  MPLUSを明示した上流単体テストの Wide 9 ページとはフォント条件が異なる。
- 数値書式ラン分割は今回の対象外で未解決。XLSX全ケースの完了とは扱わず、このIssueはopenを維持する。

### 2026-11-18: bounded numeric format runs

- Numeric unwrapped/unrotated general/left/right/center/centerContinuous now
  sends text/gap/fill pieces through an opt-in shared-sheet contract. Gaps emit
  no glyphs; only the first fill expands using its actual character. Whitespace
  fill reserves advance without search glyphs. CELL complete values and the
  print region sink remain separate from drawing runs.
- Synthetic regression coverage includes internal/trailing gaps, alignment,
  first-fill selection, merged cells, narrow room, display normalization,
  copy values and print-region output. Absent/None contract retains old bytes.
- Wrapped/rotated numbers, justify/distributed/fill alignment, text-section
  formats, and complete upstream render parity remain unfinished. This issue
  stays open. The pinned Go formatter oracle is not a full render oracle.
