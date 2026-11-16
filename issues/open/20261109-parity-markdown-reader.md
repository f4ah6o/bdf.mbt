# パリティ: Markdown のリーダー規則とリソース解決

Status: open
Model: deepseek-v4-1-flash-1017
Created: 2026-11-09
Updated: 2026-11-16
Branch: fix/20261116-markdown-legacy-encoding

## 概要

Markdown の行ボックス、見出し、表の規則と、`base`、`remote`、`private` のリソース解決を上流に合わせる。

## 背景

`docs/parity.md` は Markdown のページ高さとフォント数の差、wordproc リーダー規則、リソース解決を挙げている。

## 問題

Markdown の 6 ケースが diff のまま。

## 目標

Markdown の 6 ケースが pass する。

## 対象外

数式組版（`image/formula` の Issue）。

## 提案する方針

上流の wordproc リーダー規則を移植する。`base`、`remote`、`private` のリソース解決を共有 fontset に接続する。

## 受け入れ条件

- [ ] 行ボックス、見出し、表の規則が一致する
- [ ] リソース解決が上流と一致する
- [ ] Markdown の 6 ケースが pass する

## テスト計画

- `node compat/parity/verify.mjs --strict`
- `moon test --target js`
- `moon test --target wasm-gc`

## リスク

リソース解決はネットワークに依存する。テストではローカル fixture に限定する。

## 変更履歴

`CHANGES.md` impact: yes（文字コードの読み取り動作が変わる）

## 注記

`docs/parity.md` の Next gates 4 番目に対応する。

## 2026-11-16 の進捗

- 上流の Markdown 入力と同じ順序で UTF-8、Shift_JIS、EUC-JP、Windows-1252 を判定する。先頭の UTF-8 BOM は非 UTF-8 データでも除き、候補が複数成立する場合は上流の優先順位を使う。既存 CSV の Go 互換デコーダを再利用した。
- `moon test convert/markdown` は native、js、wasm-gc の各ターゲットで 27/27 成功。`node compat/converter/phase11-markdown-test.mjs` は上流と移植版の文字索引を Shift_JIS、EUC-JP、Windows-1252、曖昧な入力、BOM、UTF-8 の置換文字で比較して成功した。
- `node compat/parity/verify.mjs --format=markdown` は 0 pass / 6 diff / 0 error のまま。行レイアウトやリソース解決はこの変更の対象外であり、受け入れ条件は未達のため Issue を open に維持する。
