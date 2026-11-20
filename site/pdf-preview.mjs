import { head, header, footer } from "./docs.mjs";
import { REPO } from "./nav.mjs";

export function pdfPreview() {
  const base = "../";
  return head({
    base,
    title: "PDF の逐次表示 – BDF.mbt",
    description: "全ページの変換を待たずに、PDF の先頭ページから読める BDF.mbt の逐次表示。",
  }) + `
<body class="pdf-preview">
${header({ base })}
<main id="content" class="wrap" tabindex="-1">
<section class="hero">
<h1>全ページの変換を待たずに、PDF の先頭ページを読む</h1>
<p>PDF の<strong>逐次表示</strong>では、1 ページ目の本文や図を描いてから 2 ページ目の変換に進みます。残りのページは順に追加され、変換が続いている間も表示済みのページを読めます。</p>
<p class="actions">
<a class="button primary" href="../viewer/?file=samples/demo.pdf&amp;layout=scroll">20 ページのサンプル PDF を開く</a>
<a class="button" href="#usage">手元の PDF で試す方法</a>
</p>
</section>

<section aria-labelledby="comparison">
<h2 id="comparison">読み始められるタイミング</h2>
<figure class="pdf-preview-comparison">
<div class="pdf-preview-tracks">
<div class="pdf-preview-track">
<h3>従来の一括変換</h3>
<ol>
<li>全ページを変換</li>
<li>完成版 BDF を生成</li>
<li class="pdf-preview-readable"><strong>1 ページ目が読める</strong></li>
</ol>
</div>
<div class="pdf-preview-track">
<h3>逐次表示</h3>
<ol>
<li class="pdf-preview-readable"><strong>1 ページ目が読める</strong><br>先頭ページを変換して描画</li>
<li>残りのページを変換して追加</li>
<li>完成版 BDF を生成</li>
</ol>
</div>
</div>
<figcaption>処理順の比較図です。各段の大きさは処理時間を表しません。</figcaption>
</figure>
</section>

<section aria-labelledby="usage">
<h2 id="usage" tabindex="-1">ビューアでの使い方</h2>
<ol>
<li><a href="../viewer/">ビューア</a>の「ファイルを開く」で PDF を選ぶか、画面にドロップします。対応する変換 Worker を使う場合は自動で逐次表示になります。</li>
<li>表示を「スクロール」にすると、変換中に追加されたページも続けて読めます。上のサンプルはこの表示で開きます。</li>
<li>全ページの変換と完成版の表示が終わると、全文検索、構造付きコピー、BDF の保存と書き出しが使えるようになります。</li>
</ol>
<p>逐次表示は、PDF を読み込んだ後の変換と描画に適用されます。サンプルは PDF ファイル全体を取得してから変換を始めます。</p>
</section>

<section aria-labelledby="support">
<h2 id="support">対応形式と実装状況</h2>
<p>逐次表示の対象は <code>.pdf</code> です。PowerPoint（PPTX）、DocuWorks（XDW）、Excel（XLSX）、Word（DOCX）は今後の対応予定です。</p>
<p>このページはリポジトリの <code>main</code> に統合された実装を説明しています。公開サイトや npm パッケージで使えるかどうかは配布版に含まれる実装によります。<a href="${REPO}/pull/244">逐次表示の実装（PR #244）</a></p>
</section>

<section aria-labelledby="api">
<h2 id="api">組み込み時の有効化</h2>
<p>変換クライアントの <code>ready</code> を待ち、<code>converter.progressivePdf === true</code> を確認します。PDF を <code>viewer.openFile(converter, bytes, options)</code> に渡すときに <code>name</code> と <code>progressivePreview: true</code> を指定します。</p>
<p><code>openFile</code> が最初に返すのは暫定の文書情報です。Worker の <code>finish</code> が検索索引などを確定して完成版 BDF を返し、ビューアは完成版への切り替え後に <code>onPreviewComplete</code> にその結果を渡します。</p>
<p>呼び出し側は <code>openFile()</code> の Promise の reject と <code>onPreviewFailure</code> の両方を処理します。PDF のパスワードが違う場合など、初期変換に失敗すると <code>openFile()</code> が reject します。後続ページの処理や完成版への切り替えに失敗すると <code>onPreviewFailure</code> が呼ばれます。完成版を待つ場合は、<code>onPreviewComplete</code> で resolve し <code>onPreviewFailure</code> で reject する Promise を作り、<code>openFile()</code> の Promise と一緒に <code>Promise.all()</code> で待ちます。</p>
<p>対応能力を通知しない Worker には従来の変換経路を使います。完成版 BDF だけが必要な場合は <code>converter.convert</code> で一括変換できます。<a href="../docs/api.html">bdf.mbt の API</a></p>
</section>
</main>
${footer({ base })}
</body>
</html>`;
}
