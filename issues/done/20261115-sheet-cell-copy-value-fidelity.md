# 表セル内の改行とタブをコピーで保持する

Status: done
Model: unknown
Created: 2026-11-15
Updated: 2026-11-18
Branch: fix/20261118-sheet-cell-copy-integration

## 概要

CSV 由来の表でセル内の改行やタブがコピー時に空白に変わる問題を調査し、元のセル値を保持する。

## 背景

`20261112-selection-clipboard-api.md` の調査で、`"line\nbreak","tab\there"` を含む合成 CSV を npm pack/install したパッケージの native converter と render Worker に渡すと、TSV が `line break\ttab here` となり、HTML も `<td>line break</td><td>tab here</td>` となった。

## 問題

`convert/csv/parse_wbtest.mbt` はパーサーが元の改行・タブを保持することを示し、`render/cells_test.mbt` は値が渡された場合に TSV と HTML がエスケープされることを示す。描画用の run からセル値を再構成する経路のどこで情報が失われるか、CSV 以外の表形式にも影響するかを特定する必要がある。

## 目標

正確なセル値を TSV と HTML で取得できるようにし、表示上の折り返しと元の改行を区別する。

## 対象外

非表形式のテキスト抽出全般、未知の実業務文書、既存フォーマットの無条件な破壊的変更。

## 提案する方針

1. セル値、描画命令、文字索引、Worker の各段階で値と区切りを調べる。
2. 古い BDF と upstream との互換性を評価し、必要なら元の値を別途記録・取得する。描画上の折り返しを改行と誤認しない。
3. CSV と既存 BDF の回帰を加え、XLSX への影響も確認する。

## 受け入れ条件

- [x] 合成 CSV のセル内改行とタブを引用規則に従う TSV と HTML で保持する。
- [x] 描画用の自動折り返しは元データの改行として出力しない。
- [x] 既存 BDF、結合セル、表示外セル、hidden axes の互換性と安全なエスケープを検証する。
- [x] XLSX に対する挙動と制限を記録する。
- [x] 配布パッケージの pack/install テストで修正を確認する。

## テスト計画

- `moon test convert/csv --target js` とセル直列化の MoonBit テスト。
- `node plugin/tools/library-smoke.mjs` の実 Worker、TSV/HTML の期待値を修正後の値に更新。
- セルの折り返し・空セル・結合・表示外・特殊文字を含む回帰、および代表的な XLSX。

## リスク

既存 BDF に元のセル値が格納されていない場合、後方互換性とファイルサイズへの影響を評価する必要がある。

## 変更履歴

`CHANGES.md` impact: yes

項目案：表のコピーでセル内の改行とタブを保持する。

## 注記

調査の再現結果と未検証範囲は `20261112-selection-clipboard-api.md` を参照する。

- `convert/sheet/wrap.mbt` は描画用テキストを作る際、タブを空白に変換し、1024 文字で打ち切る。`convert/sheet/draw_tile.mbt` は複数行を MARK で区切るが、明示改行と通常の英語折返しに同じ MARK を使用する。`render/cells.mbt` は抽出した run と区切りからセル文字列を再構成するため、この経路だけでは元のタブ、明示改行と自動折返しを区別できない。
- 既存 BDF の描画 run からは消失済みの値を一般には復元できない。新たに元値を保存する場合は BDF の相互運用性、機微な元値の露出、既存実装の挙動、長い値のサイズ上限、重複 tile、書式付き・非表示セルを検討する。描画済み文字だけから元値を推測しない。
- 2026-11-18: 元の5条件を固定候補fea609e9の3target回帰とfresh pack/install Node・Chromiumで確認。PDF既知2失敗は対象外として記録。

## 2026-11-16 実装・検証

原因は描画用の改行・タブ正規化、視覚的折り返し、および表示文字数制限であり、描画 run だけから元の表示値は復元できない。
新しい sheet 変換は CELL mark の直後に既存 EXT opcode で `bdf:cell-value:1\0` と UTF-8 表示値を記録する。
未知の namespace/version は無視し、既存 BDF は従来の描画 run 由来の値を使う。
新旧 reader の描画 opcode は変更せず、MARK_DATA の figure 用途も変えない。

