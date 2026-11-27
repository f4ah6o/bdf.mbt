# bdf.mbt の API

bdf.mbt は MoonBit のパッケージ群で、JavaScript と wasm-gc の両方にビルドできます。上流 BDF の API と形を合わせてあるので、上流の文書のうち API の説明はそのまま読めます（Go の関数名を MoonBit の関数名に読み替えてください）。

## パッケージ

| パッケージ | 役割 |
| --- | --- |
| `core` | BDF ファイルの読み書き、テキスト索引、オブジェクトの復号 |
| `crypto` | PBKDF2・HKDF・AES-KW・AES-GCM・P-256 ECDH（暗号化 BDF の復号） |
| `render` | 描画命令への展開、検索、表計算のシート、再生位置のカーソル |
| `viewer` | 単ページ・見開き・連続表示のページ配置とビュー選択モデル |
| `convert/*` | 形式ごとの変換器（pdf、docx、xlsx、pptx、csv、markdown、html、font、image、drawio、dxf、jww、sxf、cgm、visio、idml、psd、tiff、emf、xdw、parquet、audio、ai、hpgl） |
| `convert/all` | すべての形式を 1 つの入口から変換する振り分け。変換 Worker と wasm-gc の橋が共用する |
| `form` | テンプレートのタグから JSON Schema を作り、データを記入して BDF にする帳票の中身 |
| `form_page` | フォームのページが呼ぶ JS 側の入口（`bdf_form_describe`・`bdf_form_fill`・`bdf_form_compile`） |
| `browser` | ブラウザ用のビューア、変換 Worker のクライアント、描画 Worker |
| `thumbnail` | 1 ページ目のサムネイル配置と PNG エンコード |
| `segment` | ページ範囲の切り出しとホスト暗号を使った ECDH シーリング |
| `sign/*` | JCS 正規化、BDF 署名フレーム、CMS / X.509 署名と検証（`sign/jcs`・`sign/document`・`sign/cms`） |
| `print/*` | IPP クライアント・サーバー、PWG/URF/PCLm ラスタ、DNS-SD |
| `export/pdf` | BDF から PDF を書き出す |
| `export/pdf_js` | `export/pdf` の JS 側の入口（npm の `bdf.mbt/pdf` が呼ぶ） |
| `export/postscript` | BDF から PostScript を書き出す |
| `export/markdown` | BDF から Markdown を書き出す |
| `export/search` | BDF から検索用テキストを取り出す |
| `bridge/wasm` | JS・wasm-gc 共用の変換・書き出しの入口（文字列と JSON だけをやりとりする） |
| `cmd/bdf` | 実験的な読み取り専用 BDF CLI（linear wasm 向け、詳細は `docs/cli.md`） |

## JavaScript（JS ターゲット）

```js
import { bdf_create_viewer, bdf_create_native_converter } from "./browser.js";

const viewer = bdf_create_viewer(host, {
  workerUrl: "./render_worker.js",
  layout: "single",           // "single" | "spread" | "continuous"
});
await viewer.open({ kind: "buffer", buffer: bytes.buffer });
viewer.setView(id);           // ビュー（ページ・シート）の切り替え
viewer.setZoom(1.25);
viewer.scrollToPage(3);
const hit = await viewer.find("canvas");   // { index, total, more }

const converter = bdf_create_native_converter("./native_converter_worker.js");
const { bdf, summary } = await converter.convert(bytes, { name: "basic.docx" });
```

そのほか、`mount_bdf`・`mount_bdf_async`・`mount_bdf_interactive_async`（文書をそのまま描く）、`render_bdf_sheet_region_async`（シートの一部だけを描く）、`bdf_selection_text`（選択中のテキスト）、`bdf_selection_cells`（選択中のセルのクリップボードデータ）があります。

npm に出ている `bdf.mbt` パッケージは、この `browser` のビルド（`bdf.mbt`・`bdf.mbt/workers/native`・`bdf.mbt/workers/render`）に加えて、`bdf.mbt/forms`（`bdf_form_describe`・`bdf_form_fill`・`bdf_form_compile`）、`bdf.mbt/pdf`（BDF を PDF に書き出す `exportPdf`）、`bdf.mbt/export.js` と `bdf.mbt/wasm-gc.wasm`（変換・書き出しの JS / Wasm GC ブリッジ）、`bdf.mbt/xdw`（DocuWorks の検出と変換の生のバインディング）を用意しています。

## プラグイン API（JavaScript）

入力形式を、変換の振り分けコードを書き換えずに足すための、バージョン付きの JavaScript API です。API バージョンは 1 で、ホストは版を交渉せず、完全に一致するものだけを受け付けます。プラグインは Worker の起動時にコードとして登録します。メッセージや JSON で届いた記述子を評価することはありません。

| 入口 | 役割 |
| --- | --- |
| `bdf.mbt/plugin` | 記述子の検証、レジストリ、ホスト、DocuWorks のバインディング |
| `bdf.mbt/plugin/worker` | `installPluginConverterWorker`（Worker の起動時に登録する） |
| `bdf.mbt/plugin/diagram-bdf` | 共有の図形エンコーダ（`encodeDiagram`・`encodeDiagramDocument`・上限・`DiagramEncodeError`） |
| `bdf.mbt/plugin/adapters/docuworks` | `docuworksPlugin`（DocuWorks の組み込みアダプタ） |
| `bdf.mbt/plugin/adapters/excalidraw` | `excalidrawPlugin`（Excalidraw の基本図形・矢印・プレーンテキスト） |
| `bdf.mbt/plugin/adapters/mermaid` | `mermaidPlugin`（静的な Mermaid フローチャートの一部） |
| `bdf.mbt/workers/plugin` | 既成のプラグイン Worker（DocuWorks と図の 2 つを登録） |
| `bdf.mbt/tools/emit-downstream-worker` | 下流のプラグイン Worker を書き出す Node のスクリプト |

