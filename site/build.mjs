// このサイトのビルド。site/ のページと bdf.mbt の束を
// _build/pages にまとめる。Cloudflare Workers Static Assets はこのディレクトリを公開する。
import { cp, mkdir, readFile, readdir, rm, stat, writeFile } from "node:fs/promises";
import { existsSync } from "node:fs";
import { dirname, join, relative, resolve } from "node:path";
import { transform } from "esbuild";
import { home } from "./home.mjs";
import { pdfPreview } from "./pdf-preview.mjs";
import { docPage, renderMarkdown } from "./docs.mjs";
import { PAGES } from "./nav.mjs";

const site = resolve(import.meta.dirname);
const root = resolve(site, "..");
const out = join(root, "_build/pages");
const maxAssetBytes = 25 * 1024 * 1024;
const [mode, runtimeRoot, releaseSource, ...extraArgs] = process.argv.slice(2);
const published = mode === "--release";
if (mode !== undefined && (!published || !runtimeRoot || extraArgs.length)) {
  throw new Error("usage: node site/build.mjs [--release <npm package> [<release source>]]");
}

const log = (message) => console.log(message);

await rm(out, { recursive: true, force: true });
await mkdir(out, { recursive: true });

/** ディレクトリをまるごと写す（無ければ飛ばす）。 */
async function copyTree(from, to) {
  if (!existsSync(from)) {
    log("skip (missing): " + from);
    return;
  }
  await mkdir(dirname(to), { recursive: true });
  await cp(from, to, { recursive: true });
}

const bridges = [
  ["_build/js/release/build/bridge/wasm/wasm.js", "export.js"],
  ["_build/wasm-gc/release/build/bridge/wasm/wasm.wasm", "wasm-gc.wasm"],
];
/** 開発時は作業中の MoonBit ソースから生成した束を使う。 */
const developmentBundles = [
  ["_build/js/release/build/browser/browser.js", "browser.js"],
  ["_build/js/release/build/render_worker/render_worker.js", "render_worker.js"],
  ["_build/js/release/build/native_converter_worker/native_converter_worker.js", "native_converter_worker.js"],
  ["_build/js/release/build/form_page/form_page.js", "form_api.js"],
  ...bridges,
];
const siteBundles = published ? [
  [join(runtimeRoot, "dist/browser.js"), "browser.js"],
  [join(runtimeRoot, "dist/workers/render_worker.js"), "render_worker.js"],
  [join(runtimeRoot, "dist/workers/native_converter_worker.js"), "native_converter_worker.js"],
  [join(runtimeRoot, "dist/form/form_page.js"), "form_api.js"],
  ...bridges.map(([from, to]) => [releaseSource ? join(releaseSource, from) : join(runtimeRoot, "dist", to), to]),
] : developmentBundles.map(([from, to]) => [join(root, from), to]);
for (const [source, to] of siteBundles) {
  if (!existsSync(source)) {
    if (published) throw new Error("missing release bundle: " + source);
    log("missing bundle: " + source);
    continue;
  }
  const destination = join(out, to);
  if (to === "browser.js") {
    // MoonBit's browser bundle can exceed the Cloudflare per-file limit.
    const { code } = await transform(await readFile(source, "utf8"), { minifyWhitespace: true });
    await writeFile(destination, code);
  } else {
    await cp(source, destination);
  }
}

/** プラグインの変換 Worker（Mermaid・Excalidraw）が読む、公式プラグイン API の実装。 */
if (published) {
  await cp(join(runtimeRoot, "dist/plugin"), join(out, "plugin"), { recursive: true });
} else {
  await copyTree(join(root, "plugin/src"), join(out, "plugin"));
}

/** フォントやサンプル、プレビュー画像。 */
await copyTree(join(site, "assets"), out);
await copyTree(join(site, "samples"), join(out, "samples"));
await copyTree(join(site, "previews"), join(out, "previews"));
await copyTree(join(site, "licenses"), join(out, "licenses"));
// Synthetic benchmark inputs are staged only by the benchmark harness.
await mkdir(join(out, "benchmarks"), { recursive: true });
await cp(join(site, "benchmarks"), join(out, "benchmarks"), { recursive: true, filter: source => source !== join(site, "benchmarks/fixtures") });
await copyTree(join(root, "node_modules/minisearch/dist/es"), join(out, "minisearch"));
await copyTree(join(site, "docs-src/images"), join(out, "docs/images"));

/** フォームのページのサンプル（テンプレートと、その形のデータ）。 */
await copyTree(join(site, "form/samples"), join(out, "forms"));
await copyTree(join(site, "form/fonts"), join(out, "forms/fonts"));
await cp(join(site, "form/index.json"), join(out, "forms/index.json"));

/** サンプルの別名（トップページは demo.pdf / demo.bdf を開く）。 */
const aliases = [
  ["upstream-demo.bdf", "demo.bdf"],
  ["upstream-demo.pdf", "demo.pdf"],
];
for (const [from, to] of aliases) {
  const source = join(out, "samples", from);
  if (existsSync(source)) await cp(source, join(out, "samples", to));
}

/** ページ。 */
await writeFile(join(out, "index.html"), home());
await mkdir(join(out, "pdf-preview"));
await writeFile(join(out, "pdf-preview/index.html"), pdfPreview());
for (const name of await readdir(join(site, "pages"))) {
  await copyTree(join(site, "pages", name), join(out, name));
}