CSV は layout 前の値、XLSX は hidden-value 処理後の整形済み表示値を記録する。
数式や raw value を公開する機能ではない。
セルの完全値は抽出 TextNode.data に保持し、描画 run とタイルの重複より優先する。
完全値同士が矛盾する不正入力では先着値を使い、連結しない。
完全値に対する Markdown のリンク文字列は描画 run で上書きしない。

1 セルは UTF-8 1 MiB、共有抽出 budget はタイル重複を含め 64 MiB を上限とする。
上限や既知 version の不正 UTF-8 は例外で拒否し、無通知の切り捨てはしない。
空値、先頭 BOM、CRLF、タブ、表示上限を超えた値も区別する。

検証結果:

- JS: render / convert/sheet / convert/csv / export/markdown / browser 合計 554/554 PASS。
- native: render / convert/sheet / convert/csv / export/markdown 合計 502/502 PASS。
- wasm-gc: 同 502/502 PASS。
- 6 個の配布 JS bundle の release build PASS。
- pack/install 済み実 Worker の独立 Node 14/14 + Chromium smoke PASS。CSV の改行・タブを含む TSV/HTML、Unicode、HTML escaping、旧 BDF の遠方結合セル、page copy を確認。
- 正式 library smoke 全体は Node 31 PASS / 1 FAIL。失敗は既存 form-pages PDF golden の 4080/16825 pixels 差。今回生成した form-pages BDF と公開時診断の candidate BDF が byte 一致し、PDF exporter bundle も byte 一致した。同じ旧青色 golden と正しい黒色出力の既知差であり、今回の sheet 差分による新規 PDF 回帰ではない。golden や閾値は変更していない。
- 実業務 XLSX / 本番データは未使用。sized XLSX 描画経路の整形済み値・hidden formatting・非表示セルを合成テストで検証。

独立差分レビュー APPROVE。独立 snapshot の render / sheet / browser / Markdown 523/523 JS PASS。公開、マージ、npm リリースは未実施。

独立レビューで通常 Markdown セルリンクの脱落を検出して修正した。完全表示値と描画値が一致する場合はリンクを維持し、異なる場合は完全値を優先する。1 MiB 境界と共有 64 MiB budget 超過の悪意入力回帰も常設した。

## 2026-11-18 main統合候補の検証

固定main `9be8469b` を元PR head `efbceffd` へ別worktreeで統合し、コード・テストを `fea609e9` に固定した。
CHANGESは両追記を保持し、`render/text.mbt` はfigure provenanceのcommand indexとCELL直後EXT処理を併存させた。
自動mergeされたsheet3ファイルは整形・hidden処理後の `cell.text` を渡し、CELL直後かつ言語・style mark前にmetadataを出力する。
反復Use/UseAtの子object内でセル完全値とfigure origin/dataが同時に保たれる統合回帰を追加した。

- scoped core/render/sheet/csv/xlsx/Markdown/browser: JS762、wasm-gc710、native710テストが全PASS（browserはJS専用）。全repo全テストの成功は主張しない。
- XLSX no-fontの3goldenは独立readerでmanifest geometry、non-object parts、object metadata、全non-EXT描画が旧値と同じと確認した。差分が `a`/`b`/`c` のcell-value EXTと派生hash/offsetのみであることを確かめて更新した。
- release6bundleビルド成功。fresh pack/install済み実Worker Node14/14とChromiumがPASS。fea609e9はそのbundle作成元997530c9からテスト2ファイルだけ変更し、runtimeは同一。
- 正式library smoke全体は32 PASS/2 FAILであり、全greenではない。form-pages PDFは既知4080/16825 pixels差、もう1件は省略画像警告の旧文字列期待と現文字列のずれ。main→候補でPDF exporter/bindings/test/fixtureファイルに差分はなく、このclipboard修正でgolden・閾値・警告期待を変えていない。
- 既存BDF fallback、結合・hidden・表示外セル、空の完全値優先、重複tile、HTML escaping、整形済みXLSX値と上限拒否を既存回帰で再確認。未知の実業務データや本番環境は対象外。
- 元PR worktreeは変更していない。mainへのmerge・一般公開push・npm公開はこの統合作業では実施していない。

独立レビューは `fea609e9` を APPROVE。元の5受け入れ条件に対応する実装・合成回帰・配布済み形態の検証が揃ったため完了とする。
正式smokeのPDF2件はセル値取得・TSV/HTML生成を通らない既存PDF出力と期待値の問題であり、対象外の非表形式出力の残件として分離する。配布全体の成功やnpmリリース完了は意味しない。
