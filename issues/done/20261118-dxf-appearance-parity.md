# DXF文字サイズ・styleと背景・ACI・POINTの表示差を分離して修正する

Status: done
Model: OpenAI dot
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

- [x] 自作TEXT/STYLEでfamily・height・anchorとglyphを層別比較する。
- [x] ACI代表値/明暗背景/POINTの合成fixtureで仕様と期待値を固定する。
- [x] 共有fontsetへの影響と残る配置差を明記し、全面描画parityを過大主張しない。

## テスト計画

自作fixtureを同一固定upstream/candidate、明示font条件で比較する。
`moon test convert/dxf --target js`、wasm-gc、nativeと既存phase5回帰を実行する。

## リスク

上流の出力を仕様上の唯一の正解とせず、既存の正常入力やlegacy挙動を壊さない。

## 変更履歴

`CHANGES.md` impact: yes。DXF-local の見える変更として記載。

## 注記

原3条件の実装・独立再検証を完了した。ソース原本や派生画像はGitに含めない。

共有metricsは [fontset issue](../open/20261109-parity-fontset-metrics.md) と調整する。
- 2026-11-18: Original three scoped acceptance conditions verified; broader CAD limits remain explicit.

## 実装の範囲と根拠（2026-11-18）

固定候補 `112bb5120e3474e366c4cd922584b0e58665ca57`。
STYLE table 未解析で group 7 の style 名を直接 family にしていた問題を解消した。
TEXT の高さは em ではなく cap-height であり、既存 CAD font metrics を使って `height / cap` に変換する。
既定 cap 0.7 に由来するサイズ差を DXF 内で直し、共有 font/canvas/renderer/metrics は変更していない。
STYLE の高さ fallback、既知 TTF/SHX代替 family、big-font、ACAD family/装飾 flags、TEXT の anchor/fit/width/mirror/oblique を扱う。
未知 TTF 名の接尾辞から勝手に bold/italic を推測しない。

ACI は HSV 近似を固定 palette（dark 256値、light 27差分）へ置換した。
暗背景は `#212830`、light の BYBLOCK 初期色は黒とする。
POINT は固定半径 fill でなく PDMODE/PDSIZE の stroke とし、相対サイズは既存 view 確定後に描く。
単独零長 POINT の bounds では上流と同じ 1-unit model fit を用いる。

## 比較の境界

実行 oracle は `@bdfkit/convert-all` 0.2.1 の固定 WASM。
配布者 gitHead は `4f9af52dca60be1eb0daade39f7dc41d6a1fe431` であり、再現 source build を主張しない。
参照 Go source snapshot と配布バイナリが同一だとは推測せず、合成入力の実行出力で確認する。
light の登録 parameter は上流 `background=light`、候補の既存入口は `light=true` のため、比較 adapter は両指定する。
入口の差を色の一致で隠さない。

MTEXT の全書式、TEXT の `%%` control codes、実 SHX 輪郭、非 +Z OCS、paper-space、任意入力の finite/メモリ安全性は本変更で完成させていない。
推定 font metrics / 未指定 font の OS fallback に関する既存制約は残る。
AuditJP 固定は診断用の family-only override であり、製品の font 解決動作とは別に評価する。

非公開の原本診断（修正前後の調査用）では `5ddb8581` で2Dの86 canvas glyph callsが全文字・サイズ・transform・位置まで一致した。
ただし文字indexの分割は上流86 / 候補60のままであり、この一致をindex一致とは扱わない。
AutoCAD は同候補で2120 pathsと2632描画commandsが一致したが、全CAD/全画素parityの保証ではない。
原本・派生BDF/PNG/JSONは公開しない。

## 受入結果

- 固定 runtime `112bb5120e3474e366c4cd922584b0e58665ca57`、最新確認済み moon 0.1.20261117 / moonc 0.10.21。
- DXF JS / wasm-gc / native 各25/25 PASS（既存EOF/binary/string/polyface回帰を含む）。
- phase5 実Worker 16 fixtures PASS。既知 draw.io fit 差は従来分類のまま。
- string-tag oracle 20/20 全文 exact。
- polyface oracle 13 geometry/color exact、通常polyline2既存差、signed-min1上流trap/候補安全を別分類。全16parityとは呼ばない。
- 独立 appearance 77比較：通常43+未知/既知TTF4、light ACI12、AuditJP18。
  paths/fonts/textstate/colorsは全exact、AuditJP18はglyph callsとPNG bytesも全exact。
- 公開再現用 [appearance probe](../../compat/dxf/appearance/README.md) を追加。
- 全repository aggregate / release / npm公開は本局所受入で未実施。

このdoneは上記3条件の完了を表し、残すMTEXT/SHX/OCS/文字index分割等を解決済みとはしない。
