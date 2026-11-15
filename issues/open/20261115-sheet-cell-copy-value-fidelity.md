# 表セル内の改行とタブをコピーで保持する

Status: open
Model: unknown
Created: 2026-11-15
Updated: 2026-11-15
Branch: fix/20261115-sheet-cell-copy-value-fidelity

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

- [ ] 合成 CSV のセル内改行とタブを引用規則に従う TSV と HTML で保持する。
- [ ] 描画用の自動折り返しは元データの改行として出力しない。
- [ ] 既存 BDF、結合セル、表示外セル、hidden axes の互換性と安全なエスケープを検証する。
- [ ] XLSX に対する挙動と制限を記録する。
- [ ] 配布パッケージの pack/install テストで修正を確認する。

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
