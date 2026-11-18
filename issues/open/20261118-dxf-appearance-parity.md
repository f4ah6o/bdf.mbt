# DXF文字サイズ・styleと背景・ACI・POINTの表示差を分離して修正する

Status: open
Model: unknown
Created: 2026-11-18
Updated: 2026-11-18
Branch: fix/20261118-dxf-appearance-parity

## 概要

幾何と文字コード以外のDXF表示差について、固定上流との相違を利用者向け仕様判断付きで修正する。

## 背景

[MEGASOFT調査](../done/20261113-dxf-megasoft-parity-investigation.md) のmain `9be8469b` と固定npm0.2.1 WASM比較で分離した。
原本の派生物でない [自作fixture](../../compat/dxf/investigation/README.md) を利用する。

## 問題

同じNotoSansCJK familyに固定しても2Dの候補font-sizeは上流の約0.7倍（14.9243/21.3205）。元の指定familyは候補sans-serif、上流MS Gothic等。default背景は候補0x303821ff、上流0x212830ff。AutoCADはpath数2120が同じでもstrokeColor変更数474/509と色集合が異なり、候補ACI10以降は固定paletteでなくHSV近似。2D POINT6件も上流strokeから候補fillへ変わる。

## 目標

再現した差を最小範囲で解消し、仕様上の意図差を明記する。

## 対象外

原本の再配布、全CAD対応、DOCX/PDFの変更、根拠のない共有renderer改変。

## 提案する方針

DXFに固有なSTYLE解決・高さ/anchor変換、ACI/default背景、POINT表現を独立に評価する。font全体のmetrics修正は既存fontset issueと調整し、rendererへ無根拠な倍率を加えない。

## 受け入れ条件

- [ ] 自作TEXT/STYLEでfamily・height・anchorとglyphを層別比較する。
- [ ] ACI代表値/明暗背景/POINTの合成fixtureで仕様と期待値を固定する。
- [ ] 共有fontsetへの影響と残る配置差を明記し、全面描画parityを過大主張しない。

## テスト計画

自作fixtureを同一固定upstream/candidate、明示font条件で比較する。
`moon test convert/dxf --target js`、wasm-gc、nativeと既存phase5回帰を実行する。

## リスク

上流の出力を仕様上の唯一の正解とせず、既存の正常入力やlegacy挙動を壊さない。

## 変更履歴

`CHANGES.md` impact: yes（修正実装時。調査登録のみの現在は変更しない）。

## 注記

未実装。今回の調査は公開サンプルをローカルで読むだけで、ソース原本や派生画像はGitに含めない。

共有metricsは [fontset issue](20261109-parity-fontset-metrics.md) と調整する。
