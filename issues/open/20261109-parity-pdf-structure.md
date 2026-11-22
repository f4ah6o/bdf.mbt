# パリティ: PDF の構造とフォームフィールド

Status: open
Model: unknown
Created: 2026-11-09
Updated: 2026-11-22
Branch: fix/20261109-parity-pdf-structure

## 概要

PDF の子オブジェクトグループ化、タグ付き構造、フォームフィールドを上流に合わせる。

## 背景

`docs/parity.md` は PDF の `pages[].layers[].obj.ops` の MARK、タグ付き構造、子オブジェクトグループ化、JPX 色変換を差分として挙げている。`form/pdf` は AcroForm の読み取りと上書きを持つが、`convert/pdf` はフォームフィールドを BDF に載せていない。

## 問題

PDF の構造情報が BDF に反映されず、8 ケースが diff のまま。

## 目標

PDF の 8 ケースが pass する。

## 対象外

JPX の残差（別 Issue）。

## 提案する方針

`converter/pdf/structure.go` 相当を移植する。MARK とタグ付き構造を出力する。フォームフィールドを `form/pdf` から `convert/pdf` に接続する。

## 受け入れ条件

- [ ] 子オブジェクトのグループ化が一致する
- [ ] タグ付き構造が一致する
- [ ] フォームフィールドが BDF に載る
- [ ] PDF の 8 ケースが pass する

## テスト計画

- `node compat/parity/verify.mjs --strict`
- `moon test --target js`
- `moon test --target wasm-gc`

## リスク

構造の変更は既存の pass ケースに影響し得る。

## 変更履歴

`CHANGES.md` impact: yes (ActualText replacement)

## 注記

`docs/parity.md` の Next gates 2 番目に対応する。

## 部分実装: ActualText (2026-11-17)

- inline/named property の ActualText を復号し、水平・縦書きの glyph 描画を維持したまま意味テキストを一度だけ置換する。
- 空置換、ネスト復元、複数 text run、UTF-16BE/PDFDocEncoding、optional-content の非表示 entry 境界を回帰テストで保護する。
- 固定上流 a5e4d7a に合わせ、Type3 は ActualText を適用せず、Form は親の置換状態を継承しない。Type3 対応済みとは扱わない。
- StructTree、段落 MARK、フォームフィールド、子オブジェクト再構成は未実装のまま。ActualText の改善だけで本 Issue を完了しない。

## 部分実装: font embedding permissions (2026-11-17)

- PDF-local で OS/2 fsType の Restricted/BitmapOnly を尊重し、輪郭を埋め込まず system font に fallback する。
- 埋め込みが許可された NoSubset font は全 glyph を保持し、実出力時に警告する。同一警告を重複させない。
- 短い OS/2 table と reserved bit を含む permission の組合せも固定上流の判定に合わせる。
- PUA/multi-character Unicode、StructTree、段落 MARK は別の未完課題であり、weasyprint-webfonts の全差分解消とは扱わない。

## 部分実装: annotation OCG visibility (2026-11-18)

- 登録済み indirect OCG が既定 configuration で OFF のとき、その注釈の link 領域と appearance を出力しない。既存 PDF-local visibility state/helper を再利用する。
- ON／未指定の表示、Hidden／NoView flags、通常リンク、本文描画と unbalanced content transform の注釈座標補正を回帰テストする。
- 同一 OCG を ON/OFF の両方へ列挙する競合 configuration、OCMD／VE、未登録・direct OCG の完全対応、StructTree／フォーム再構成は含めない。PDF 全パリティは未達のため本 Issue は open を維持する。


## 2026-11-18: OCMD membership の限定対応

