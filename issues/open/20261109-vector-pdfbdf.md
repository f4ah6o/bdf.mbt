# vector/pdfbdf との差分: export/pdf の出力を上流に合わせる

Status: open
Model: unknown
Created: 2026-11-09
Updated: 2026-11-22
Branch: feat/20261109-vector-pdfbdf

## 概要

上流 `vector/pdfbdf`（4,801 行）は BDF を PDF に書く。MoonBit の `export/pdf`（1,717 行）が同じ役割を担うが、グラデーション、タイルパターン、SMask、JPEG パススルー、SVG、影が未対応。差分を埋める。

## 背景

`vector/pdfbdf` の API は `Write(w io.Writer, doc *bdf.Document, opts *Options)` で、BDF を PDF に書く。`export/pdf` の `write_document` / `write_bytes` が同じ方向。`convert/pdf` は逆方向（PDF を読む）で別パッケージ。`vector/internal/export`（532 行）は数値整形とペンを共有する。

## 問題

`export/pdf` はグラデーションを単色で近似し、パターンを単色で描き、影・フィルタ・画像を落とす。上流は axial/radial shading、conic をメッシュで、タイルパターン、SMask、JPEG パススルー、SVG 画像、影のラスタライズに対応する。

## 目標

`export/pdf` が上流 `vector/pdfbdf` の出力に一致する。

## 対象外

`convert/pdf`（PDF を読む方向）。`vector/psbdf`（別 Issue）。

## 提案する方針

上流の `content.go`、`paint.go`、`image.go`、`shadow.go`、`text.go`、`tags.go`、`pdfa.go` を順に移植する。`vector/internal/export` の数値整形とペンを共有する。まず axial/radial shading とタイルパターンから着手し、SMask、JPEG、SVG、影を続ける。

## 受け入れ条件

- [x] `export/pdf` が axial と radial の shading を出力する（不透明 stop など下記の対応条件内）
- [ ] conic グラデーションがメッシュとして出力される
- [ ] タイルパターンが出力される
- [ ] SMask が出力される
- [x] JPEG が再エンコードされずに格納される（対応 RGB / Gray 8-bit DCT stream）
- [ ] SVG 画像が画像として出力される
- [ ] 影がラスタライズされて出力される
- [ ] `moon test --target js`、`--target wasm-gc`、`--target native` が green

## テスト計画

- `moon test --target js`
- `moon test --target wasm-gc`
- `moon test --target native`
- 上流 fixture の BDF を PDF に書き、上流の出力と比較する

## リスク

上流の `vector/internal/export` は `vector/psbdf` と共有される。先に共有部分を切り出すか、`export/pdf` 内に閉じるかを決める。

## 変更履歴

`CHANGES.md` impact: yes

項目案：

- `export/pdf` がグラデーション、タイルパターン、SMask、JPEG、SVG、影を出力できるようになりました。

## 注記

上流の行数は `vector/pdfbdf` 4,801 と `vector/internal` 750。`export/pdf` は現在 1,717 行。

## 2026-11-15 の進捗

- 不透明の axial / radial グラデーションを PDF shading pattern として矩形・パスの塗りと線、および文字の塗りに描画する。座標変換、複数 stop の stitching function、グローバル alpha を扱う。
- stop が不透明で、0 と 1 の両端を持ち、PDF の数値変換後も重複しない場合に限定する。透明 stop、両端のない stop、重複 stop、conic、pattern、gradient の文字 stroke、画像・影は未対応として残る。対応外のグラデーション塗りと線は単色に近似し警告する。文字の線に shading を指定すると Poppler で文字が消えるため、単色で出力する。
- `npm run test:pdf-gradient` は Poppler `pdftoppm` を必要とし、平行移動した軸・放射グラデーション、even-odd パス、パスと矩形の線の色を実際の描画ピクセルで確認する。`moon test export/pdf` は js / wasm-gc / native 各 9/9、配布物の pack/install smoke は Node 32/32 と Chromium が成功した。残件があるため Issue は open に維持する。
- 描画中の save / restore で変更可能な状態が共有され、透明度等が後続の描画に漏れる問題を修正した。半透明グラデーションの後に不透明の単色図形を描く Poppler 回帰を追加した。
- 指定のない色は黒とし、文字描画モードを PDF の文字オブジェクト内に置く。文字の塗り・線と既定色も Poppler で確認する。

## 2026-11-17: JPEG DCT passthrough

