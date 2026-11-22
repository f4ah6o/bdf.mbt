# パリティ: MARK の出力

Status: open
Model: deepseek-v4-1-flash-1017
Created: 2026-11-09
Updated: 2026-11-22
Branch: fix/20261109-parity-mark-emission

## 概要

DOCX、PPTX、PDF の MARK 出力を上流に合わせる。

## 背景

`docs/parity.md` は DOCX の header bbox、per-word run、table/cell/figure MARK、PDF の MARK 挿入を差分として挙げている。PPTX の BOX と title MARK は出力済みで、残るのはその他の MARK。

## 問題

MARK の欠落と順序の違いが複数形式の差分になっている。

## 目標

3 形式の MARK が上流と一致する。

## 対象外

フォントメトリクス（別 Issue）。

## 提案する方針

上流の `emit.go` 相当を形式ごとに移植する。MARK の種類と順序をテストで固定する。

## 受け入れ条件

- [ ] DOCX の header、footer、table、figure MARK が一致する
- [ ] PPTX の残りの MARK が一致する（BOX と title は出力済み）
- [ ] PDF の MARK が一致する
- [ ] パリティの該当ケースが pass する

## テスト計画

- `node compat/parity/verify.mjs --strict`
- `moon test --target js`
- `moon test --target wasm-gc`
- `moon test --target native`

## リスク

MARK は出力の広い範囲に影響する。ケース単位で退行を確認する。

## 変更履歴

`CHANGES.md` impact: yes (PPTX list structure)

## 注記

`docs/parity.md` の Next gates 2 番目に対応する。

## 部分実装: PPTX list structure (2026-11-17)

- PPTX-local の段落レイアウトで level と ordered/bullet 情報を保持し、LIST/LI/END MARK を出力する。
- 固定上流の list stack に合わせ、同levelのbullet style変更では再openせず、深いlevelから戻るとcloseする。空段落ではlistを閉じず、通常段落またはtextbox末尾で閉じる。
- glyph、座標、font、画像bulletの描画経路は変更しない。PPTXのその他MARK、OMML、DOCX/PDFの残課題は未完了のまま。

## 部分実装: PPTX table structure (2026-11-17)

- PPTX tableのtext passにTABLE/CELL/ENDを追加し、非空cellの論理座標・結合範囲・header roleを記録する。firstRowがfirstColに優先する。
- 論理cell位置は既存の描画位置から分離し、merge継続cellや空cellでも座標を維持する。全空表はsemantic tableを作らない。
- 既存の文字配置・font・fill/border描画は変更しない。他MARK、結合cellの視覚配置、PPTX全パリティは未完了のまま。

## 2026-11-17: PPTX title paragraphs

複数段落の title / ctrTitle で、先頭だけでなく各段落に HEADING を出力する。
上流 drawingml/layout.go の段落開始処理と同じく、箇条書きより見出しを優先する。
通常テキストボックスと空段落を回帰対象に含める。明示 a:br の扱い変更と他形式の残差は対象外で、この issue は open を維持する。

## 2026-11-17: PPTX explicit breaks

a:br を自動折返しの LINE と区別し、通常段落と list item 継続には PARAGRAPH、title / ctrTitle には HEADING を出力する。
先頭・連続・末尾 break の境界も保持する。末尾 break 後の空行を既存レイアウトが省略する点は変更せず、描画不変のまま意味境界のみ補う。
上流の空行高さ・垂直配置とのレイアウト差や他形式は別課題で、issue は open を維持する。

## 2026-11-17: PPTX trailing empty-line layout

末尾 a:br 後の空行を計画し、endParaRPr と既存フォント選択による終端 metrics を用いて高さ・中央/下配置・後続段落位置へ反映する。
従来の末尾 MARK 補完は実空行の境界出力に置換し、二重出力を避ける。break を含まない空段落・空白段落は変更しない。
先頭空行の bullet metrics 最大化や無関係なフォント/段落間隔の既存差は対象外。全体 parity 完了ではないため open 維持。

## 2026-11-17: PPTX outer paragraph spacing

text body 高さから最初の段落の before と最後の after を除外し、中央/下揃えの位置ずれを修正する。
段落間の after + before は保持する。list/title/明示改行の意味構造と無関係な描画は変更しない。
百分率間隔の natural height 選択・font・table 配置の差は別 scope。全体 issue は open 維持。

## 2026-11-17: PPTX percentage paragraph spacing

before の百分率基準を先頭行、after を末尾行の natural height に揃え、段落最大行高による過大な間隔を修正する。
固定pt間隔・外側間隔除外・font metrics・line-height・table配置は変更しない。全体parity完了ではなくopen維持。

## 部分実装: PPTX first-line text-bullet metrics (2026-11-18)

- 既存の解決済み text bullet の face/size を先頭行 ascent/descent に含める。先頭の明示改行で作られる空行では paragraph-end metrics との最大値を保持する。
- 大きな buSzPts/buSzPct、先頭改行、固定/割合行間、top/center/bottom anchors、title/list を合成 PPTX で検証。先頭行以外と画像 bullet は従来経路を維持する。今回の fallback 合成入力では no/small/default bullet の bytes 不変を確認したが、異なる解決済み face の metrics が本文より大きい場合まで不変とは保証しない。
- buFont選択、buSzPtsのfontScale、bullet指定の継承selector、画像bulletの改善、全フォント/全パリティは対象外。描画位置の変更は意図したもので、MARK契約の変更ではない。本Issueはopenを維持する。

## 2026-11-22 統合済み進捗の同期

- **PR #280 (`f9465145`)**: DOCX の物理ページレイアウトで条件を満たす単一ページ表と結合セル範囲・見出しセルの TABLE / CELL / END MARK を記録する経路が `main` に統合済み（Scroll・描画・検索索引は維持、通常表や複数ページ表・header/footer/figure・per-word run は未完）。
- **PR #281 (`bc56c060`)**: PDF の単純な単一ページタグ付き表（明示列見出しあり）の TABLE / CELL / END MARK 保持が `main` に統合済み。
- **責務の整理**: PDF の StructTree 復元および PDF 側 MARK 出力は [20261109-parity-pdf-structure.md](20261109-parity-pdf-structure.md) を主担当とし、本 issue では DOCX（header/footer/figure MARK、per-word run、汎用表）および PPTX 残差と 3 形式間の整合を追跡する。受け入れ条件は未達のため open を維持する。
