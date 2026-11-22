# DOCX 段落記号の直接 run 属性（w:pPr/w:rPr）が無視される

Status: done
Model: unknown
Created: 2026-11-12
Updated: 2026-11-17
Branch: fix/docx-note-label-rendering

## 概要

PR #4 で直接の段落記号 run 属性を統合済み。本文・ヘッダー・フッターに加え、脚注・文末脚注でも番号ラベルとlevel rPrを実際のpage/scroll描画へ接続した。以下の過去記録にある未対応事項は、末尾の最新実装・検証記録で更新する。PR #52 の統合と独立レビュー、および 2026-11-17 の受け入れ再検証を完了した。

## 背景

upstream は段落毎に段落記号（¶）の書式を
`converter/internal/wordproc/model.go:396-398` で

```go
p.mark = c.runStyle(c.runProps(styleID, "", w.tl, pPr.Child("rPr")), "", w.dark)
```

として解決する。つまり段落スタイル連鎖に加えて `w:pPr/w:rPr` の直接指定を
段落記号に適用する。この mark はレイアウトのあちこちで使われる:

- 空段落の高さ（`inline.go:491-499`、mark の ascent/descent × size）
- 空段落の `lh` 行間（`inline.go:505-512`、`size = p.mark.size`）
- 文字単位インデント（`inline.go:50-57`、`chars/100 * p.mark.size`）
- リスト番号/ビュレットの書式（`model.go:923-940`、level の rPr と結合）
- 数式のみの段落の垂直センター（`math.go:74-77`）

## 問題

修正前の MoonBit 実装では段落記号の概念（`DocxTextParagraph.mark`）はあるが、
`convert/docx/document_text.mbt:2196` が

```moonbit
let mark = self.styles.resolve_run(paragraph_style, None)
```

と直接ノードを常に `None` で渡すため、`w:pPr/w:rPr` が読まれない。
`DocxStyles::resolve_run`（`convert/docx/style_resolver.mbt:308-342`）は
`docx_style_apply_rpr(props, direct)`（`:341`）で直接ノードを適用でき、
引数を `docx_style_child(direct, "rPr")` に変えるだけで届く。
また修正前の `convert/docx/numbering.mbt` は level の rPr と結合して
いなかった（upstream `makeLabel` は結合する）。

Word 文書では 1 行空けに `sz` だけ指定した空段落が実務で頻出するため、
.port の空段落高さがスタイル既定のままになり、ページ区切りや
ページ数が upstream とずれる。

## 目標

段落記号の書式解決で `w:pPr/w:rPr` を直接属性として適用し、
空段落の高さ・行間が upstream と一致すること。

## 対象

- `convert/docx/document_text.mbt:2196` の直接 rPr 渡し
- （同一スライスでも可、別スライスでも可）`convert/docx/numbering.mbt`
  のリストラベル書式への level rPr 結合

## 対象外

- 文字単位インデント（leftChars 等）の適用 — これは別 issue として
  `docs/upstream-porting-plan.md` スライス 5 に分離した
- テキスト run 自体の rPr（既に実装済み）

## 提案する方針

本文の番号ラベルで段落記号の書式を複製し、番号付けレベルの `rPr` を上書きする。ラベルで非表示となる装飾は取り除き、未対応の combine 指定は警告する。

## 受け入れ条件

1. `DocxTextWalker::blocks` の単体テスト: body が
   `<w:p><w:pPr><w:rPr><w:sz w:val="60"/></w:rPr></w:pPr></w:p>`
   （空段落、文書既定 10pt）のとき `mark.size == 30.0` となること
   （`document_text_wbtest.mbt:131-165` の体裁に合わせる）。
2. `docx_layout_paragraph` を通した空段落の行高が mark サイズ基準
   （≈ 30 × 1.2 pt）になること。
3. 既存の継承テスト（`document_text_wbtest.mbt:163`）が緑のまま
   であること（スタイル連鎖は変わらない）。

## 関連