- `optional_content.mbt` に AnyOn / AllOn / AnyOff / AllOff を追加。直接・間接 OCMD、named property と `/OC` wrapper を経由する本文、および既存 gate を使う Link / appearance が対象。
- 対応範囲は `/OCProperties` が辞書で存在し、解析後の OCMD に `/VE` がなく、全メンバーが登録済み間接 OCG の場合。P 欠落・不明は AnyOn、空・欠落 membership は表示する。D 欠落時は既存の ON default を維持。
- 非 null VE、直接・未登録・解決不能・非辞書メンバー、nested OCMD、参照チェーン・cycle は全体を表示したままにする。membership を再帰評価しない。既存 parser は辞書の null entry を除去するため `/VE null` は欠落と同等で policy 評価になる。parser 自体は変更しない。
- 既存 OCG map 構築・ON/OFF 競合時の優先順、ActualText stack、annotation flags/座標は変更しない。この変更の対象は本文と annotation に限る。VE evaluator、direct/unregistered OCG、完全な構造・フォームパリティは未対応のまま。
- 根拠: 公開 upstream `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22` の `converter/pdf/optional.go`。正常 membership の60条件を原文実行 oracle（最小 dereference stub、full renderer ではない）と照合する。異常入力の保守的 fallback は upstream との意図的な差である。
- 検証: 修正前は専用2テストが失敗、既存707テストは成功。truth table、本文の nested BDC 復帰、Link/AP・flags/座標、不変 byte controls、default、非対応入力の停止を専用回帰テストで扱う。JS / wasm-gc / native は各713/713成功。独立レビューは別途確定する。full-repository / corpus / pixel parity は未実行。元 issue は open を維持する。

## 2026-11-18: XObject の optional-content gate

- `draw_graphics.mbt` の `draw_xobject` に既存 `pdf_oc_visible` を使う gate を追加。Image / Form の `/OC` が非表示なら、decode・描画・画像登録・Form内のtext/mark生成前にreturnする。 未対応の Subtype では従来の `unsupported PDF XObject` エラーを返す。
- 根拠は公開 upstream `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22` の `converter/pdf/interp.go`、`doXObject`。既存のOCG map/helper、ActualText、annotation、上位dispatchは変更しない。別変更で追加された限定的な OCMD membership 判定も同じ helper 経由で適用する。
- 専用synthetic PDFで、修正前はhidden Image/Formの2テストが失敗（既存707とvisible controlの1テストは成功）。OFF/BaseState、ON/override、D/OCProperties/OC欠落、未知OC、nested Form、marked-content復帰、CTM、壊れたhidden streamのdecode回避を検証する。単純hidden出力はDo省略control、visible出力はOCなしcontrolとBDF全体・warningsを比較する。 直接・間接 OCMD の4 policy を Image / Form の両方で検証し、非表示の未対応 Subtype がエラーを返すことも確認する。
- 境界制限: text object内のhidden Doは既存の事前flushによってtext commandの分割が変わる。textの内容・始点・終端・総advanceは保持するが、完全byte一致ではない。soft maskだけのコンテキストは既存の事前setupによる空group/maskが残り、省略controlとbyte不一致。group外のpaintは発生しない。後続drawがあるmask controlはbyte一致。不要な上位dispatch再設計は行わない。
- 最終 JS / wasm-gc / native は各712/712成功。独立レビューは別途確定する。VE/direct/unregistered OCGの意味拡張、OCMD 判定自体の変更、full-repository/corpus/pixel parityは今回対象外。元issueはopenを維持する。

## 2026-11-22 統合済み進捗の同期

以下のタグ付き PDF 構造スライスが `main` (`af104342`) に統合済みである：

- **PR #237 (`7c4756fe`)**: 一意な構造上の見出し (`H1`–`H6`) を抽出し、曖昧・ページ分割・共有見出しを抑止しつつ段落順序を保って HEADING MARK を復元。
- **PR #241 (`b1a082cd`)**: 可視テキストを伴う平坦なタグ付きリスト（`LIST` / `LI` / `END` MARK）を復元。
- **PR #281 (`bc56c060`)**: 明示列見出し (`TH` 等) と全セル検証・可視テキストを持つ単一ページの整列したタグ付き表（`TABLE` / `CELL` / `END` MARK）を復元（既存描画・逐次ページ出力・検索索引は保持）。

一般 `StructTree`（段落・図・入れ子・複数ページ表）、子オブジェクトグループ化、`form/pdf` フォームフィールドの BDF 接続および PDF 8 ケースの strict parity は未完のため open を維持する。
