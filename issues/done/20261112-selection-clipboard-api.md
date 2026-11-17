# npm 公開 API の選択・コピー互換性を整理する

Status: done
Model: unknown
Created: 2026-11-12
Updated: 2026-11-15
Branch: research/20261112-selection-clipboard-api

## 概要

npm パッケージだけを利用するブラウザーで、表の範囲コピーと複数ページの文字選択を実現するために不足している公開 API を、再現テストとともに整理する。

## 背景

`bdf.mbt@2026.11.1` の利用側検証では、PDF の文字コピーは成功した一方、表の複数セル TSV/HTML コピー、ページをまたぐ選択、未表示ページの選択、XDW の本文・注釈のドラッグ選択が失敗したとの報告がある。描画成功と選択・コピー成功は別の条件である。

この報告は本リポジトリ単体の最新再現結果ではない。登録時の main は `18f4f4d0a96674fccd5332fde7cd03d7c896a03d`。調査実行時の最新 main SHA と npm 配布版を記録して再現範囲を確認する。

## 問題

利用側が必要とする `sheetClipboard(view, range)` 相当の TSV/HTML 取得契約が公開 Worker/client のどこで提供されるか不明確である。内部のセル直列化や文字層機能が存在していても、公開パッケージから使えることの証明にはならない。表示外セル、結合セル、Unicode、ページ間の選択順序についても、変換・文字索引・公開 API・UI のどの層に不足があるか未確定である。

## 目標

配布物を直接変更せずに選択・コピーを実装できる公開契約と不足を特定し、独立して修正できる単位に分ける。

## 対象外

- 配布済み npm ファイルへのパッチ適用。
- 実業務文書・組織情報を含む再現入力。
- フォント配信・フォント同梱、形式の追加、変換精度全般。
- この調査だけで全形式の選択互換性を保証すること。

## 提案する方針

1. 公開 Worker/client、型定義、ブラウザー API と内部セル/文字層実装の対応を確認する。
2. 実際に pack/install したパッケージと最小ブラウザーアプリで、合成 XLSX/CSV/表形式 BDF の範囲コピーを再現する。表示外・結合セル・Unicode を含める。
3. 合成の複数ページ BDF と文書で、表示済み/未表示ページをまたぐ文字選択を分けて検査する。XDW 注釈は既存 `20261109-xdw-annotation-index.md` と重複しないように切り分ける。
4. 必要な追加 API、既存 API の利用方法、UI 側で完結する責務を整理する。新 API の名称を既存報告の名称に固定しない。
5. 根因を確認したものだけ、小さい実装 issue と再現テストへ分割する。

## 受け入れ条件

- [x] 公開版・main のリビジョン、ブラウザー、実行コマンドを記録する。
- [x] TSV/HTML、表示外セル、結合セル、Unicode の期待値と実結果を示す。
- [x] 複数ページ・未表示ページの選択について、描画と文字取得の合否を別々に示す。
- [x] 公開 API 不足、文字索引不足、UI の問題、未再現を区別する。
- [x] 必要な公開契約と制限、独立した修正単位を記録する。
- [x] 正常な PDF コピー等の既存動作を回帰対象に含める。

## テスト計画

- package の pack/install smoke と型検査。
- Chromium の合成表で TSV の改行/タブと HTML のセル構造・エスケープを照合する。
- 再表示、ズーム、ページ移動、キャンセル後のコピーを確認する。
- クリップボード権限による失敗と API のデータ取得失敗を区別する。
- 未実行の形式・環境は未実行と記録し、検証可能な範囲の作業を止めない。

## リスク

ブラウザーの権限や利用側 UI による失敗をエンジンの欠陥と誤認する可能性がある。画面上の文字列だけからセルの論理順序や結合範囲を復元する方法は、表示外データを欠落させる可能性がある。

## 変更履歴

`CHANGES.md` impact: no

調査・再現テストの整理のみ。後続の公開 API 変更では別途利用者向け項目を追加する。