- export/pdf のIMAGE/IMAGE_SUB省略をRGB/Gray 8-bit JPEG DCT passthroughへ拡張。元streamを再圧縮せず、hash cacheを全page/child objectで共有、source crop・負寸法・y反転・global alphaをq/Q隔離で描画する。smoothingはSave/Restore対応、同hash初回値を使用。
- segment/scan/table/EOI境界とEXIFのII/MM offset/countを検証。CMYK/YCCK、EXIF変換、壊れたmetadata等はfallback decodeせず警告。固定上流のSOF即returnより厳格な受入境界と明示ColorTransformを文書化。entropy pixel復号/完全validity検証ではない。
- 非有限image/crop/alphaとoverflow配置を省略、Transform/Translate/Scale/UseAtの非有限値を警告して無効PDF数値を出さない。PNG/SMask/SVG/decoder、shadow/filter等は対象外、本issueはopen維持。
- scoped `moon test export/pdf` は JS / wasm-gc / native 各 14/14 PASS。独立 synthetic 63 cases は DCT byte一致、Poppler全pixel最大差0でPASS。固定 code HEAD `c6671360` の全repo check/test/buildも3targetで成功（JS 7103/7103、wasm-gc 7018/7018、native 7016/7016）。同HEADで独立63casesも再生成・再描画PASS。独立reviewは別途実施する。

## 2026-11-17: PNG and image alpha masks

- noninterlaced 8-bit RGB/Gray/RGBA/GrayAlpha/indexed+tRNSをbounded decodeし、straight pixel planesとSMaskを出力。全5row filters、CRC/chunk順序/zlib全消費・Adler/長さ上限を検証。JPEG placement/cache/state契約を再利用する。
- input/filtered bytes各64MiB、16Mi pixelsを上限とする。unsupported depth/interlace/APNG、色管理metadata、EXIF変換は警告して省略。Go palette丸めとGray最適化との差を明示し、PNG完全移植とは扱わない。
- 独立Go PNG 89fixtures（subset受入60/拒否29）を使用。Poppler116casesは独立straight-color referenceと全pixel差0。上流palette変換との差は縮小1caseで最大30として別記録し、完全上流一致を主張しない。固定 code `ceb34798` でscoped各105/105、全repo check/test/build（JS7194、wasm-gc7109、native7107）全PASS。PNG116/JPEG63PDFも同HEADで再生成・再描画PASS。独立reviewは別途。本issueはopen維持。

## 2026-11-18 現状の整理

上記 JPEG と PNG の実装は main に統合済み。PNG alpha からの image SMask は対応済みだが、一般 group / soft mask の全契約を満たすとは確認していないため、SMask の包括条件は未チェックとする。conic、tile pattern、SVG、shadow と透明 gradient 等は残る。過去の test 件数は各固定 commit の結果で、最新 main を再実行した結果ではない。完了条件は未達のため open を維持する。

## 2026-11-18: supplementary Unicode text strings

- PDF Title/Author/URI text-string serialization now preserves supplementary
  Unicode characters as UTF-16BE surrogate pairs, reusing the existing local
  code-unit encoder. Existing ASCII/BMP/control/empty string bytes stay unchanged.
- Focused tests cover U+10000/U+10FFFF, emoji, supplementary ideographs,
  Japanese mixtures, and actual PDF metadata/link round-trip. This does not
  change URL encoding policy, font glyph rendering, tagged structure or the
  remaining vector-export features. The issue remains open.


## 2026-11-18: group 内 CLEAR_RECT の限定修正

- `export/pdf/content.mbt` は通常の Save/Restore と別にgroup深度を持ち、group内の CLEAR_RECT を白塗りせず `CLEAR_RECT in a group is not applied` と警告して省略する。公開 upstream `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22` の `vector/pdfbdf/content.go:888–908` に合わせた限定挙動。
- nested group、内側group終了後の外側group、通常Save、Use/UseAt内のclear、group終了後の通常clear、既存mask skipとgroup内maskの復帰をsynthetic回帰で検証する。group合成・透明度・blend・soft-mask・gradient・画像・fontは再設計しない。
- 修正前JSは116中115成功、group省略の新規テストが失敗。opaque syntheticの32PDF（8 mode × clear有無 × before/after）をPopplerで描画し、5group modeでは修正後とclear省略controlが全pixel一致、修正前とは差がある。plain/通常Save/maskのPDFは修正前後でbyte完全一致。group後のclearは白を維持する。これは透明groupの正確な合成や完全上流パリティを示さない。
- 最終JS / wasm-gc / native は各117/117成功。独立レビューは別途確定する。full-repository/corpus比較は未実行。包括的なvector export条件は未達のためissueはopenを維持する。

