# DXF POLYLINEのpolyface頂点索引を描画とboundsに反映する

Status: open
Model: unknown
Created: 2026-11-18
Updated: 2026-11-18
Branch: fix/20261118-dxf-polyface-indexed-geometry

## 概要

polyface face-index recordを通常頂点として描画する誤線を、一般polylineと分離して修正する。

## 背景

[MEGASOFT調査](../done/20261113-dxf-megasoft-parity-investigation.md) のmain `9be8469b` と固定npm0.2.1 WASM比較で分離した。
原本の派生物でない [自作fixture](../../compat/dxf/investigation/README.md) を利用する。

## 問題

AutoCAD sampleは2120 POLYLINE、88119 VERTEXでTEXTは0。候補がface-index recordの座標(0,0,0)へ線を伸ばす。原本を含まない `polyface-square.dxf` の4座標vertex+1索引recordでも、候補は5点の折線となりboundsも変わる。上流は1/2/3/4索引に沿う閉じた面辺となる。

## 目標

再現した差を最小範囲で解消し、仕様上の意図差を明記する。

## 対象外

原本の再配布、全CAD対応、DOCX/PDFの変更、根拠のない共有renderer改変。

## 提案する方針

POLYLINE bit64とVERTEX flags/71–74索引を識別する。面索引を座標集合/boundsから除き、負索引の不可視辺、三角/四角、無効索引を定義する。通常polylineのbulge/閉路を巻き込まない。

## 受け入れ条件

- [ ] 4頂点四角と三角polyfaceで不要な原点接続がなくboundsも正しい。
- [ ] 負/範囲外/ゼロ索引・複数面・通常polylineを合成fixtureで検証する。
- [ ] 固定上流とのpath/座標/色の差を分離し、原本や派生画像を再配布しない。

## テスト計画

自作fixtureを同一固定upstream/candidate、明示font条件で比較する。
`moon test convert/dxf --target js`、wasm-gc、nativeと既存phase5回帰を実行する。

## リスク

上流の出力を仕様上の唯一の正解とせず、既存の正常入力やlegacy挙動を壊さない。

## 変更履歴

`CHANGES.md` impact: yes（修正実装時。調査登録のみの現在は変更しない）。

## 注記

未実装。今回の調査は公開サンプルをローカルで読むだけで、ソース原本や派生画像はGitに含めない。
