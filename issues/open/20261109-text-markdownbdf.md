# text/markdownbdf の移植: BDF から Markdown へ

Status: open
Model: unknown
Created: 2026-11-09
Updated: 2026-11-19
Branch: fix/20261117-markdown-image-order

## 概要

上流 `text/markdownbdf`（1,542 行）の BDF から Markdown への出力と、既存の `export/markdown` の差分を埋める。

## 背景

上流の [`text/markdownbdf`](https://github.com/shibukawa/bdf/blob/a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22/text/markdownbdf/markdownbdf.go) は BDF を Markdown へ出力する。登録時は変換方向を逆に記載していた。Markdown から BDF への変換は別の `convert/markdown` が担う。既存の `export/markdown` は目的の方向で基本的な出力を提供している。

## 問題

`export/markdown` は上流と同じ方向の API を持つが、ビュー選択、構造、リンク、表、画像、running text の対応には差がある。上流 fixture による互換性は未検証。

## 目標

既存の `export/markdown` を上流の BDF→Markdown 出力と照合し、動作と制限を明確にする。

## 対象外

`docflow` 本体（対象外）。

## 提案する方針

`export/markdown` の既存 API を使い、上流のテストと実出力を基準に差分を小さな単位で修正する。逆方向の変換器を代用したり、互換性のない薄い別名パッケージを作ったりしない。

## 受け入れ条件

- [x] BDF→Markdown の公開 API と、逆方向の変換器との違いを明確にする。
- [ ] 上流 fixture で Markdown・付属ファイル・警告の互換性を検証する。
- [ ] ビュー、構造、リンク、表、画像、running text の差分と制限を解消または独立した作業に分ける。
- [x] `moon test export/markdown` が js / wasm-gc / native で green。

## テスト計画

- `moon test --target js`
- `moon test --target wasm-gc`
- `moon test --target native`
- 上流 fixture の BDF を Markdown に出力して比較する。

## リスク

既存利用者が `export/markdown` の現在の挙動に依存している可能性がある。出力やエラーを変更する場合は差分を検証し変更履歴に記載する。

## 変更履歴

`CHANGES.md` impact: yes。ビュー選択やエラーなどの利用者向け動作が変わる場合は記載する。

## 注記

上流の行数は 1,542。

## 2026-11-15 の進捗

- 既存 `export/markdown` と固定 upstream の実装を照合し、`keep_running` が明示された skip roles を無効化していた問題を修正した。running head の検出自体は未実装。
- 指定したビューの順序と重複を維持し、不明 ID とビューのない文書をエラーにする。指定がなければ全 scroll ビューを選び、複数ビューの見出しは upstream に合わせ `#` とする。合成 BDF で各条件を検証する。
- `moon test export/markdown` は js / wasm-gc / native 各 6/6 成功。上記の上流コードの契約との比較であり、上流 fixture 全体を実行した結果ではない。
- 構造化表、関連データ表、リンクや書式、画像、running head 等の完全な upstream 比較は未完了。Issue は open を維持する。
- Dublin Core の全フィールドと複数値を front matter に出力し、記号・数値・真偽値・制御文字を含む値を YAML 文字列として引用する。上流の scalar 規則を参考にしつつ、上流では平文になりうる文字列内改行も引用して YAML の構造を壊さない。
- この追加後の `moon test export/markdown` は js / wasm-gc / native 各 7/7 成功。
- 抽出した本文・見出し・表セル・ビュー名の Markdown 記号をエスケープし、段落先頭の見出し・リスト記号が意図しない構造にならないようにした。上流 `write.go` の `escape` / `escapeStart` を基準にし、合成 BDF で本文とビュー名を確認する。書式やリンクの再構成は引き続き未完了。
- 本文・ビュー名・表セルのエスケープを含む `moon test export/markdown` は js / wasm-gc / native 各 9/9 成功。

## 2026-11-16 の進捗

- ページビューの最上位の段落・見出しに対し、上下 10% の余白、同じ位置の反復文、数字を除いた一致、および独立したページ番号を使って running head / footer を除く。`keep_running` 指定時と scroll ビューは保持する。先頭ページ固有の表題と通常の本文も保持する。
- 固定 upstream が生成した 4 ページの合成文書では、既定と `keep_running` の Markdown 全文が一致。上流 `testdata/docx/basic.bdf` でもヘッダーとページ番号の除外・保持を確認した。生成手順と MIT の出所を `compat/markdown/README.md` に記載。
- 構造 MARK のないテキストや入れ子の段落は今回の検出対象外。上流フィクスチャ全体、構造化表・書式・画像等の比較も未完了のため open を維持する。

## 2026-11-16 リンクの復元

- テキスト run の基準点を BDF LINK 矩形と照合し、段落・見出し・リスト・未構造テキストの外部リンクを Markdown に復元する。内部リンクは `internal_links` 指定時だけ保持し、重複矩形は最初の非空リンクを使う。
- 上流が生成した合成文書は内部リンクあり・なしの Markdown 全文が一致し、上流 Word フィクスチャの外部リンクも確認した。表セル内リンク、フォント由来の書式、画像の位置などは残件のため open を維持する。
- `moon test export/markdown` は js、wasm-gc、native の各ターゲットで 17/17 成功。

## 2026-11-16 表セル内リンク

- ページビューの構造化表でも、セルに属する run と LINK 矩形からリンクを復元する。既存のセル内改行・重複セル結合を維持し、内部リンクの既定は引き続き無効。シートビューや文字書式は未対応。
- 上流合成フィクスチャの表セル内リンクを、区切り行の空白だけを正規化して比較した。`moon test export/markdown` は js、wasm-gc、native で各 19/19 成功。未完了項目があるため open を維持する。

## 2026-11-16 シートの表出力

- シートの直接タイルと `tilesRef` を行順に読み、タイル内の文字基準点とセル参照から Markdown 表を組み立てる。セル内リンク、空行見出し、結合セル、タイル境界の重複、セル外テキストを扱う。列 16,384 または 200 万セル枠を超える場合は警告して既存のテキスト索引出力に戻す。
- 上流 `testdata/xlsx/basic.bdf` で 2 シート名、データ行、セル内リンクとタイル境界をまたぐ文字列の一意性を確認。合成タイル、空の見出し、範囲制限、索引のみの入力も検証した。`moon test export/markdown` は js、wasm-gc、native 各 24/24 成功。
- シート文字書式・画像・関連データ表などは未対応で、上流全フィクスチャの完全一致は未検証のため open のまま。

## 2026-11-16 画像の重複排除

- 同じ画像をページ・ビューをまたいで再利用し、付属ファイルと `images` 件数を内容ハッシュごとに一度だけ出力する。ファイル名を連番から上流と同じハッシュ先頭 16 桁へ変更し、接頭辞が衝突した場合は完全なハッシュを使う。BMP・AVIF・XML 宣言付き SVG も判別する。
- 上流が生成した画像重複フィクスチャで、既存の既定 alt 表記の差だけを正規化して Markdown を比較した。zip / embed / none、複数ビューおよび画像種別を検証し、`moon test export/markdown` は js、wasm-gc、native で各 27/27 成功。画像の位置や alt の上流との差などは残るため open のまま。

## 2026-11-17 figure と画像 alt の対応

- figure だけの alt 配列を全画像の番号で参照する方式をやめ、描画コマンドを走査して各画像 placement に所属 figure の alt を保持する。空 figure や複数画像、同じハッシュの別配置でも対応をずらさない。空 alt と無所属画像の `image` フォールバックを維持する。
- list/item、table/cell の親閉じ、入れ子 figure、Use/UseAt の継承と呼び出し元への復元、mask 内 Mark の無視、ページ・レイヤー境界を合成 BDF で検証する。画像の重複排除、件数、zip/embed/none モードは維持する。
- 本文と画像の全面的な順序再構成、シート画像、convert/markdown は変更しない。上流全 fixture の完全一致も主張せず、Issue は open を維持する。
- 新規 5 テストを含む `moon test export/markdown` は js / wasm-gc / native 各 32/32 成功。修正前の実装に最初の 4 回帰テストを適用すると 31 件中 3 件が失敗し、誤対応を再現した。missing resource の警告と none モードの読み出し抑制も保持を確認した。

## 2026-11-17 独立 root figure の順序

- render に互換 sidecar `extract_text_with_figure_origins` を追加し、処理した Mark10 の Use 呼び出し経路とコマンド位置を返す。既存 TextContent/TextNode の全フィールドと API は変更しない。sidecar 未使用時は追加の path 配列を生成しない。
- 同一 layer 内で識別子が一意に一致する、閉じた独立 root figure だけを root block 順へ配置する。空 figure、複数画像、同じ画像の再利用と Use/UseAt を扱い、alt・重複排除・モードは保持する。
- 構造が一致しないもの、入れ子・混在・未閉鎖 figure、masked 画像は旧末尾 fallback を維持する。ActualText は child を越えて pending 状態を共有するため、Mark4 のある layer 全体（無関係な figure も含む）を保守的に fallback する。未構造画像の全体順序を直したとは主張しない。詳細は [制限と識別子契約](../../docs/markdown-image-order.md)。Issue は open を維持する。
- `moon test render export/markdown` は js / wasm-gc / native 各 443/443 成功。legacy の全フィールド等価、repeated Use、mask/ActualText、depth と sticky budget、running filter、曖昧な識別子の fallback を含む。

## 2026-11-18 受入比較とシート境界の欠落修正

- 固定 upstream `a5e4d7a6` の公開 BDF 134 件と明示 options 6 条件を、Markdown 生文字列・添付名/bytes・警告・件数で比較する再現ハーネスを追加。804 ケースは完全一致 77、差分 703、両側エラー 24。エラーは暗号化 4 入力で、成功や互換として数えない。保守対象のみの 122 入力では 732 ケース中、一致 71、差分 637、エラー 24。画像 callback は明示設定し、API の既定値同士の一致とは呼ばない。
- 前タイルの clipped な空 placeholder が後タイルの正しいセル値を隠す問題を局所修正。complete 値（空文字を含む）と先の非空値は維持する。修正前に回帰 2 件が失敗し、修正後は js / wasm-gc / native 各 44/44 成功。
- 804 ケースの再比較では 4 入力×6 条件のみ変化し、36 空行の内容を復元。他の本文行・添付・警告・件数は不変。別の書式差などが残るため完全一致総数は増えていない。
- 太字等のフォント書式、構造・画像順、関連 table resources/CSV、options・エラー契約などは未完。比較と限定バグ修正であり、この Issue は open を維持する。範囲と再現方法は [受入ハーネス](../../compat/markdown/export-audit.md)。

## 2026-11-19 明示コードブロックの復元

- BDF のルート段落に記録された `code` MARK を使い、同じページレイヤー内で連続する対象段落を1つの Markdown コードフェンスにまとめる。
- 段落間は改行、視覚的な行の区切りは抽出された区切りに従って空白にする。先頭のインデントを維持し、本文に含まれるバッククォート列より長いフェンスを選ぶ。
- 引用や入れ子のコード、および等幅フォントによる推定は従来どおり。Issue 全体は引き続き open。
- 固定 Go オラクルと合成 BDF の6出力条件は一致。固定コーパスの実装前後比較では保守対象732件のうち18件（DOCX・HTML・Markdownの3入力×6条件）でコードブロックの本文出力のみが変わった。添付・警告・件数は同一で、上流との完全一致件数は71件のまま。

## 2026-11-19 テーブルモード入力の検証

- ビュー選択後に `MarkdownOptions.tables` を検証し、空文字と `inline`、`files`、`none` を受理する。無効な値は `MarkdownError` を返す。ビューとモードが両方無効な場合はビューのエラーを優先する。固定 Go 上流 `a5e4d7a6` の順序と通常の無効値に対する診断に合わせる。
- 有効モードの出力契約は従来どおり。関連テーブル、CSV、件数・警告の実装は残る。
- 次は固定 Go との比較で未網羅だった明示ビュー、空のレイヤー除外リスト、メタデータとエラーの契約を整理し、再現した差を修正する。その後に本文構造・書式・リンク、running text、画像、関連テーブルを進める。暗号化入力と Go のコールバックは現行 API との差を別途確認する。親 Issue は open を維持する。

## 2026-11-19 空本文と front matter の末尾改行

- 空ビューは改行1つを返し、メタデータだけの文書は閉じ `---` の直後に改行1つを付ける。本文がある場合は既存の末尾改行と front matter との区切りを維持する。固定 Go 上流との合成入力比較でこの差を特定した。
- 次の確認は YAML パーサーで日付や基数付き数値に解釈される Dublin Core 文字列の型保持と、欠損・不正レイヤーで警告を返して部分出力する契約。既存のメタデータ引用と破損レイヤーの扱いは維持する。本文構造・書式・リンク、running text、画像、関連テーブルの未完了項目も残るため、親 Issue は open を維持する。

## 2026-11-19 見出しの既定レベル

- 抽出された見出しに有効なレベルがなければ、固定 Go 上流と同じレベル 1 を使う。合成 BDF で未指定・非数値・範囲外に加え、明示レベルと本文が保持されることを確認した。
- 見出しレベルの非標準な数値表記を受け付ける抽出器の差や、入れ子の構造、文字書式、リンク、running text などの残件がある。親 Issue は open を維持する。

## 2026-11-19 選択したトップレベルレイヤーの読み取りエラー

- 固定 Go 上流に合わせ、選択したページレイヤーのオブジェクトが欠損またはデコード不能なら診断付きエラーを返す。未選択ビューと除外ロールは読み取らない。
- Wasm・JS ブリッジはエラーを表示可能な診断として返す。viewer は文書を切り替えたときと書き出しに失敗したときに Markdown プレビューを消去し、保存 URL を無効化する。
- 入れ子オブジェクトやシートタイルの失敗は別途照合する。構造・文字書式・リンク、running text、画像、関連テーブル等の作業が残るため、親 Issue は open を維持する。

## 2026-11-19 シートの直接タイルの読み取りエラー

- 固定 Go 上流に合わせ、シートに直接列挙されたタイルが欠損またはデコード不能なら、テキスト索引があっても診断付きエラーを返す。
- 固定 Go は Markdown 出力時に `tilesRef` を展開しない。参照タイルの読み取りと索引フォールバック、既存の出力上限は維持する。入れ子オブジェクトの警告と深さ制限などの差は残るため、親 Issue は open を維持する。

## 2026-11-19 入れ子オブジェクトの深さ制限

- 固定 Go 上流に合わせ、ページ・シートの直接タイルのテキスト抽出がオブジェクトの深さ上限を超えるとエラーを返す。ページでは上限ちょうどの構造を引き続き抽出する。
- 欠損・デコード不能な子オブジェクトは Go でも読み飛ばす。MoonBit の既存画像警告は維持する。繰り返し描画の上限や参照タイルの失敗契約などの差は残るため、親 Issue は open を維持する。
