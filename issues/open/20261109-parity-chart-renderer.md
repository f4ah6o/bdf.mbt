# パリティ: 共有チャートレンダラ

Status: open
Model: unknown
Created: 2026-11-09
Updated: 2026-11-19
Branch: feat/20261118-shared-chart-renderer

## 概要

PPTX と XLSX のチャート描画を共有レンダラに抽出し、上流と一致させる。

## 背景

`docs/parity.md` は PPTX の chart labels と XLSX の chart SVG pictures を差分として挙げている。現在は形式ごとに別実装。

## 問題

チャートの描画が形式ごとに違う。現在の PPTX はラベルを BDF に出力するが、配置・構造に上流との差がある。XLSX の chart sheet は BDF 出力済みで、worksheet 埋込 chart は SVG 経路が残る。

## 目標

共有チャートレンダラが BDF の描画コマンドを生成する。

## 対象外

SmartArt（PPTX の `dgm`）。

## 提案する方針

`convert/drawingml` にチャートレンダラを置き、PPTX と XLSX から参照する。ラベルを BDF のテキストとして出力する。

## 受け入れ条件

- [x] 共有チャートレンダラが存在する（bar / line / pie の限定範囲）
- [x] PPTX のチャートラベルが BDF に載る（既存出力を維持し対応 subset は共有化）
- [ ] XLSX のチャートが SVG 画像ではなく BDF で描かれる
- [ ] パリティの該当ケースが pass する

## テスト計画

- `node compat/parity/verify.mjs --strict`
- `moon test --target js`
- `moon test --target wasm-gc`

## リスク

チャートの種類が多い。対応範囲を Issue 内で明示する。

## 変更履歴

`CHANGES.md` impact: yes

## 注記

`docs/parity.md` の Next gates 5 番目に対応する。


## 2026-11-18 実装範囲

`convert/drawingml` に bar / line / pie の共通モデル・BDF renderer を追加し、
PPTX と XLSX の adapter を接続する。
対応する worksheet 埋込 chart は SVG picture ではなく child BDF object とする。
その他 chart や旧実装の追加機能は legacy 経路に保ち、機能退行を避ける。
詳細な範囲・入力上限・fallback 条件は
[共通チャート契約](../../convert/drawingml/CHARTS.md) を参照。

「該当ケース」の確認では、chart-only 合成入力と公開 features の chart object を
全文書の parity から区別する。全体に残る非 chart 差を成功に読み替えず、
元の条件を未検証のまま完了にしない。


### 固定候補の検証と未完条件

Runtime `5fc2794e99bd681c776998e4949ae6176d1b5b45`:
全 3 target check/test/build の 9 commands 成功。
JS 7,290 / wasm-gc 7,202 / native 7,200 tests が PASS、scoped 357 tests / target。
独立 source review の spacing・事前 XML 上限・旧機能退行・長い title の指摘を修正し再レビュー承認。

自作 bar / line / pie × PPTX / XLSX の 6 件は chart object・table が固定 Go と厳密一致。
同 Canvas・同 audit font での全画素と glyph 配置も一致。
一方 features.pptx の leader-line pie は旧機能を守る legacy 経路となり chart 構造 555 差、
全文書の該当 slide は 443,937 pixels 差がある。
features.xlsx は埋込 BDF 化と table.page を確認し、Go が省く既存軸タイトルを保持する意図差が残る。
worksheet 全 viewport は 28,368 pixels 差、chart-sheet は 0 pixels 差。
全体には非 chart 差も含むため成功に読み替えない。

XLSX の未対応 chart は legacy SVG を残すため、全 chart の BDF 化は未達。
元の parity 条件も未完であり、issue は open を維持する。
公開再現 probe `4674b2e8` は全 archive 2,704 files の固定検証・排他的出力を保ち、
独立再生成 6 / 6 PASS、比較命令削除の負例で DIFF を確認した。


### 2026-11-19 area / area3D / doughnut

固定 Go と同じく area3D を area として扱い、通常・積み上げ・100% 積み上げの
塗り、欠損点、doughnut の穴・開始角・ラベルを共有 BDF 経路で描く。

`compat/shared_chart` の合成 18 件で、付帯する table と chart object を固定 Go と
厳密比較する。従来の bar / line / pie 6 件の入力は同一で、追加 12 件は PPTX、
XLSX 埋め込み、XLSX チャートシート、area に doughnut が続く混合プロットを含む。

