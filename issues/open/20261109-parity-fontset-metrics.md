# パリティ: 共有 fontset のメトリクスと埋め込み

Status: open
Model: deepseek-v4-1-flash-1017
Created: 2026-11-09
Updated: 2026-11-17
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

## 2026-11-17: DOCX 上下付き文字の基準線

- 固定上流 `wordproc/model.go:902-911` に合わせ、上付き文字の移動量を元サイズの 0.33、下付き文字を -0.08 とする。サイズ縮小 0.65 と明示 position の加算を維持する。
- 複数サイズ・正負 position・通常文字の対照、pages の描画座標と幅を検証する。scroll は既存レンダラーが rise を無視する別の欠陥を保持し、未解決として追跡する（10pt 上付きの相対移動が期待 3.3pt に対し 3.5pt）。今回 scroll を修正済みとは扱わない。OMML・共有フォントメトリクス・タブ等は変更せず、本 issue の残件は open を維持する。

## 2026-11-17: scroll の行基準線と run 位置

- scroll の同一行を pages と同じ最大 run サイズの近似基準線に揃え、各 run の rise を引く。異なる rise の run を結合しない。直前の上下付き係数修正で残した scroll の位置無視に対応する。
- mixed-size の座標差は意図した修正。通常同サイズ・位置0の合成全文書と、mixed-size を含む pages の BDF SHA256 を修正前から固定して不変を検証する。幅・行高・文字と改行を保持する。
- これは固定上流の共通 baseline-minus-shift 契約に沿う限定修正であり、フォント ascender/descender による上流の絶対基準線一致は未達。共有 fontset・OMML・その他装飾の完全互換は別課題として open を維持する。

## 2026-11-17: DOCX run の横倍率

- 既に解析済みの `w:w` を文字幅に適用し、その後に文字間隔を加算する。折返しとタブ先読みも倍率を使い、異なる倍率の run を pages/scroll で結合しない。
- 50/100/200%、正負間隔、混在倍率、ASCII/CJK/補助漢字、実描画幅と基準線を検証する。通常100%の合成全文書は旧baseから取得した SHA256 と一致させる。
- 私有モデルのみの変更で、bar・leader・note・bookmark・field は既存倍率1を維持する。field展開・実フォントメトリクス・OMML は対象外で、本issueの全体完了は主張しない。
