# site/

BDF.mbt のデモサイトのソース。
上流 BDF のサイト（[shibukawa.github.io/bdf](https://shibukawa.github.io/bdf/)）を、
日本語だけにして、bdf.mbt（MoonBit の JS と wasm-gc）で動くように作り直したもの。

## ビルド

```sh
npm run build:site      # moon build（js・wasm-gc）と node site/build.mjs
```

`moon build` でできる束（`browser.js`、`render_worker.js`、`native_converter_worker.js`、
`form_api.js`、`export.js`、`wasm-gc.wasm`）と、ここのファイルを `_build/pages` にまとめる。
Cloudflare Workers Static Assets は `_build/pages` を公開する。

公開用の `npm run build:site:release` は npm の `bdf.mbt@latest` から
ビューア、Worker、フォーム、プラグイン、書き出しの配布済みバンドルを取得する。
`export.js` と `wasm-gc.wasm` がどちらも未収録の旧版は、同じ版の
`origin` の Git タグから両方を生成する。配布物に片方だけがある場合や、
生成に必要なタグがない場合はビルドを停止する。

## ファイル

| パス | 役割 |
| --- | --- |
| `build.mjs` | ビルドの入口。ページ・ドキュメント・サンプル・束を `_build/pages` に集める |
| `build-release.mjs` | 公開用ビルド。npm の `bdf.mbt@latest` から配布済みバンドルを取得して `build.mjs --release` を呼ぶ |
| `home.mjs` | トップページ。上流 `site/home.mjs` の構成を日本語だけで書き直したもの |
| `pdf-preview.mjs` | `/pdf-preview/`（PDF の逐次プレビューと一括変換の比較ページ）の生成 |
| `nav.mjs` | ページの一覧（サイドバーの順）とサイトの定数 |
| `docs.mjs` | Markdown → HTML（見出しの id、目次、サイドバー、リンクの書き換え） |
| `pages/` | ビューア・フォーム・サムネイル・検索テキスト・wasm-gc のページ（そのまま写す） |
| `assets/` | `site.css`（上流の `site/site.css`、MIT）と、ページのスクリプト |
| `docs-src/` | 日本語のドキュメント。上流の `docs/*.ja.md` と、bdf.mbt のために書いた 2 ページ |
| `samples/` | サンプル文書（上流 BDF のテスト用サンプルなど） |
| `previews/` | ギャラリーのカードの画像。`npm run previews:site` がビルドしたサイト自身から作る |
| `licenses/` | フォントとライブラリのライセンス |
| `benchmarks/` | 上流の計測（`upstream.json`）と bdf.mbt の計測（`bdfmbt.json`） |
| `form/` | フォームのページのサンプル（`index.json` と `samples/`）。ビルドで `forms/` に写す |
| `test.mjs` | Playwright のテスト（トップ・ビューア・フォーム・サムネイル・テキスト・wasm-gc・ドキュメント・スマホ幅）。`BDF_ONLY=form` でフォームの段だけ動かす |
| `export-ui.test.mjs` | 書き出し UI の単体テスト |
| `check-links.mjs` | `_build/pages` の中のリンクと画像が実在するか |
| `make-previews.mjs` | ギャラリーの画像を作り直す（`--check` はずれていないかだけ見る） |
| `benchmark.mjs` | bdf.mbt の計測（`--check` は前回から 3 倍以上遅くなっていないかだけ見る） |
| `benchmark-upstream.mjs` | 上流の `docs/benchmarks/latest.json` を取り直す |
| `verify-samples.mjs` | サンプルの SHA-256 を確かめる |
| `copy.txt` | トップページに必ず出る日本語（vlmkit の copy チェックに渡す） |

## ベンチマーク

`npm run build:site` 後、`npm run bench:site -- --check` は既存 JSON を変更せず
基本文書と往復処理を確認する。実測はレビュー承認後に `npm run bench:site -- --upstream-src PATH` で実行する。合成入力はメモリ内で生成し、新規プロセスには同じバイト列の一時コピーを渡す。`npm run bench:fixtures` でも再生成でき、通常のサイトビルドでは配布しない。上流 Go のソースがない場合や
LibreOffice は PDF の fixture 別ページ期待値と PDF リーダの接続が未整備のため、インストール済みでも failures に記録して系列を省略する。

JS Worker / wasm-gc と新規プロセスは別カードにし、上流の変換＋サムネイルも
別に表示する。新規プロセスは変換のみで、出力形式（PDF / BDF）は異なる。
基本入力は上流の SHA-256 と照合し、合成入力は上流の同名ファイルとは別物。上流の大容量２入力は系列間のハッシュ一致が未確認のため、各系列を比較しない参考値として示す。
BDF はタイマー停止後にリーダでページ数、シート、代表テキストを照合する。
失敗したサンプルは除き、3 件未満なら数値を出さない。

電力計測ハーネスは **全 workflow で測定を停止中**。powermetrics のテキスト出力では、
報告された時刻の精度と区間境界の意味から、作業区間全体が切れ目なくサンプリングされた
ことを証明できないため、`bench:power` はサンプラーを起動する前にエラーで終了する。
将来の実装には、誤差を含めても隙間のない区間証明と、CPU・GPU・ANE の明示的な
各 power 値が必要。Combined Power 単独や一部だけの値は SoC の値にしない。旧形式の
電力 JSON や、領域が異なる値を比較表示しない。上流の公表エネルギー値は各相の
領域が記録されていないため、系列ごとの非比較参考値として残す。

ブラウザ電力は、全出力の検証と保持・符号化コストの除外を両立する方法も未実装。
LibreOffice は fixture 別の PDF ページ期待値と PDF 読み戻し、出力 bytes の取得までの
計測区間が未整備で、経過時間・電力ともに省略する。新規プロセスの native / Go と
ブラウザの JS / wasm-gc の変換時間は独立したレビューの対象として残る。

## 上流から取ったもの

- `docs-src/*.md`: 上流 `docs/*.ja.md`（MIT）。取り込んだコミットは `docs-src/UPSTREAM-COMMIT`。
- `docs-src/images/`: 上流 `docs/images/` のうち、文章が参照している 2 枚（MIT）。
- `assets/site.css`: 上流 `site/site.css`（MIT）。bdf.mbt 用の追記は末尾。

上流のサイトが配っているフォント一式と、Go でビルドした `lib/bdf-*.wasm` は含めていない。

## フォームのページ

`pages/form/` と `assets/form.js` は、上流 `site/form/`（`index.html` と `main.ts`、MIT）の
移植。上流は Go にコンパイルした BDF のランタイムを読むが、このページは
`form_page/`（MoonBit の `form` パッケージを JS にしたもの、`form_api.js`）を読む。
テンプレートを読み、タグからデータの JSON Schema を作り、そのスキーマからフォームを作り、
記入済みの BDF をビューア（`browser.js` と `render_worker.js`）で描き、PDF は wasm-gc の
`bdf_wasm_export_pdf` で書き出す。テンプレートもデータもブラウザの外へ出ない。

`form_page/form_page.mbt` の 3 つの関数が、ページと `form` パッケージの間の橋:

| 関数 | すること |
| --- | --- |
| `bdf_form_describe(template, sample)` | 形式・サンプル・JSON Schema・記入途中の名前と値の数 |
| `bdf_form_fill(template, data, open, strict)` | 記入済みの BDF（`open` があれば記入途中の .bdff）と注意 |
| `bdf_form_compile(template, name, data)` | コンパイルした .bdft |

`Result.bdf` は描ける BDF そのもの（`form.fill` が中で変換する）なので、プレビューは
そのままビューアに渡せる。

### 上流と違うところ

- **Office のテンプレートの画像は入らない。** 写真・QR コード・バーコード・署名・印影の
  タグは空のまま残り、記入のたびに注意に出る（`form/ooxml` は画像を埋め込まない）。
  pdfme のテンプレートでは PNG・JPEG・SVG が入る。
- **手書きの署名パッドと、印影の白抜きは無い。** 署名と印影の欄は、画像を選ぶか
  データ URL を入れる欄にした。
- **PDF/A もタグ付き PDF も書き出せない。** 書き出せるのは PDF だけ（上流は PDF/A-2b・2u・2a とタグ付き PDF も書ける）。
- **Excel のシート表示の帳票は PDF に書き出せない。** プレビューと BDF・.bdft の保存はできるが、PDF にできるのはページを持つ帳票（Word・PowerPoint・PDF フォーム・テキスト・pdfme）だけ。シートをページに組む印刷はまだ移植していない。
- **プレビューはブラウザのフォント、PDF は同梱のフォント。** 上流は M PLUS 1p を CDN から
  取ってくるが、このページは `site/form/fonts/` の 2 本（M PLUS 1p と M PLUS 1 Code、
  どちらも SIL OFL 1.1）を同梱する。記入済みの BDF を PDF にするときだけ読み、
  `bdf_wasm_export_pdf_font` が使った文字のサブセットを埋め込む。**BDF そのものには
  フォントは入らない**（BDF を描くのはブラウザで、そちらは端末のフォントを使う）。
  同梱のフォントに字形の無い文字は、別の字に置き換えずに省き、「注意」に残す。
- **`_blank_first` は Office のテンプレートでは効かない**（テキストのテンプレートでは効く）。
- **上流のサンプルの一部はまだ読めない。** 結合したセルをまたぐ繰り返しの行
  （`form-rows.xlsx`・`form-pages.xlsx`）、`{{#tags}}` の外の `{{#_last}}`
  （`form-fixed.pptx`）、`{{#rows}}` の外の `{{#_blank_first}}`（`form-pages.pptx`）、
  相互参照のない PDF（`application.pdf`）。`site/form/index.json` には読めるものだけを並べている。

これらはページの「このページでできないこと」にも出している。

## 書くときの決まり

- 日本語だけ。英語のページも言語の切り替えも作らない。
- ページの中のリンクは、サイトのルートからの相対パス（`docs.mjs` がページの深さに合わせて直す）。
- 上流にあってこのサイトに無いページ（帳票・プリントサーバー・npm パッケージ・設計メモ）への
  リンクは、上流の日本語ページを指す。
- 数値は必ず計測した日と環境を添えて出す（`benchmarks/*.json` の `measuredAt` と `environment`）。