```js
import { installPluginConverterWorker } from "bdf.mbt/plugin/worker";
import { excalidrawPlugin } from "bdf.mbt/plugin/adapters/excalidraw";
import { mermaidPlugin } from "bdf.mbt/plugin/adapters/mermaid";

installPluginConverterWorker([excalidrawPlugin(), mermaidPlugin()]);
```

プラグインの Worker は、組み込みの `native_converter_worker` と同じ `init`・`convert`・`open`・`page`・`finish`・`close` のメッセージ形式を話すので、`bdf_create_native_converter` のクライアントでそのまま動きます。2 つのホストの間に自動の振り分けはありません。呼ぶ側が、形式か拡張子で決めます。このサイトのビューアは、`.mmd`・`.mermaid`・`.excalidraw`・`.excalidraw.json` だけをプラグインの Worker に渡し、Visio・draw.io とその他の形式は `native_converter_worker.js` に残しています。

Mermaid は Mermaid 本体の互換実装ではありません。`flowchart`・`graph` の静的な一部（ノード、エッジ、ラベル、`%%` コメント）だけで、シーケンス図・クラス図などの他の図、`subgraph`、`classDef`・`style`・`linkStyle`、`click` とコールバック、`%%{...}%%` のディレクティブ、HTML のラベル、任意の JavaScript は拒否します。レイアウトは決まった層分けの近似で、Mermaid の描画エンジンではありません。Excalidraw は基本図形・直線・矢印・プレーンテキストだけで、手書き風の線、スケッチの塗り、フリーハンド、埋め込み画像、独自フォントは対象外です（警告を出します）。どちらも、ファイルをネットワークに送らず、埋め込まれた外部リソースを読みません。

資料:

- [図のプラグインの設計と範囲](https://github.com/f4ah6o/bdf.mbt/blob/main/docs/diagram-plugins.md)
- [ファイル形式プラグイン API](https://github.com/f4ah6o/bdf.mbt/blob/main/docs/format-plugin-api.md)
- [bdf.mbt パッケージの README](https://github.com/f4ah6o/bdf.mbt/blob/main/plugin/library/README.md)
- [npm の bdf.mbt パッケージ](https://www.npmjs.com/package/bdf.mbt)

## wasm-gc（`bridge/wasm`）

wasm-gc の入口は、文字列（base64）と JSON だけをやりとりします。canvas を呼べないため、描画は JS 側のレンダラが担当します。

```js
const { instance } = await WebAssembly.instantiate(bytes, {
  console: { log() {} },
  spectest: { print_char() {} },
});

JSON.parse(instance.exports.bdf_wasm_pdf(pdfBase64, ""));              // PDF → BDF
JSON.parse(instance.exports.bdf_wasm_convert(b64, "basic.docx", ""));  // 任意の形式 → BDF（"" で判別）
JSON.parse(instance.exports.bdf_wasm_export_pdf(bdfBase64, 0));       // BDF → PDF
JSON.parse(instance.exports.bdf_wasm_export_pdf_font(bdfBase64, 0, fontBase64)); // BDF → PDF（代替フォントつき）
JSON.parse(instance.exports.bdf_wasm_markdown(bdfBase64, "zip"));     // BDF → Markdown
JSON.parse(instance.exports.bdf_wasm_search_text(bdfBase64));         // BDF → 検索用テキスト
```

## ビルド

```sh
moon build --target js --release
moon build bridge/wasm --target wasm-gc --release
node site/build.mjs
```

## 上流との違い

- 上流の `bdf` コマンド（Go の CLI）はありません。変換はブラウザの Worker か、JS / wasm-gc の入口から呼びます（単一 BDF の参照用に実験的な読み取り専用 CLI `cmd/bdf` があります。詳細は [`docs/cli.md`](https://github.com/f4ah6o/bdf.mbt/blob/main/docs/cli.md)）。
- プリント基板（Gerber・Excellon、KiCad）、楽譜（MML・MIDI・MusicXML）、EPUB の変換器は移植の対象から外しました。ソースとフィクスチャはリポジトリに残していますが、保守対象ではなく、変換 Worker の一覧にも含めていません。音声ファイルの再生と、プリント基板以外の CAD は引き続き対象です。
- サーバー側の Go パッケージ（`converter/*`、`printd`）は移植していません。帳票のテンプレートは `form` パッケージが担い、このサイトのフォームのページがテンプレートの読み込み・記入・PDF の書き出しに使っています（画像の埋め込みなど、上流にあってこちらに無いものはページの「このページでできないこと」を参照）。プリントサーバーの文書はこのサイトにはありません（[上流の文書](https://shibukawa.github.io/bdf/docs/forms.ja.html)を参照）。
- wasm-gc は canvas を呼べないため、描画を伴う機能（ビューア・サムネイル）は JS ターゲットだけです。変換は JS と同じ `convert/all` の振り分けで、対応しているすべての形式を `bdf_wasm_convert` が BDF にします（`bdf_wasm_pdf` は PDF 専用の入口で、パスワードを渡せます）。書き出しも、BDF→PDF（タグ付きと代替フォントの埋め込みも）・Markdown・検索用テキストが wasm-gc で動きます。このサイトの wasm-gc デモがそのまま使っています。