旧経路の互換差、公開 features と全文書の strict parity が残る。XLSX の全チャート
BDF 化と該当 parity の受け入れ条件は引き続き未達。

### 2026-11-19 scatter / Go alias / 複合プロット

共通経路は数値・文字列 X、欠損点、XLSX のセル参照からのキャッシュ補完を扱う。
固定 Go と同じ型エイリアス、チャート表の X/Y 列、対応する複合プロット、
radar／bubble／surface 系の描画省略と警告を比較する。カテゴリ型に scatter が
続く順序では固定 Go が内部エラーを報告するため、既存の経路を保持する。

### 2026-11-19 チャートタイトルと描画経路

対応する ASCII の長いタイトル、装飾付きラン、複数段落と改行を共有 BDF で描画する。
タイトルの回転や、描画領域に収まらないタイトルでは従来の形式別経路を使う。
共有経路の軸タイトルと円グラフの引き出し線は固定 Go と同様に省き、系列と
データラベルは描画する。公開 PPTX と XLSX features のチャート描画命令と
チャート表が固定 Go と一致した。全文書の strict parity と未対応の埋込チャートは
引き続き受け入れ条件として残る。

### 2026-11-19 埋込 XLSX チャートの検索索引

埋込 BDF チャートのタイトル、凡例、軸目盛、カテゴリ名を描画オブジェクトから
抽出し、タイル上の位置に応じてワークシートの検索索引に登録する。
公開 features では、固定 Go と同じ14件が索引に載ることを確認した。
非チャート図形の索引・グリッド描画の差と、未対応チャートの SVG は残る。

### 2026-11-19 XLSX ChartEx

固定 Go は ChartEx の系列を描かず、同梱画像があればプレビューを表示する。
ワークシートではこの経路に合わせ、プレビューなしの空 SVG を省き警告を出す。
プレビュー画像と、従来の経路に表示内容がある従来型の SVG は引き続き対象として区別する。

有効な stretch プレビューでは表示余白、クロップ、透明度を保持する。空クロップでは
どちらも描画しない。固定 Go が保持する FIGURE と未使用画像部品は省略されるため、
BDF の構造は異なる。ChartEx 系列描画、タイル、再着色、形式固有の TIFF・メタファイル
処理は引き続き対象に残る。

### 2026-11-19 勾配 stop と受け入れ条件の棚卸し

棒・縦棒の勾配で固定 Go と同じ順序を使う。同位置 stop は
XML 順を維持し、単一 stop は単色として描く。sRGB stop の絶対 alpha を保存する。

| 受け入れ条件 | 達成状況と残例 | 調整範囲 |
| --- | --- | --- |
| 共有チャートレンダラ | 対応する棒・線・円・面・ドーナツ・散布図に共通レンダラがある。 | チャート予約内。 |
| PPTX ラベルを BDF に出力 | 対応チャートでラベルを保持。回転、EA 言語指定やフォント依存の差は個別に追跡する。 | チャート内のラベルは予約内。PPTX 本文・ページ全体の組版は別作業。 |
| XLSX チャートを BDF に出力 | 対応系列の native 描画は増えた。テーマ色の stop、棒以外の paint、画像・パターン、狭小領域に従来経路が残る。 | chart model と描画は予約内。共有 sheet・フォント資源に及ぶ改修は調整対象。 |
| 該当 strict parity が pass | チャートの合成比較と公開全文書の差を別々に追跡する。公開 features には非チャート図形やシート構造の差もある。 | チャート内の差は予約内。非チャートの差は各形式・機能の担当と調整。 |

ChartEx の8型は固定 Go で系列やチャート表を生成せず、汎用フレーム処理が
埋込プレビューを描くか URI 警告を返す。全系列の描画を条件とする場合は
別の受け入れ基準が必要。空の source crop で Go が保持する FIGURE、
無使用画像資源、変換と alpha の構造差は MoonBit のプレビュー側の残件。
受け入れ条件のチェック状態は維持する。

### 2026-11-19 棒グラフの放射状グラデーション

