# MEGASOFT DXF サンプルの upstream 表示差と日本語文字化けを調査する

Status: done
Model: unknown
Created: 2026-11-13
Updated: 2026-11-18
Branch: research/20261118-dxf-megasoft-completion

## 概要

MEGASOFT の 2D / 3D DXF サンプルについて、固定した shibukawa/bdf と bdf.mbt の表示差を比較し、修正可能な単位に分解する。2DDXF_Sample.dxf の日本語文字化けを優先して切り分ける。

## 背景

出典: https://www.megasoft.co.jp/3darchi_pro/data.php

同ページは 2DDXF_Sample.zip と AutoCAD.zip を CAD サンプルとして配布している。3D ファイルには敷地・建物・小物を含み読み込みに時間がかかる旨の注意がある。

確認対象は利用者提供の次のファイル。原本の公開リポジトリへの追加は行わない。

| ファイル | bytes | SHA256 |
|---|---:|---|
| 2DDXF_Sample.dxf | 241601 | 0fa79313956d72ca84128a8f299407395f9e0f501e46bbb20d4d6edc8f501c0e |
| AutoCAD.DXF | 7511158 | 2f7661780f99e22ad36a4a1af9412c0ab2a6972dc33beb31ca92eb321cccbb19 |

## 問題

利用者報告: upstream と表示内容が異なり、2DDXF_Sample.dxf では文字化けも発生する。表示差のエンティティ別内訳と画面再現は未検証。

ローカルで確認した事実（bdf.mbt main ea2d633a7c465fd60ee9244878357f80ece3f3ab）:

- 両添付には `$ACADVER` と `$DWGCODEPAGE` が存在しない。
- 2D 添付は UTF-8 strict decode が byte 4791 で失敗し、CP932 strict decode は成功する。UTF-8 replacement decode では 10527 個の U+FFFD が生じる。
- `convert/dxf/dxf_read.mbt` の `read_tags` は先頭 8192 bytes に `ansi_932` / `shift_jis` がある場合のみ Shift-JIS を選び、それ以外は UTF-8 lossy decode を行う。2D 添付にはこのマーカーがないため、現行分岐で情報を失うことが静的に確認できる。
- AutoCAD.DXF は UTF-8 / CP932 の両 strict decode に成功する。2D と同一原因であるとは判断しない。
- upstream の実変換・画面比較はまだ実施していない。上記は文字デコード経路の証拠であり、全表示差の根因確定ではない。

## 目標

同一入力・表示条件による差分証拠を揃え、文字デコード、フォント、図形・座標等を分離して最小の修正 issue を起こせる状態にする。

## 対象外

無根拠なエンコーディング固定、全 DXF 機能の一括実装、他 CAD 形式、原本サンプルの再配布。

## 提案する方針

1. upstream のバージョンまたは commit と bdf.mbt commit を記録し、固定した upstream binary から同じ入力の比較基準を実行時生成する。
2. viewport・倍率・背景・フォント条件を揃えて両サンプルを変換し、描画と抽出文字を比較する。
3. `convert/dxf/dxf_read.mbt` / `dxf_draw.mbt` と upstream の対応実装を比較する。コードページなし、UTF-8、CP932、Unicode escape の入力を区別する。
4. 差をエンティティ、文字列、位置、欠落、色・線種等に分類し、原因ごとの修正 issue に分割する。文字化けについては原本を含まない自作最小 DXF を作る。
5. 出典ページ上のダウンロード案内だけでは再配布許諾を確認できない。原本を公開 fixture にせず、ローカル検証用の取得手順とハッシュを記録する。追加許諾が確認できた場合のみ別途判断する。

## 受け入れ条件

- [x] 両サンプルの固定 upstream / bdf.mbt 比較結果を、使用 commit と表示条件付きで記録する。
- [x] 2D のデコード後文字列と描画グリフを分離し、文字化け原因と最小再現ケースを確定する。
- [x] AutoCAD.DXF の差を独立に分類し、2D の原因を推測で流用しない。
- [x] 未再現・対象外・差なしの項目も記録し、根拠に基づく修正 issue を作成する。
- [x] 原本や許諾不明の派生画像を公開リポジトリに含めない。

## テスト計画

- SHA256 とファイルサイズを照合する。
- 固定 upstream binary と bdf.mbt converter に同じ入力を渡して、テキスト・描画命令・画像を比較する。
- CP932 / UTF-8 / コードページ欠落 / Unicode escape の自作 fixture で decode 結果を検証する。
- 修正時には `moon test convert/dxf --target js` および対応する既存 DXF 回帰テストを実行する。

