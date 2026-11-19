# vector/psbdf の移植: BDF から PostScript へ

Status: open
Model: unknown
Created: 2026-11-09
Updated: 2026-11-18
Branch: fix/20261118-postscript-type3-fill

## 概要

上流 `vector/psbdf`（2,083 行）を移植し、BDF を PostScript に書けるようにする。

## 背景

上流は `Write(w io.Writer, doc *bdf.Document, opts *Options)` で BDF を PostScript に書く。`vector/internal/export` と `vector/internal/flatten` を `vector/pdfbdf` と共有する。MoonBit に PostScript 出力は無い。

## 問題

BDF を PostScript に書く経路が無い。

## 目標

BDF 文書から PostScript を生成できる。

## 対象外

PDF（別 Issue）。PostScript の読み取り。

## 提案する方針

`vector/pdfbdf` の Issue で整えた `vector/internal` を共有する。`content.go`、`paint.go`、`image.go`、`text.go` を移植する。

## 受け入れ条件

- [x] `vector/psbdf` 相当のパッケージが存在し、BDF から PostScript を返す（既存 namespace に合わせ `export/postscript`）
- [ ] 上流の fixture で PostScript が生成される
- [x] Ghostscript で描画できる（対応 opaque 合成入力、下記の範囲制限あり）
- [x] `moon test --target js`、`--target wasm-gc`、`--target native` が green

## テスト計画

- `moon test --target js`
- `moon test --target wasm-gc`
- `moon test --target native`
- 生成した PostScript を Ghostscript で描画する

## リスク

Ghostscript はテスト環境に無い可能性がある。無い場合は構造の検証に留め、描画確認は手動とする。

## 変更履歴

`CHANGES.md` impact: yes

項目案：

- BDF を PostScript に変換する `vector/psbdf` を追加しました。

## 注記

上流の行数は 2,083。`vector/pdfbdf` の Issue に依存する。

## 2026-11-18 限定実装と残件

`export/postscript` に実際の Level 3 PS bytes を返す `write` / `write_bytes` を追加。
固定上流は `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`。
候補 runtime は `b8c60858c90ca2004f57a81928c3dff982e005f1`。
PDF の出力や共有 renderer/font/core は変更していない。

- 対応: fixed/flow pages、全 path verbs、state/clip/Use 分離、opaque linear/radial gradient、opaque PNG/JPEG、埋込 TTF/CFF/WOFF2 の glyph outline。
- 既定は未対応描画でエラー。`OmitWithWarnings` は明示指定時だけの損失を伴う診断用で、比較成功や完全対応を意味しない。
- 半透明、blend、mask、shadow/filter、pattern/conic、一般 image/SVG decode と raster flattening は残件。
- 上流 full demo は既定では未対応機能を拒否する。診断省略版は 5 pages を Ghostscript で描画できたが、fixture 受入の完全達成とは扱わない。
- missing glyph は `.notdef` に無言置換せず拒否する。複雑 shaping/RTL、host font 探索、字体合成も対象外。
- solid text fill は現状 outline。固定 Go の Type3/cachedevice/xshow と AA raster が異なるため、Type3 fill 経路は後続実装で検討する。stroke/outline の幾何一致から全 text pixel parity を推論しない。

### 独立比較

自作 7 BDF を同一 Ghostscript 10.02.1 / 72 dpi / Text・Graphics AA=4 で比較。
opaque path、gradient、PNG full/crop は RGB と gray の両方で全 pixel 一致。
TTF / WOFF2 / 実在 glyph の CFF は fill に 256 / 495 / 594 pixels の差があり、stroke band は全一致。
元 CFF fixture の missing glyph は候補拒否と Go `.notdef` の意図差として保持。
両側を全 StrokeText にした別入力の PS を direct fill へ切り替える対照では全 pixel 一致。
さらに候補の page/clip/stroke を保ち fill のみ Go Type3 定義へ替える診断でも全一致。
これらは差の原因を分離する oracle-assisted 対照であり、候補 Type3 実装の完成証拠ではない。

微小片軸 scale は非 zero を保持する。
`1e-10` scale と大きい矩形の追加対照では候補が意図した赤 400 pixels、上流は数値丸めで 0 pixels。
restore 後の青 400 pixels は双方維持し GS は成功。これは候補安全修正と上流丸め限界の差で、oracle 一致 PASS には数えない。

公開可能な自作 generator / 固定 source・font hash / 再現手順は
[`compat/postscript`](../../compat/postscript/README.md)。
入力の font bytes は固定上流の OFL notices とともにローカルで利用し、再配布物には加えない。
初版時点では full fixture / raster flattening と Type3 fill が残件だった。Type3 fill は下記の後続実装で対応し、現在は full fixture / raster flattening の未達により open を維持する。

### 固定 runtime 検証

`b8c60858` で全 repo の check/test/build を各 3 targets 実行し、全 9 commands 成功。
全体 test 件数は JS 7,283 / wasm-gc 7,195 / native 7,193、すべて PASS。
PostScript focused は 21 tests を各 3 targets で PASS。
旧 `d012b9c1` の全体結果と修正後結果は別ログに保存し、混同しない。
公開 probe の再生成は 7 BDF 全 byte 一致、pin mismatch/missing と既存出力先は拒否を確認。

### Type3 fill follow-up (2026-11-18)

Runtime `24a72141ecf256160487ac3a520500c66d4feb22` adds bounded Type3 resources
for opaque solid fills. Stroke and non-solid fills retain outline paths.
Independent fixed-Go/Ghostscript comparison matches all pixels in 14 successful
PS outputs / 15 pages, covering RGB/gray, TTF/WOFF2/CFF-present, 300 distinct
glyphs reused across two pages, and explicit fallback. Earlier fill differences
above describe the initial implementation and are now resolved for these cases.
Missing glyphs without fallback remain explicit errors, unlike upstream `.notdef`.
Focused tests: 30 per target (JS, wasm-gc, native), all PASS.
The full-demo/raster-flattening acceptance condition is still unmet; this issue
remains open. This follow-up does not add transparency or general shaping.

The same fixed runtime passed all-repository check/test/build on all three
targets (9 commands). Tests: JS 7,292 / wasm-gc 7,204 / native 7,202, all PASS.
`fonts` still counts unique font programs, unlike upstream's Type3-bank count:
the 300-glyph input uses two banks but one candidate font program. This counter
semantic difference is not a pixel mismatch. Its 193,749-byte output succeeds
at exactly that limit and fails one byte below it.

## 2026-11-18 統合後の状態

PR #113 / #115 は main に統合済み。opaque solid text の Type3 fill、拡大時の advance 精度、公開 output Limit の契約を含む。一般 compositing / raster flattening は未対応。group bounds と負画像寸法は固定 Go の挙動を保持しており、Canvas と異なる既知限界は package README に明記している。既知限界を解消済みとは扱わない。
