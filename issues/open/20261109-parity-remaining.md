# パリティ: 残りの形式別差分を 52/52 にする

Status: open
Model: deepseek-v4-1-flash-1017
Created: 2026-11-09
Updated: 2026-11-09
Branch: fix/20261109-parity-remaining

## 概要

共有修正の後も残る DOCX、PPTX、PDF、XLSX、Markdown の差分を潰し、パリティを 52/52 にする。

## 背景

前段の 6 Issue で共有原因を解消した後の残差を扱う。

## 問題

共有修正だけでは 52/52 に届かない可能性がある。

## 目標

`node compat/parity/verify.mjs --strict` が 52 pass と 0 diff を返す。

## 対象外

新しい fixture の追加。

## 提案する方針

`_scratch/parity/report.json` の `diffCategories` を形式ごとに分類し、残差を個別に潰す。比較を緩めない。

## 受け入れ条件

- [ ] `node compat/parity/verify.mjs --strict` が exit 0
- [ ] 52 ケースすべて pass
- [ ] 比較の許容差を広げていない

## テスト計画

- `node compat/parity/verify.mjs --strict`
- `moon test --target js`
- `moon test --target wasm-gc`

## リスク

残差が上流の未文書化挙動に依存する場合、上流のコードを読んで仕様を確定する必要がある。

## 変更履歴

`CHANGES.md` impact: no

## 注記

この Issue はパリティの最終ゲート。前段の 6 Issue に依存する。

## 2026-11-17 DOCX overflow whitespace slice

- The fixed `styles.docx` source has `at the same right edge.`, but previous
  pages/scroll output joined it into `atthe same right edge.` after dropping an
  overflowing space and backtracking across an older word boundary.
- DOCX-local layout now retains the invisible boundary, starts the next word
  on a fresh line and keeps a semantic separator even at CJK boundaries.
  It does not draw an over-width space or add blank trailing lines.
- Focused regressions cover repeated spaces, run boundaries, trailing space,
  explicit breaks, first-line indentation, NBSP and pages/scroll text indexes.
  The story-mark property model now preserves the same source-space contract.
- This slice does not implement font metrics or claim full DOCX parity.

## 2026-11-17 DOCX ASCII justification slice

- ASCII `both` lines now exclude trailing whitespace from the available-gap
  calculation and preserve natural word widths. Only spaces after the last
  tab are expanded. Non-ASCII/distributed and non-justified paths are unchanged.
- Fixed `styles.docx` first justified line now matches upstream word x positions
  and natural widths exactly; baseline y/font-metric differences remain.
- Expanded gap records retain link/decoration metadata without drawing a space
  glyph or merging it back into a stretched word run.
- This is a partial layout improvement, not full DOCX or 52-case parity.