- `docs/upstream-porting-plan.md` スライス 2
- `issues/open/20261109-parity-remaining.md`（DOCX 残差の土台修正）
- `issues/close/20261110-docx-page-count-sample.md`（ページ数サンプルでも
  空段落高さが効く）

## 出典

- upstream: `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`
- port: `61f195b38293415a46a6aca4cff99187ba68ea5e`

## 番号ラベル書式の対応範囲

- 本文 blocks（本文の表セルを含む）のラベルに対し、段落記号の書式を複製して番号付けレベルの `rPr` を適用する。レベル上書き、テーマ書体、Symbol / Wingdings、caps / smallCaps を扱い、ラベルに使わない下線・網掛け・ハイライトは外す。
- ラベルの `eastAsianLayout combine` は未実装のため、無視することを変換結果の警告で明示する。
- テーマ書体は文書テーマから解決する。一方、テーマ色は既存の固定パレットに従い、文書固有の色・tint・shade の解決は未実装・未検証である。
- ヘッダー・フッターの段落と表セルに番号付け処理を適用する。脚注・文末脚注のリストラベルは未対応のまま追跡する。本 issue は open とする。
- 回帰テストは合成 XML・合成 DOCX と生成ケースで、レベルの優先順位、実際の描画サイズ、段落記号・本文 run の独立性を検証する。実文書との描画比較は未実施。

## 2026-11-15 の進捗

- ヘッダー・フッターの walker にも番号付けレベルの書式を適用し、各 story 内の表セルも同じ順序で番号付けする。story ごとにカウンターを初期化し、本文や別 story の値を変更しない。合成 DOCX でラベルのサイズ、段落記号のサイズ、表セルの番号、異なる story のカウンター、警告の伝播と描画を検証した。
- 脚注・文末脚注は XML から文字列を抽出し、本文やヘッダーの段落モデルと別に描画される。リストレベルの書式とラベルは未対応。story ごとの番号の挙動は合成テストでの仕様であり、実文書や upstream との比較は未実施。このため Issue は open を維持する。
- 対応できない番号書式では story の文字を残し警告を出す。`moon test convert/docx` は js、wasm-gc、native の各ターゲットで 850/850 成功。

## テスト計画

合成文書・生成ケースでレベルの継承と明示的な上書き、記号フォント、装飾、文字サイズを確認し、JS・wasm-gc・native の DOCX テストを実行する。

## リスク

番号付けの書式適用によってラベルの描画が変化する。本文 run と段落記号は元の書式を維持する。テーマ色と脚注等は上記のとおり未対応が残る。

## 変更履歴

`CHANGES.md` に本文リストラベルの書式修正とストーリー別の制限を記載する。

## 注記

実装候補の統合と実文書での表示確認は別途記録する。未対応のストーリーがあるため issue は open とする。
- 2026-11-17: 統合済み実装と明示された受け入れ条件を照合した。
- 2026-11-17: 固定 main で受け入れ回帰を再実行し、統合証跡を確認した。
- 2026-11-17: 本件の実装・受け入れ検証・独立確認・統合を完了。証跡と対象外の残件は末尾に記録した。

## 2026-11-16 の進捗

- 脚注・文末脚注の直接指定または段落スタイル継承による番号付けを検出し、平文レンダラーがリストラベルを描画できない場合は種類別の警告を返す。番号付けの解除（numId 0）では警告しない。ノートの文字列は従来どおり保持する。
- 表内などの入れ子の脚注段落と、スタイル解決に失敗した場合の継承指定は検出対象外。脚注の番号ラベルと書式自体は未実装のため open のままとする。
- `moon test convert/docx` は native、js、wasm-gc の各ターゲットで 852/852 成功。

## 入れ子ノート警告の追加対応（2026-11-16）