棒・縦棒の系列と点に円・矩形・形状の放射状塗りを適用し、系列の凡例キーも
BDF paint で描画する。矩形・形状は固定 Go と同じ円形近似を使う。
入力制限、他の塗り・効果、棒以外のグラデーションは
[共通チャート契約](../../convert/drawingml/CHARTS.md) に記録した。

共有レンダラと PPTX のラベル出力は確認済み。XLSX 全体では画像・パターン塗り、
一部の系列・背景・回転タイトル、狭い領域などの従来経路が残る。
固定 Go の ChartEx 8型の系列非描画は上流の制約。空の crop で固定 Go が
残す FIGURE・未使用画像資源の構造差はプレビュー実装側の残件。
チャートだけの比較と公開全文書の strict parity を別々に追跡し、
未達の受け入れ条件を維持する。

### 2026-11-19 漢字を含むチャートタイトル

漢字・一部の東アジア句読点と ASCII の組み合わせを共有 BDF で描画する。
閉じ句読点の行頭を避ける折り返し、装飾付きラン、検索時の改行連結を確認した。
仮名やハングルの言語処理、回転タイトル、塗りの残差と全文書 strict parity は残る。

### 2026-11-19 回転タイトルと ChartEx の受け入れ残差

通常の rich title に指定された回転は、回転後の行がチャート内に収まり、
プロットと凡例に干渉しない場合に共有 BDF で描画する。従来経路は残す。

固定 Go の ChartEx は、waterfall、treemap、sunburst、funnel、boxWhisker、
paretoLine、regionMap、clusteredColumn の合成入力で系列やチャート表を生成しない。
drawingml の drawFrame は ChartEx URI を汎用埋込プレビューとして扱う。
有効なプレビューがあれば画像を描き、プレビューがなければ URI の警告を返す。
#158 の空の source crop では可視画像は両者ともない。固定 Go は FIGURE、
ローカル変換、透明度命令と未使用画像パーツを保持し、構造差が残る。
固定 Go に系列描画の比較対象がないため、ChartEx 系列まで求める場合の
受け入れ基準は別途確定が必要。元の受け入れ条件は維持する。

### 2026-11-19 ChartEx の空 source crop

有効な画像の stretch crop が画像と交差しない場合も、固定 Go と同じように
図オブジェクトと画像資源を保持する。IMAGE / IMAGE_SUB は生成しない。
欠落・外部・非画像参照、通常描画、ワークシート索引は既存の契約を維持する。
タイル塗り、ChartEx 系列描画、および全文書 strict parity は残件とする。

### 2026-11-19 埋込 XLSX のデータラベルの表示復旧

通常の棒グラフでは、PDF で描かれないサイズのデータラベルが以前からあった。
外側影付き棒グラフ（#184）と点に明示ゼロの explosion を指定した円グラフ（#187）では、
旧 SVG から共有 BDF へ移した入力でもこの表示回帰が起きた。
埋込 XLSX の対象チャートでは、元サイズで PDF 描画ができず、10 pt に戻した行の
BDF 上の幅・高さが枠内に収まるラベルだけを復元する。
10 pt は旧 SVG の値であり、固定 Go との差は意図したもの。
クリップは復元したラベルにだけ適用し、データ表と検索用の全文を保つ。

全文表示と旧 SVG の配置との差は引き続き追跡する。

- 幅 139.6 pt の対照では、旧 SVG と復元後の PDF とも長いラベルの末尾の値 `4` が切れる。
  見える範囲は代替フォントの字幅に依存する。幅 432 pt の対照では両方で値が見える。
- 120 dpi・印刷倍率 50% の対照では、クリップ境界の 1 画素帯に差が残る。
- 高さ 50 pt、手動プロット、値軸上限 4 の縦棒では、`B, 4` を 10 pt にすると
  ベースラインが −4.5 pt になる。復元条件から外れるため元のサイズと検索行を保つ。
  旧 SVG では配置が異なり、この値が見える。

### 共有チャートの軸ラベル位置と棒の方向

`tickLblPos` は Transitional または Strict の Chart 名前空間から取得し、
`tickLblPos` と `barDir` の値は非修飾の `val` 属性から取得する。
固定 Go は外来名前空間の要素や同名の修飾属性を採用する場合があるため、意図した差が残る。
`barDir` 要素自体の名前空間判定、形式別の既存経路、区切り文字の共有経路拡張は引き続き追跡する。
