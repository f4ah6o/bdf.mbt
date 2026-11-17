# パリティ: 共有 fontset のメトリクスと埋め込み

Status: open
Model: deepseek-v4-1-flash-1017
Created: 2026-11-09
Updated: 2026-11-10
Branch: fix/20261109-parity-fontset-metrics

## 概要

DOCX、Markdown、XLSX が共有する fontset のメトリクスとフォント埋め込みを上流に合わせる。

## 背景

`docs/parity.md` の Next gates の 1 番目。DOCX は theme font と fallback advance が一致したが、Markdown はページ高さとフォント数が違う。XLSX は明示フォントを渡す経路があるが、パリティのケースはフォント未指定で走っており、共有 fontset のメトリクスと埋め込みの一致が残っている。

## 問題

3 形式で fontset の扱いが揃っていない。

## 目標

3 形式が同じ fontset メトリクスと埋め込みを使う。

## 対象外

個別形式の MARK。

## 提案する方針

`font/db` に共有メトリクスを集約し、`convert/docx`、`convert/markdown`、`convert/xlsx` から参照する。上流の fallback advance（space 0.25、East Asian 1、control 0、その他 0.55）を単一の関数にする。

## 受け入れ条件

- [ ] 3 形式が同じ fontset API を使う
- [ ] Markdown のページ高さとフォント数が上流と一致する
- [ ] XLSX のフォント埋め込みが上流と一致する
- [ ] パリティの該当ケースが pass する

## テスト計画

- `node compat/parity/verify.mjs --strict`
- `moon test --target js`
- `moon test --target wasm-gc`

## リスク

共有化で DOCX の既存 pass が崩れる可能性がある。ケース単位で確認する。

## 変更履歴

`CHANGES.md` impact: no

## 注記

`docs/parity.md` の Next gates 1 番目に対応する。

## 2026-11-17: DOCX の特殊空白の推定幅

- フォント未埋め込み時の DOCX 推定幅で、NBSP を通常空白と同じ 0.25 em、ZWSP と FEFF を 0 にする。固定上流 `a5e4d7a6` の `converter/internal/fontset/fontset.go` の fallback に合わせ、文字自体は保持する。
- 既存の CJK 判定や共有 fontset は変更しない。書体名を指定した場合も現在の DOCX は推定幅を使い、実フォントの glyph advance を検証・実装したものではない。
- 合成入力で通常文字の幅、書体名保持、page/scroll の描画文字と幅を検証する。共有メトリクス・埋め込み等の残件があるため issue は open を維持する。

## 2026-11-17: DOCX タブ揃えの文字間隔

- 右・中央・小数点タブの先読み幅へ run の文字間隔を反映し、実際の描画 advance と揃える。文字単位に分割された run でも小数点前で測定を止める。
- 固定上流の `wordproc/model.go` の spacing 込み advance と `inline.go` のタブ配置が根拠。フィールドの従来幅・scale・smallcaps・上下付き文字・実フォントメトリクスは変更しない。
- 正負・ゼロ文字間隔、複数サイズ/run、小数点 prefix、次のタブ/改行、pages/scroll と非タブの回帰を検証する。共有 fontset の残件は open を維持する。