## リスク

コードページなし入力の推定は曖昧であり、UTF-8 を破壊しない判定と明示設定の必要性を検討する。3D サンプルは投影・エンティティ対応差と性能差もあり得る。upstream も完全な正解ではなく、差分を仕様確認せず追従しない。

## 変更履歴

`CHANGES.md` impact: no

## 注記

本 issue は調査登録であり、表示改善完了を意味しない。実装 issue 作成時に利用者向け変更履歴を改めて判断する。
- 2026-11-18: 原調査5条件を独立受入で確認。配布provenanceの限界と未検証を明記し、修正は3後続open issueへ分離。

## 実装進捗（2026-11-13）

ASCII DXF の文字デコードに、固定 upstream `a5e4d7a` の保守的な
Shift-JIS 推定条件を接続。コードページ欠落／既定 ANSI_1252 に限り、
UTF-8 でなく、Shift-JIS 解読が成功し、かな／第一水準漢字の先行バイトを
2組以上含む場合に推定する。UTF-8 と AC1021 以降の優先は維持する。
明示コードページは header tag から取得し、8192 bytes 上限と本文内文字列の
誤検出を除去した。合成 fixture でコードページ欠落、既定、明示、UTF-8、
近代版、曖昧な半角／西欧文字、不正byte、長いheaderを分離して検証する。

これは文字デコードの限定修正であり、原本の描画差・3D差・全codepage対応や
binary DXF の decode 対応を完了したものではない。本Issueはopenを維持する。

Validation: DXF JS tests pass (9/9), including existing binary-DXF regression. Independent review found no blocking regression. Native/wasm-gc tests could not start because the local Moon core bundle lacks bigint.mi; not a test failure. Inference currently inspects the complete ASCII file rather than individual string tags, so malformed trailing bytes can differ from upstream. Full drawing parity is still open.

## 2026-11-15 追加検証

- 公開元から取得した 2 ファイルの SHA-256 は上記と一致した。原本と派生画像はリポジトリに追加していない。
- main `fe3c1050` に修正 `a4853350` を適用し、DXF テストは js / wasm-gc / native の各 9 件と `node compat/converter/phase5-test.mjs` の 15 fixture が成功した。以前不足していた Moon core は作業用コピーに各ターゲットをビルドして解消した。
- 同じファイルを `@bdfkit/convert-all` 0.2.1 の固定 WASM（SHA-256 `6ec4ad1693bd5a51c5036a03826b290d0b42ac907e3d04bda525fbb68569ece5`）と修正後の JS Worker で比較した。Chromium、フォント未指定、既定の変換条件を使用。これは該当 WASM バージョンの比較であり、source commit `a5e4d7a` から新たにビルドした binary の比較ではない。
- 2D は双方とも最初のビューが 1 ページ・body レイヤで、ページ寸法は約 1190.55 × 1061.32 pt。抽出文字の置換文字は双方 0 件だが、テキスト索引は upstream 86 run、修正後 60 run で一致しない。これは文字デコードの改善を示すが、文字列やグリフの一致を示さない。
- AutoCAD.DXF は双方とも最初のビューが 1 ページ・body レイヤ、同じ寸法、テキスト索引 0 run。2D とは独立の描画比較が必要であり、文字化けを原因と断定しない。
- 両者ともフォントなしの警告を返した。描画命令・画像の比較、グリフの確認、差分の分類と修正 Issue の分割、固定 source commit でビルドした upstream との再比較は未実施のため、本 Issue は open のままとする。

## 2026-11-18 固定バイナリでの追加調査

対象はmain `9be8469b6a30eb50d5054f41d159a9031834a61f`。両原本のbytes/SHA256は冒頭表と完全一致。
比較上流は既存の `@bdfkit/convert-all` 0.2.1 WASM、SHA256 `6ec4ad1693bd5a51c5036a03826b290d0b42ac907e3d04bda525fbb68569ece5`。
公式npm registryのexact0.2.1 metadataはgitHead `4f9af52dca60be1eb0daade39f7dc41d6a1fe431` を示す。
lockfile integrity、既存cache tarballの公式SHA512/SHA1、tarball内WASMと実行binaryのbyte一致を照合した。
これは配布者provenanceによるsource revisionの紐付けであり、`a5e4d7a`との同一性やsourceからの再現buildを証明するものではない。
比較方法と自作7fixtureは [再現手順](../../compat/dxf/investigation/README.md) に保存した。

