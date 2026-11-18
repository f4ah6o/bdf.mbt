# DXF POLYLINEのpolyface頂点索引を描画とboundsに反映する

Status: done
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

- [x] 4頂点四角と三角polyfaceで不要な原点接続がなくboundsも正しい。
- [x] 負/範囲外/ゼロ索引・複数面・通常polylineを合成fixtureで検証する。
- [x] 固定上流とのpath/座標/色の差を分離し、原本や派生画像を再配布しない。

## テスト計画

自作fixtureを同一固定upstream/candidate、明示font条件で比較する。
`moon test convert/dxf --target js`、wasm-gc、nativeと既存phase5回帰を実行する。

## リスク

上流の出力を仕様上の唯一の正解とせず、既存の正常入力やlegacy挙動を壊さない。

## 変更履歴

`CHANGES.md` impact: yes（polyface索引・bounds・安全な無効値処理を記録済み）。

## 注記

実装済み。元の実原本・派生画像はGitへ含めず、合成回帰と集計結果のみ公開する。
- 2026-11-18: 原3条件を3targetと独立geometry比較で確認。既存ordinary差と上流trap、安全意図差を分離し保持。

## 2026-11-18 実装・受入

固定runtime/test候補 `7fcb0187` はPOLYLINE bit64だけを新経路へ分離する。
VERTEX bit64の座標を配列へ入れ、bit128のみのrecordは71–74の面索引とする。
既出座標だけを参照し、末尾ゼロは三角形等の短い面として扱う。負索引はその始点からの辺を非表示とし、次の負索引は絶対値を終点として参照する。
面recordの座標をpath/boundsへ入れず、無効値を跨ぐshortcutも作らない。

無効・範囲外・非整数・非有限の索引は整数化/abs前に拒否し、非有限座標はslotを残して関係辺を省略する。
非整数を上流の整数castへ合わせず安全に無効とする意図差がある。
1面最大4辺、頂点数と面数に線形の処理であり、任意DXF全体のmemory保証ではない。
通常polyline、appearance、共有font/renderer、DOCX/PDFは変更していない。

- DXF JS/wasm-gc/native各19/19 PASS（既存15回帰維持、非有限slot保持の追補テストを含む）。同日公式latest一致のmoon0.1.20261117/moonc0.10.21を使い、global SDK/coreは変更しない。
- browser/native Worker JS build成功。phase5実Worker16fixture、DXF string-tag20 exact比較も成功。既知draw.ioのfit差は全形式parityと混同しない。
- 独立synthetic16caseのうち13件は固定上流と全path verbs/float座標およびstroke colorが完全一致。ordinary closed/bulge2件は以前からの差として別々に記録し、非bit64経路が不変であることを確認した。この2件はparity PASSではない。
- signed-min(-2147483648)は固定上流WASMがunreachableでtrap。候補は有限な残存辺を返す安全性確認であり、上流一致として数えない。
- [公開synthetic回帰](../../compat/dxf/polyface/README.md) の16入力は独立generatorと全SHA一致、整理後scriptも13一致/2既知差/1上流trapの分類で再実行成功。
- 認可済みローカルAutoCAD原本の再比較では入力SHA不変、2120pathのverbsと510676座標が上流と全一致、最大座標差0。独立受入でも同じ結果を確認。色/背景の違いは残り、画面全体の一致とは主張しない。原本・PNG・BDF・原本由来JSONは非公開のまま。
- 固定上流はnpm0.2.1 WASM SHA `6ec4ad1693bd5a51c5036a03826b290d0b42ac907e3d04bda525fbb68569ece5`、配布者gitHead `4f9af52d`。source再現buildは未実施。
- 固定runtime独立レビューAPPROVE。原3条件達成でdoneとするが、polygon mesh、全OCS/camera、全CAD、full aggregate/releaseは未検証。