- 脚注・文末脚注の表セル等に入れ子になった段落も、直接指定・段落スタイル継承の番号付けを検出して既存の未描画警告を返す。numId 0 は警告せず、同種類の警告は一度だけ返す。
- 診断だけの変更であり、ノート本文の抽出、レイアウト、番号カウンターは変更しない。入れ子段落のテキスト保持とリストラベルの実描画は未対応のまま。上記の「入れ子段落は検出対象外」はこの候補では解消するが、スタイル解決失敗時の継承指定は引き続き対象外。
- 合成 DOCX で直接指定・継承指定・解除・重複排除・既存抽出テキスト不変を検証する。Issue は open を維持し、実装候補の検証と統合状態を別途報告する。

## 2026-11-16: 脚注・文末脚注の実描画

- ノートの段落・表を既存walker/numbering/layoutに接続し、番号ラベルのサイズ・書体・太字・斜体・色をpage/scrollの実描画命令に反映する。plain文字列抽出は互換用に保持するが、新レンダラーでは書式付きblocksを使用する。WordのfootnoteRef/endnoteRefも解決する。
- 本文とノートは固定upstreamの初回参照順でabstractNum単位のカウンターを共有する。含有段落の番号付けより先にinline参照先のノートを処理し、同じノートの再参照や循環で二重計数しない。numId instanceのstartOverrideは初回使用時だけ適用する。ヘッダー・フッターの既存story-local挙動は変更しない。
- kind/idを保持し、同じIDの脚注と文末脚注を取り違えない。scrollも参照されたノートを参照順で表示する。表の幾何と段落余白を保ち、短い参照段落より前に書式付きノート領域の高さを確保する。
- 実描画検証で、RGBAを二重シフトしていた共通run色変換の欠陥も修正。モデルだけでなく実BDFのFONT・FILL_COLOR・FILL_TEXTとtext indexを確認する。
- 不明なnumbering定義や解析不能の書式は既存の平文fallbackと警告を保持する。警告追加だけをラベル描画完了とはみなさない。
- 全DOCX/upstream完全互換とは主張しない。theme palette/tint/shade、eastAsianLayout combine、長大ノートの厳密なWord分割などは既存の制限であり、この段落記号/rPr課題の達成と区別する。
- 最終固定HEADの3target結果・独立レビューは作業証拠に記録し、統合判断時に本issueのclose条件を照合する。

## 2026-11-17 受け入れ確認

- [PR #52](https://github.com/f4ah6o/bdf.mbt/pull/52) は `24bdb417c38575dc2576892bed5cacdff40dfd4e` で main に統合済み。候補 `5b69f08b47d7201757045cbf54ca061a2ea72022` の独立レビューは、本件のノート描画・段落記号範囲に阻害事項なしとし、当時の DOCX 3 target 各 863 件成功を記録していた。
- 今回は main `b43db35e06989355267bac8b6941580f10705077` で改めて `moon test convert/docx --target js / wasm-gc / native` を実施し、各 899/899 成功。直接指定 60 half-points → 30 pt、空段落の mark サイズに基づく行高、スタイル継承・直接属性の優先順位、本文 run との独立性を既存回帰で確認した。
- 脚注・文末脚注の実 BDF 命令、サイズ・書式・色、参照ページと重複防止の回帰も含む。上記の過去の「未描画」「統合待ち」は現状の残件ではない。
- CHANGES.md の DOCX footnote/endnote と run RGBA 修正の既存項目を確認。本変更は完了証跡と状態の整理のみで、実装の追加や新しい利用者向け変更はない。
- theme palette/tint/shade、combine、任意の長大ノートの Word 完全一致は本件の完了条件ではなく、[全体パリティ残件](../open/20261109-parity-remaining.md) と [fontset/metrics 残件](../open/20261109-parity-fontset-metrics.md) の範囲に残る。実 Word・ブラウザーの新たな目視比較は今回行っていない。

- 追加の全体回帰: 同じ固定 main の `moon check` / `moon test` / `moon build` は js、wasm-gc、native すべて成功。テストは js 3717/3717、wasm-gc 3632/3632、native 3630/3630。既知警告は残る。対応する core source の隔離コピーで各 target を bundle し、グローバル toolchain は変更していない。ブラウザー・全 actrun gate・配布/公開はこの再確認に含めない。