/** 上流の文書のうち、Go 固有の手順を含むページの冒頭に置く断り書き。 */
const NOTES = {
  "formats/index": "bdf.mbt は MHTML（<code>.mht</code>、<code>.mhtml</code>）に未対応です。基板、楽譜、EPUB の形式は移植対象から除外しています。",
  "formats/pdf": "bdf.mbt のビューアでは、変換済みのページから読める<a href=\"../../pdf-preview/\">PDF の逐次表示</a>を利用できます。",
  "formats/document": "bdf.mbt は MHTML（<code>.mht</code>、<code>.mhtml</code>）に未対応です。",
  why: "bdf.mbt は MHTML（<code>.mht</code>、<code>.mhtml</code>）に未対応です。基板、楽譜、EPUB の形式は移植対象から除外しています。",
  "getting-started": "bdf.mbt では、ビルドは <code>moon build</code>、変換はブラウザの変換 Worker か wasm-gc の入口から呼びます。<code>bdf</code> コマンドはありません。",
  "integrating-to-frontend": "bdf.mbt では <code>@bdfkit/*</code> の代わりに、このリポジトリの <code>browser</code> パッケージ（<code>browser.js</code> と <code>render_worker.js</code>）を使います。API の形は上流と同じです。",
  "integrate-to-server": "bdf.mbt に Go のサーバー実装はありません。サーバーで変換するときは上流 BDF の Go 実装を使ってください。このサイトの変換はブラウザと wasm-gc で行います。",
  rendering: "bdf.mbt は描画をブラウザの Canvas に任せます。Go の <code>image.Image</code> や Ebitengine に当たるものはありません。",
  "build-wasm-runtime": "bdf.mbt の wasm-gc は <code>moon build bridge/wasm --target wasm-gc --release</code> で作ります。TinyGo や Go は使いません。",
  "architecture/cli": "bdf.mbt には <code>bdf</code> コマンドがありません。ビルドと実行の入口は「bdf.mbt の API」にまとめています。",
  "architecture/layout": "bdf.mbt のフォルダ構成は MoonBit のパッケージ構成です（<code>core</code>、<code>render</code>、<code>convert/*</code>、<code>browser</code>、<code>export/*</code>、<code>bridge/wasm</code>）。MHTML（<code>.mht</code>、<code>.mhtml</code>）は未対応です。基板、楽譜、EPUB の形式は移植対象から除外しています。",
  "architecture/development": "bdf.mbt のテストは <code>moon test</code> と <code>node site/test.mjs</code> です。",
  "examples/index": "この構成のサンプルは Go のサーバーで作られています。bdf.mbt では、ブラウザ内の変換（<code>viewer/</code>）で置き換えられます。",
  "examples/light-server": "この構成のサンプルは Go のサーバーで作られています。bdf.mbt では、ブラウザ内の変換（<code>viewer/</code>）で置き換えられます。",
  "examples/preview-server": "この構成のサンプルは Go のサーバーで作られています。bdf.mbt では、ブラウザ内の変換（<code>viewer/</code>）で置き換えられます。",
  "examples/search": "この構成のサンプルは Go のサーバーで作られています。テキストの取り出しは bdf.mbt の wasm-gc（<code>bdf_wasm_search_text</code>）でも行えます。",
  "examples/secure-reader": "この構成のサンプルは Go のサーバーで作られています。bdf.mbt でもパスワード付き BDF の復号は <code>browser</code> パッケージで行えます。",
};

/** bdf.mbt のために書いたページ（上流の文書を写したものではない）。 */
const IDS_OWN = new Set(["api", "licenses", "formats/xdw"]);

/** ドキュメント。site/docs-src/<id>.md を docs/<id>.html にする。 */
let docs = 0;
for (const page of PAGES) {
  const source = join(site, "docs-src", page.id + ".md");
  if (!existsSync(source)) {
    log("missing doc: " + page.id);
    continue;
  }
  const markdown = await readFile(source, "utf8");
  const rendered = renderMarkdown(markdown, { fromId: page.id });
  const note = NOTES[page.id];
  const html = note
    ? rendered.html.replace(/<\/h1>/, "</h1>\n<div class=\"note-box\"><p>" + note + "</p></div>")
    : rendered.html;
  const toc = rendered.toc;
  const target = join(out, "docs", page.id + ".html");
  await mkdir(dirname(target), { recursive: true });
  const own = IDS_OWN.has(page.id);
  await writeFile(target, docPage({ id: page.id, label: page.label, html, toc, source: own ? "own" : "upstream" }));
  docs += 1;
}
log("docs: " + docs + " pages");

/** サイトの地図。 */
const urls = ["index.html", "pdf-preview/index.html", "viewer/index.html", "thumbnail/index.html", "text/index.html", "form/index.html", "wasm-gc.html",
  ...PAGES.map((page) => "docs/" + page.id + ".html")];
await writeFile(join(out, "sitemap.txt"), urls.join("\n") + "\n");

for (const entry of await readdir(out, { recursive: true, withFileTypes: true })) {
  if (entry.isDirectory()) continue;
  const asset = join(entry.parentPath, entry.name);
  const { size } = await stat(asset);
  if (size > maxAssetBytes) {
    throw new Error(`Cloudflare Static Assets limit (25 MiB) exceeded: ${relative(out, asset)} (${size} bytes)`);
  }
}

log("built " + out);