## 注記

既存の XDW 注釈索引課題は関連するが、本件の表コピー/公開 API 契約と同一ではない。今回の登録時には製品の動作テストを新たに実行していない。
- 2026-11-15: 公開 API と再現条件を確認。
- 2026-11-15: 配布パッケージとブラウザーで検証。
- 2026-11-15: 調査結果と残るセル値の課題を記録。

## 2026-11-15 の調査結果

- 調査基準 main: `9e5fff24c9e284d20da1d27b28c17b6c8560a5c2`。そのソースで release bundle をビルドし、`bdf.mbt@0.0.0-staging` を pack/install して Chromium 156.0.8078.4、Node 26.12.1 でテストした。`BDF_PDF_VISUAL_REQUIRED=1 node plugin/tools/library-smoke.mjs` は型検査、Node 31 テスト、Chromium の package smoke と PDF visual を通過した。
- npm 公開版 `bdf.mbt@2026.11.1` は取得した tarball の SHA-256 が `ed8e29ba3c367241ce9dda6231d883682e585ec9d78fc93d14e7011ed417bf9e`。その `browser.d.ts` に選択関数と Worker client が存在することを確認したが、旧版の実行結果や報告元の入力は未確認。以下は現行 staging の結果である。
- 表: 表示外 Y1 は A1:Z1 結合の anchor を取得し、TSV `Long merged`、HTML `<meta charset="utf-8"><table><tr><td>Long merged</td></tr></table>` と期待どおり。`日本語` と `A&B <tag>` は TSV にそのまま含まれ、HTML では `日本語` と `A&amp;B &lt;tag&gt;` になった。`node compat/sheet/viewer-selection-test.mjs` も hidden axes、結合、画面外、ズーム、実際のドラッグ、遅延、権限拒否と通信失敗の区別を通過した。
- セル内の改行・タブは欠落する。CSV `"line\nbreak","tab\there"` の期待 TSV は `"line\nbreak"\t"tab\there"`、実際は `line break\ttab here`。期待 HTML は改行を `<br style="mso-data-placement:same-cell">` として保持しタブを保持するが、実際は `<td>line break</td><td>tab here</td>`。パーサー自体は元の文字を保持し、セル直列化器は渡された改行とタブを引用できる。情報が失われる詳細な段階と修正は [表セル値の Issue](../open/20261115-sheet-cell-copy-value-fidelity.md) に分離した。
- 複数ページ: staging の実 Worker で 2・3 ページ目の文字要求を保留したとき、ページ 2 の canvas は存在するが文字は未取得。0〜4 ページのコピーは空文字で拒否され `clipboarderror`、解除後 `clipboardready` を受けて `Page 00 alpha Page 00 beta` から `Page 04 alpha Page 04 beta` まで空行区切りの順序でコピーできた。開発 build の `node compat/continuous/page-selection-test.mjs` は未訪問 24 ページ、スクロール、失敗・再試行、ページ置換とキャンセルを通過した。実 PDF の合成 1 ページ `PDF copy baseline` のコピーも staging で通過した。
- API 層: root export の `bdf_selection_cells_async` と Worker client の `sheetClipboard(view, range)` で TSV/HTML を取得できる。`bdf_selection_text` は通常の文字選択を返す。公開宣言は存在するが client とセル結果は `any` で、静的型から構造を検証できない。利用例と上限・イベントを配布 README に追加した。権限拒否はブラウザー側の失敗であり、Worker のデータ取得失敗とは別に報告される。
- XDW の注釈索引は [既存の完了 Issue](../done/20261109-xdw-annotation-index.md) で扱い、43 文書の実データ比較は [別 Issue](../done/20261109-xdw-corpus-parity.md) で追跡する。本調査では実 XDW 注釈のドラッグ、Firefox/Safari、実クリップボードへの権限付き書き込み、元の利用側アプリは未検証。実データ不足を API 欠陥や索引欠陥と断定しない。