- 対応範囲は、各 object 内で開始・終了が対応する balanced な group 構造。object をまたぐ不整合な GroupBegin/GroupEnd や壊れた入力の状態回復は未対応で、今回の変更では再設計しない。

### 2026-11-20 PDF の楕円弧

BDF の楕円弧を PDF に出力するとき、開始・終了角、方向、回転と既存サブパスへの接続を反映する。
塗り、線、クリップで同じパス変換を使う。
公開 LibreOffice の `vary_color.xlsx` と `strict_chart.xlsx` を印刷 PDF に変換し、プロット内で各扇形の色が残ることを確認した。
製品の PDF 出力では原弧を三次ベジェ曲線で近似するため、固定 Go との比較では輪郭のラスタ差が残る場合がある。
SVG や他の PDF 出力差を含む元の受け入れ条件は引き続き追跡する。

### 2026-11-22 限定 conic gradient fill

不透明 stop と不透明描画状態を持つ長方形・単一輪郭パスの塗りを、RGB の
Type 4 メッシュと既存の PatternType 2 で出力する。
固定 Go と同じ180個の独立三角形を使う。
0/1 の端点と2〜64個の有効 stop、描画域・変換の境界、
1文書当たり128メッシュの上限を設けた。
透明 stop、非単位の描画時不透明度、線・文字、配置付き・繰り返しパス、
複数の部分パス、符号付き面積が相殺する輪郭、無視された変換、
メッシュの内接範囲外は従来の代替出力を維持する。

[合成 fixture の比較手順](../../compat/pdf_conic/README.md)で、固定 Go と
2件のデコード済みメッシュ全バイト、Poppler で軸・継ぎ目・変換・
クリップ・後続の通常塗りの代表画素が一致した。
既存の軸/放射 gradient fixtures 9件の PDF バイト列と警告は変更前と
一致し、`export/pdf` tests は JS / wasm-gc / native 各134件通過した。
PDF 全体の互換性、透明 gradient や一般 SMask、tiles、SVG、shadow は
対象外。親 issue は open を維持する。

### 2026-11-22 限定 RepeatXY PNG tile fill

不透明な PNG を使う RepeatXY の長方形・単一の正確な長方形輪郭を、
色付き PatternType 1 のタイルとして出力する。
PNG サイズ・寸法と取得/デコード試行回数、発行する pattern 数、
変換後のセル間隔と1回の塗りの繰返数を制限する。
透明、他の repeat modes、任意パス・変換、他形式のタイルは従来通り。
タイル専用画像を分離し、通常 IMAGE / IMAGE_SUB のキャッシュと平滑化設定を変えない。

[合成比較](../../compat/pdf_tile/README.md)で、固定 Go と長方形、回転・
クリップ付き輪郭、PPTX pct5 の pattern/cell と代表画素を照合した。
実際の PPTX 変換から得られた8×8不透明 PNG と両軸の0.75倍・非ゼロ原点
(37,73) pt を確認し、原点を1pt変えると Poppler の画素検査が差を検出した。
通常画像とクロップのそれぞれを前後に置く4件で直接画像の XObject と画素が変わらず、
タイルなし2件と旧 gradient 11件で PDF bytes と警告も一致した。JS / wasm-gc / native の
`export/pdf` tests は各142件通過。親イシューは open を維持する。

### 2026-11-22 限定 SVG 画像の書き出し

単独 SVG のうち、有限・有界な viewport と比例する viewBox を持つ
不透明単色の rect / circle を、通常の BDF IMAGE から PDF の RGB
画像と必要な透明度画像に書き出す。BDF 側の座標・配置・クリップや
通常画像のキャッシュは維持する。既存 SVG reader / Viewer は変えない。
対応外の SVG、圧縮された BDF 画像部品、IMAGE_SUB、変形や境界が
対象外の配置では従来の省略と警告を維持する。

[合成比較](../../compat/pdf_leaf_svg/README.md)で、実際の SVG 変換を経た
BDF を固定 Go と比較し、Poppler の色・背景点7箇所と独立した矩形の境界を
確認した。通常の PNG/JPEG、対応外 SVG とその順序、および既存グラデーションと
RepeatXY の回帰を検証した。SVG 全体・一般マスクや影への対応は未達のため
元のイシューを open に維持する。