### 表示条件と文字層の分離

Chromium `156.0.8078.4`、viewport 1400×1200、deviceScaleFactor 1、scale 1、同一 `@bdfkit/render` 0.2.1。
既定変換で双方の第1view第1pageを同じPageRendererへ渡し、初期背景は白。BDF内部の背景fillは保持するため、最終背景色は同一とはならない。
別の診断passではローカルNotoSansCJK-Regular.ttc（SHA256 `b76b0433203017ca80401b2ee0dd69350349871c4b19d504c34dbdd80541690a`）をFontFaceとして明示loadし、両canvasのfamilyだけをAuditJPへ置換した。
font-size、位置、transform、変換時の推定metricsは変更しない。これは製品のfont指定設定ではなく、fallback差を分離する診断用adapterである。
双方のfont statusはloaded、document.fonts.checkはtrue、fontの第0face cmapは2Dの非空白51codepoints全てを含む。
固定font画像を独立に確認し、双方とも日本語グリフは可読でtofuやU+FFFDを認めない。
font原本、サンプル、派生PNG/BDF/JSONはGitに含めない。

### 2Dの分類

- 元入力は60 TEXT。上流の索引/canvas fillTextは86run、候補は60run。上流は26個の㎡を別runへ分割する。
- 候補60runには各末尾U+000Dが残り、上流には無い。CR除去後の文字列連結は完全一致するが、これは根因診断であり無条件な空白正規化によるparity成功とは扱わない。
- 自作CP932ヘッダなし、明示ANSI_932、UTF-8 LFの日本語は双方一致。CRLF自作TEXTのみ候補にCRが1個残り、`read_tags` のLF split後value無変更と対応する。Unicode escape自作例は上流日本語に対し候補literalとなる。
- 従って過去の置換文字問題は現在の2Dでは再現せず、文字tag終端/escape、run分割、font/style/metricsの差を分離できる。未知の全codepageやbinary DXFの新規保証ではない。
- 同じAuditJPでも候補57runは14.9243px、上流83runは21.3205px。残り各3runは19.8991px/28.4273px。約0.7倍のサイズ差があり、重なりやanchorの全面一致は未達。通常passの候補sans-serifと上流MS Gothic等のfamily差も別に残る。
- POINT6件が上流strokeから候補fillとなり、strokePath721/715、候補fillPath6。背景は上流0x212830ff/候補0x303821ff。色・文字サイズ・形状を混ぜた画素差をglyph単独の差と解釈しない。

### AutoCADの独立分類

- 全2120 POLYLINEと88119 VERTEX、TEXT0。索引/fillTextとも双方0で、日本語の原因を流用しない。
- 双方strokePath2120でも形状は異なる。候補はpolyfaceのface-index VERTEXの座標(0,0,0)を通常頂点へ混入し、原点に集まる放射状の誤線となる。
- 自作4座標+1面索引の `polyface-square.dxf` で再現。上流は索引1/2/3/4に従う閉じた四角、候補は原点を含む5点折線となりboundsも変わる。元sample由来の座標はfixtureへ転記していない。
- strokeColor変更数は509/474で色集合も違い、候補ACI10以降のHSV近似が別要因。2D同様の背景差もある。投影/全視点/隠線処理や全エンティティ対応は未検証で、2120という件数一致をgeometry一致としない。

### 残件と検証範囲

- [文字tag CRLF/Unicode解釈](../open/20261118-dxf-string-tag-decoding.md)。
- [polyface索引/bounds/辺](../open/20261118-dxf-polyface-indexed-geometry.md)。
- [DXF appearance/style/size/ACI/POINT](../open/20261118-dxf-appearance-parity.md)。共有fontsetの変更は既存fontset issueと調整する。

JS DXF scoped12/12 PASS、browser/native_converter_worker JS build成功。実原本2件と自作7件の比較は完走。
今回の調査ではruntime変更、全体テスト、native/wasm再実行、実AutoCADアプリ比較、全font/全viewport再現は行っていない。
原本/画像再配布許諾は未確認であり非公開のまま保持する。
差の分類と後続issue分割まで進め、上流binary/source commitは配布者provenanceの範囲で確認した。後続修正やDXF全面parityは未完了。

独立受入は原5条件、実画像、固定fontと配布provenanceの鎖を確認した。
原調査は完了とし、修正自体は上記3後続issueに残す。
比較runnerは既知の認可済み2原本と自作fixture専用であり、外部timeoutが必須。任意入力へのmemory/output安全性を保証しない。
