# bdf.mbt

Prebuilt ES modules for BDF conversion, viewing, rendering, forms, and a
versioned file-format plugin API.
Consumers do not need the MoonBit toolchain.

The unscoped package is published on [npm](https://www.npmjs.com/package/bdf.mbt).
Releases use `YYYY.MM.PATCH` CalVer in `Asia/Tokyo` and npm Trusted Publishing;
the default local staging package is `0.0.0-staging` with `"private": true`.
See [the release guide](https://github.com/f4ah6o/bdf.mbt/blob/main/docs/npm-release.md) for validation and publication.
Install a release that includes the entry points you use (`2026.11.18` and later
include the PDF export, `sheetClipboard`, and JavaScript/Wasm GC export bridges).

## Package entry points

| Import | Purpose |
| --- | --- |
| `bdf.mbt` | Browser/viewer API, including `mount_bdf`, `Viewer`, selection, region rendering, and `bdf_create_native_converter`. |
| `bdf.mbt/workers/native` | Self-installing native builtin converter Worker. |
| `bdf.mbt/workers/render` | Page rasterizing Worker. |
| `bdf.mbt/workers/plugin` | Prebuilt plugin Worker with the builtin DocuWorks adapter and the Excalidraw and Mermaid diagram adapters registered. |
| `bdf.mbt/forms` | `bdf_form_describe`, `bdf_form_fill`, `bdf_form_compile`, `bdf_form_fill_xlsx_print`, `bdf_form_layout`. |
| `bdf.mbt/pdf` | `exportPdf`: write BDF bytes as PDF bytes with pages count, fonts count and warnings. |
| `bdf.mbt/export.js` | JavaScript bridge for conversion and PDF, Markdown, and search text export. |
| `bdf.mbt/wasm-gc.wasm` | The same bridge as a WebAssembly GC binary. Resolve it as a file to serve. |
| `bdf.mbt/xdw` | Raw `bdf_xdw_detect` and `bdf_xdw_convert` bindings. |
| `bdf.mbt/plugin` | Descriptor validation, registry, host, plugin types, and DocuWorks binding helpers. |
| `bdf.mbt/plugin/worker` | `installPluginConverterWorker`. |
| `bdf.mbt/plugin/diagram-bdf` | Shared bounded diagram-to-BDF encoder (`encodeDiagram`, limits, `DiagramEncodeError`). |
| `bdf.mbt/plugin/adapters/docuworks` | `docuworksPlugin` and its format constants. |
| `bdf.mbt/plugin/adapters/excalidraw` | `excalidrawPlugin`: Excalidraw scenes as vector primitives (documented subset). |
| `bdf.mbt/plugin/adapters/mermaid` | `mermaidPlugin`: static Mermaid flowcharts (documented subset). |
| `bdf.mbt/tools/emit-downstream-worker` | Node CLI script for emitting a browser-resolvable plugin Worker. |

Declarations are adjacent to the compiled bundles and in `types/index.d.ts`,
`types/worker.d.ts`, `types/diagram-bdf.d.ts`, `types/pdf.d.ts`,
`types/docuworks.d.ts`, `types/excalidraw.d.ts`, and `types/mermaid.d.ts` for
the typed entries.
Each typed entry selects its own declaration through the export map.
The emitter and prebuilt plugin Worker are executable scripts, not typed APIs.
Do not import undocumented package subpaths.

The native Worker contains 24 formats: csv, xlsx, docx, pptx, font, pdf, image,
ai, tiff, psd, emf, xdw, idml, visio, markdown, html, audio, hpgl, jww, dxf,
sxf, cgm, drawio, and parquet.
The plugin Worker contains only explicitly registered plugins; its prebuilt
version registers the builtin `xdw` adapter (`.xdw` and `.xbd`) plus the
`excalidraw` and `mermaid` diagram adapters.
These are separate hosts, with **no automatic routing between them**.

## Browser quickstart: static files, no bundler

Install the package into your application, then copy its `dist` tree
unchanged into a directory your HTTP server serves:

```sh
npm install bdf.mbt
mkdir -p public
cp -R node_modules/bdf.mbt/dist public/bdf.mbt-dist
```

Start with a clean `public/bdf.mbt-dist` destination and refresh it when updating
versions, preserving the directory structure and relative imports.
Serve `public` as your site root over HTTP(S), with JavaScript MIME types.
Do not open the page through a `file:` URL.
Save this complete example as `public/index.html`:

```html
<!doctype html>
<html lang="en">
<meta charset="utf-8">
<title>BDF conversion</title>
<input id="input" type="file" accept=".xdw,.xbd,.excalidraw,.excalidraw.json,.mmd,.mermaid">
<pre id="status">Loading converter…</pre>
<script type="module">
import { bdf_create_native_converter } from "/bdf.mbt-dist/browser.js";

const converter = bdf_create_native_converter(
  "/bdf.mbt-dist/workers/plugin-converter.mjs",
);
const input = document.querySelector("#input");
const status = document.querySelector("#status");
try {
  const formats = await converter.ready;
  status.textContent = `Ready: ${formats.map(entry => entry.name).join(", ")}`;
  input.addEventListener("change", async () => {
    const file = input.files[0];
    if (!file) return;
    input.disabled = true;
    try {
      const result = await converter.convert(await file.arrayBuffer(), {
        name: file.name,
      });
      status.textContent = JSON.stringify({
        format: result.format,
        summary: result.summary,
        warnings: result.warnings,
        bytes: result.bdf.byteLength,
      }, null, 2);
      // result.bdf is a Uint8Array for saving or passing to the viewer.
    } catch (error) {
      status.textContent = `${error.code ?? "conversion-error"}: ${error.message}`;
    } finally {
      input.disabled = false;
    }
  });
} catch (error) {
  status.textContent = error.message;
}
window.addEventListener("pagehide", () => converter.terminate(), { once: true });
</script>
</html>
```

The prebuilt plugin Worker converts all three registered input formats:
DocuWorks (`.xdw`, `.xbd`), Excalidraw scenes (`.excalidraw`,
`.excalidraw.json`) and static Mermaid flowcharts (`.mmd`, `.mermaid`).
Conversion `params` are per plugin: the builtin DocuWorks adapter accepts
`include_hidden` (default `false`), while the diagram adapters accept no
`params` keys at all, so the example passes none.

`new Worker()` fetches a URL; it does not resolve npm package specifiers.
The example imports a served file directly and passes a served Worker URL.
A bundler may resolve `import { bdf_create_native_converter } from "bdf.mbt"`
in application code, but must also emit the Worker assets or use these static
URLs. Page import maps do not apply inside Workers.

### Selecting and copying

`bdf.mbt` exposes `bdf_create_viewer`, `bdf_selection_text`, and
`bdf_selection_cells_async`.
For a selected range of cells, the async function returns an object with
`text` (TSV) and `html`; it waits for tiles that have not been visited.
It returns no cell result for an ordinary text selection. A selection inside
one cell is treated as text. Copy and cut events on the viewer also provide
the two formats for a cell range. If the browser refuses clipboard access,
the host receives `clipboarderror`.

For callers that already know a sheet view ID and a zero-based, inclusive
rectangle, the render Worker client can retrieve the same formats without a
DOM selection:

```js
import { bdf_render_worker_client } from "bdf.mbt";
const client = bdf_render_worker_client(new Worker("/bdf.mbt-dist/workers/render_worker.js", { type: "module" }));
await client.open({ kind: "buffer", buffer: bdfBytes.buffer });
const { text, html } = await client.sheetClipboard(sheetViewId, {
  row0: 0, col0: 0, row1: 4, col1: 2,
});
client.terminate();
```

Use an `ArrayBuffer` containing exactly the BDF bytes. Merged cells are
expanded and hidden rows and columns omitted. Results and ranges are bounded;
invalid or oversized requests reject. Newly converted CSV and XLSX sheet cells
retain their complete display values, including embedded line breaks and tabs,
independently of visual wrapping and truncation. XLSX values are formatted display
text, not raw values or formulas; hidden values remain hidden. Older BDF files
without cell-value extensions retain the drawing-derived fallback and cannot
recover lost separators. Values are limited to 1 MiB UTF-8 per cell and 64 MiB
per text-extraction budget (including repeated tiles); exceeding limits rejects.
Contradictory complete values for the same coordinate use the first tile value.
The generated browser declarations currently type the renderer client and
selection result as `any`; consumers should validate results at their boundary.

In a multipage viewer, rendering a page does not guarantee its text is ready.
An incomplete page-spanning copy is refused with `clipboarderror` while text
is loaded; `clipboardready` signals that the user can copy again. This is
separate from browser clipboard permission. The selection is cleared if a
selected page is replaced. Verify these behaviors against the version used by
the application; early releases prior to `sheetClipboard` support do not expose
that Worker method.

To use native builtins instead, choose
`/bdf.mbt-dist/workers/native_converter_worker.js` as the Worker URL and use
options supported by the selected native format.
The same client can drive either protocol-compatible browser Worker.
Input is an `ArrayBuffer` or typed-array view, **not a `File` or `Blob`**;
call `file.arrayBuffer()` first.
`ready` resolves to format-entry objects, not a string array.

## Add a plugin with the emitter

A plugin is an imported object containing real functions.
For a minimal **protocol demonstration only**, save `public/zine-plugin.mjs`:

```js
export const plugin = {
  apiVersion: 1,
  name: "zine",
  description: "Zine protocol demonstration",
  extensions: [".zine"],
  detect: bytes => bytes[0] === 0x5a,
  convert(bytes) {
    return { bdf: bytes.slice(), summary: "Echoed bytes; not a BDF document" };
  },
};
```

This echoes its input. It does **not** generate a valid BDF and must not be
used as a document converter or sent to a viewer.
Replace `convert` with a real parser/BDF producer for production use.

Emit a Worker into the same served directory:

```sh
node node_modules/bdf.mbt/dist/tools/emit-downstream-worker.mjs \
  --plugin ./public/zine-plugin.mjs \
  --out ./public/my-plugin-worker.mjs \
  --prefix /bdf.mbt-dist
```

The emitter selects the module's named `plugin` export, falling back to its
`default` export, validates the descriptor, and writes the Worker file.
`--plugin` must be inside the output Worker's directory or a descendant, so
its relative URL stays within the deployment tree.
`--prefix` is an absolute URL path for the copied package `dist` tree, not a
filesystem path or an npm specifier.
Create the output directory first.

The generated Worker registers the supplied plugin first and the builtin
DocuWorks adapter second, so names/extensions must not conflict with `xdw`,
`.xdw`, or `.xbd`.
Point the browser example at `/my-plugin-worker.mjs` to use it.
For a quick check from a page module:

```js
import { bdf_create_native_converter } from "/bdf.mbt-dist/browser.js";
const converter = bdf_create_native_converter("/my-plugin-worker.mjs");
try {
  console.log((await converter.ready).map(entry => entry.name)); // ["zine", "xdw"]
  const result = await converter.convert(new Uint8Array([0x5a, 1, 2]), {
    name: "demo.zine",
  });
  console.log(result.format, [...result.bdf]); // "zine", [90, 1, 2]
} finally {
  converter.terminate();
}
```

**The emitter is not a bundler.** It imports the plugin in Node during generation,
so top-level code and dependencies execute there.
They execute again in the browser Worker at runtime.
Only run the emitter with trusted code; make all dependencies resolvable in
both environments and browser-compatible.
Serve relative dependency files yourself, or bundle the plugin into a suitable
ES module first. The emitter does not rewrite bare imports, bundle dependencies,
or provide Node builtins in the browser.

## Node CLI: convert directly without a Worker

Use Node 20 or later. The direct DocuWorks binding avoids browser Worker APIs.
Save as `convert-xdw.mjs`:

```js
import { readFile, writeFile } from "node:fs/promises";
import { basename } from "node:path";
import * as xdw from "bdf.mbt/xdw";
import { moonbitDocuWorks } from "bdf.mbt/plugin";

const [input, output] = process.argv.slice(2);
if (!input || !output) {
  throw new Error("Usage: node convert-xdw.mjs INPUT.xdw OUTPUT.bdf");
}
const converter = moonbitDocuWorks(xdw);
const bytes = new Uint8Array(await readFile(input));
const result = await converter.convert(bytes, {
  includeHidden: false,
  name: basename(input),
});
await writeFile(output, result.bdf, { flag: "wx" }); // Do not overwrite a file.
console.log(result.summary);
for (const warning of result.warnings ?? []) console.warn(warning);
```

```sh
node convert-xdw.mjs sample.xdw sample.bdf
```

This calls a delegate directly, so it uses `includeHidden`, not host
`params.include_hidden`, and bypasses registry selection and host validation.
The binding still validates its JSON envelope and base64 payload.
The raw `bdf_xdw_convert` returns JSON, not a `Uint8Array`.

The browser client needs `Worker`, `addEventListener`, and browser message
semantics. Node `worker_threads` does not provide that interface unchanged.
For a Node plugin host, use `createConverterHost` with your own transport or
pass an adapted `{ postMessage, onmessage }` target to the installer.
Do not call `bdf_create_native_converter` in Node expecting it to create a
`worker_threads` worker.

## JavaScript and WebAssembly GC bridges

The JavaScript bridge takes base64 input and returns JSON strings. For example,
in Node.js, convert Markdown to BDF and write a PDF:

```js
import { writeFileSync } from "node:fs";
import { bdf_wasm_convert, bdf_wasm_export_pdf } from "bdf.mbt/export.js";

const input = Buffer.from("# Export example").toString("base64");
const document = JSON.parse(bdf_wasm_convert(input, "example.md", "markdown"));
if (!document.ok) throw new Error(document.error);
const pdf = JSON.parse(bdf_wasm_export_pdf(document.bdf, 0));
if (!pdf.ok) throw new Error(pdf.error);
writeFileSync("example.pdf", Buffer.from(pdf.pdf, "base64"));
```

For the browser Wasm bridge, copy the asset resolved by
`import.meta.resolve("bdf.mbt/wasm-gc.wasm")` in your build or copy
`node_modules/bdf.mbt/dist/wasm-gc.wasm` into your static assets. Serve it
with `Content-Type: application/wasm`. The browser must support WebAssembly
GC and the JavaScript string builtins:

```js
const response = await fetch("/bdf.mbt-dist/wasm-gc.wasm");
if (!response.ok) throw new Error(`Wasm download failed: ${response.status}`);
const { instance } = await WebAssembly.instantiateStreaming(response, {
  console: { log() {} },
  spectest: { print_char() {} },
}, { builtins: ["js-string"], importedStringConstants: "_" });

const document = JSON.parse(
  instance.exports.bdf_wasm_convert(btoa("# Export example"), "example.md", "markdown"),
);
if (!document.ok) throw new Error(document.error);
```

## PDF export: BDF bytes to PDF bytes

`exportPdf` from `bdf.mbt/pdf` writes the BDF bytes a converter or a form
fill produced as a PDF: it returns the PDF bytes, the page count, the count
of fonts used and the warnings, and leaves saving the file to the
caller. It runs in the browser and in Node with the same import:

```js
import { exportPdf } from "bdf.mbt/pdf";

const result = await exportPdf(bdfBytes, {
  views: ["page1"],           // optional: view ids; omit for every view
  tagged: false,              // reserved; the writer warns when true
  compress: false,            // reserved; content streams stay uncompressed
  fallbackFont: fontBytes,    // optional: a TrueType/OpenType program
});
console.log(`${result.pages} pages, ${result.fonts} fonts, ${result.warnings.length} warnings`);
if (result.warnings.length > 0) {
  for (const warning of result.warnings) console.warn(`PDF: ${warning}`);
}
```

The conversion runs synchronously in the calling thread; the returned
promise resolves as soon as the bytes are written. The input is only read:
its buffer is never modified or detached. `result.fonts` counts the fonts
the PDF uses — the PDF standard font counts, though no program of it is
embedded — and unknown option keys are ignored, so a misspelled option
(JavaScript) or field (the options JSON of the compiled bridge) falls back
to its default silently; the TypeScript declarations reject them.

### Fallback fonts and Japanese

The text of a document that carries fonts of its own is drawn with those
fonts' embedded subsets. The text that does not — the text of a form fill,
and any text whose own font the document does not name — needs a fallback
font: pass its program (`Uint8Array` bytes of a licensed TrueType or
OpenType font you provide) as `fallbackFont`, and the writer embeds only
the subset of its glyphs that the document's text uses. Without one, that
text is drawn with the PDF standard font, whose codeset covers plain ASCII:
every other character is written as `?` and the result warns about exactly
which characters. A supplied font the writer cannot read also warns.
A single fallback font does not reproduce a document's regular and bold
faces: one program stands in for them all.

Rejects — never an empty PDF as a success — cover the wrong argument types,
a BDF that cannot be read, a requested view the document does not have,
and a selection of views that holds no page (a sheet view, for example).

### Browser: save with a Blob

A fixed-form office template (`.docx`) fills to a document whose views hold
pages, which is the pipeline this entry exists for. The same applies to the
grid text templates. Do not feed it a spreadsheet fill expecting pages: a
sheet view holds no page and the export rejects it (see above).

```html
<script type="module">
import { bdf_form_fill } from "/bdf.mbt-dist/form/form_page.js";
import { exportPdf } from "/bdf.mbt-dist/pdf/index.js";

// your licensed TrueType/OpenType font for the filled text (Japanese needs one)
const fontBytes = await (await fetch("/assets/your-licensed-font.ttf")).arrayBuffer();
// an office form template such as the form's samples: a .docx (or a text template)
const template = new Uint8Array(await (await fetch("/templates/slip.docx")).arrayBuffer());
const filled = JSON.parse(bdf_form_fill(template, JSON.stringify({
  customer: "株式会社みなと商事",                  // your data, against the template's tags
}), "[]", false));
if (!filled.ok) throw new Error(filled.error);
const bdf = Uint8Array.from(atob(filled.bdf), ch => ch.charCodeAt(0));
const result = await exportPdf(bdf, { fallbackFont: new Uint8Array(fontBytes) });
if (result.warnings.length > 0) {
  for (const warning of result.warnings) console.warn(warning);
  // tell the user: a warning means the PDF omits what it says
}
const blob = new Blob([result.bytes], { type: "application/pdf" });
const link = document.querySelector("#download");
link.href = URL.createObjectURL(blob);
link.download = "slip.pdf";
</script>
```

The browser smoke of the repository's library test suite exercises this
pipeline against a converted document with a consumer-passed font; the
installed Node suite exercises the same office-template fill (a multi-page
`.docx` whose Japanese comes back in the written PDF).

### Node: save to a file

```js
import { readFile, writeFile } from "node:fs/promises";
import { exportPdf } from "bdf.mbt/pdf";

const [input, output, font] = process.argv.slice(2);
if (!input || !output || !font) {
  throw new Error("Usage: node export-pdf.mjs INPUT.bdf OUTPUT.pdf FONT.ttf");
}
const result = await exportPdf(new Uint8Array(await readFile(input)), {
  fallbackFont: new Uint8Array(await readFile(font)), // or omit for ASCII-only text
});
for (const warning of result.warnings) console.warn(`PDF: ${warning}`); // never hide these
await writeFile(output, result.bytes, { flag: "wx" }); // Do not overwrite a file.
console.log(`${output}: ${result.pages} pages, ${result.fonts} fonts`);
```

A form-filled BDF connects through `bdf.mbt/forms` (`bdf_form_fill` returns
the BDF the example above exports, base64 in its envelope). The raw
`bdf.mbt/xdw` and plugin API outputs are the same BDF bytes, and so is any
converted document; every route produces the same input for `exportPdf`.

For Excel reports, call `bdf_form_fill_xlsx_print(template, JSON.stringify(values), true)`
with raw XLSX or an XLSX-backed BDFT. Check `ok` before decoding `bdf` and
pass the result to `exportPdf` as above. This uses the workbook's print
settings to produce fixed pages without adding an interactive sheet.
The original `bdf_form_fill` still creates an interactive sheet with
no fixed pages for XLSX.

### What the writer reproduces

| Reproduced | Notes |
| --- | --- |
| Page size, view selection | Page-less views warn; a selection with no page rejects. |
| Text, cells of a form grid, floats in Japanese | Drawn with the document's fonts, or the `fallbackFont` subset. |
| Vector paths, fills, colors, links | As the writer draws them. |
| Opaque axial and radial fills, including text | Stops must include 0 and 1 and stay distinct at PDF numeric precision. |
| Opaque axial and radial path and rectangle strokes | The same stop restrictions apply. |
| Annotations of a link, document metadata title and author | Link targets come from the document. |

| Not reproduced (the result warns) | Message |
| --- | --- |
| Images | `an image is omitted` |
| Cropped images | `a cropped image is omitted` |
| Shadows | `a shadow is omitted` |
| Image filters | `an image filter is omitted` |
| Other gradient fills and strokes, including text strokes | `gradients are approximated with a solid colour` |
| Pattern path fills | `a pattern fill is drawn with its solid colour` |
| Masks | `a mask is omitted; its mask content is not drawn` |
| Tagged structure (`tagged: true`) | `tagged PDF structure is not written yet` |
| Characters the fallback font lacks | `the fallback font has no glyph for: …` |
| An unreadable fallback font | `the fallback font could not be read` / `could not be subset` |
| A font whose license forbids embedding | `… is not embedded: its license does not allow embedding` |
| Characters written as `?` without a usable font | `text without a font of its own is drawn with the PDF standard font, which has no glyph for: …` |
| Deeply nested or broken objects | `objects draw objects too deep`, `an object could not be read`, `a child object could not be read`, `a layer could not be read`, `a path could not be read`, `a clip path could not be read` |

Treat any warning as a visible omission: a result with warnings is not a
faithful reproduction of the source document, so surfaces that show it
should say so. Rectangular pattern fills can also fall back to a solid color
without a warning. Tagged/PDF-A signatures, images and Office round-trips are
outside this writer's scope.

## TypeScript plugin checking

Import types from `bdf.mbt/plugin`; the installer and DocuWorks adapter have
separate runtime entry points as listed above.
With TypeScript installed in your application, save `src/zine-plugin.mts`:

```ts
import type { FormatPlugin } from "bdf.mbt/plugin";

export const plugin = {
  apiVersion: 1,
  name: "zine",
  description: "Zine protocol demonstration",
  extensions: [".zine"],
  detect(bytes) {
    return bytes[0] === 0x5a;
  },
  convert(bytes, options, context) {
    // params are normalized strings; the host supplies these other fields.
    const label = options.params.label ?? options.name;
    return {
      bdf: bytes.slice(), // Protocol demo only; replace with real BDF generation.
      summary: `${label}: ${options.detectedVia}, API ${context.hostApiVersion}`,
      warnings: [],
    };
  },
} satisfies FormatPlugin;
```

Use this `tsconfig.json`:

```json
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "NodeNext",
    "moduleResolution": "NodeNext",
    "lib": ["ES2022", "DOM"],
    "strict": true,
    "rootDir": "src",
    "outDir": "public"
  },
  "include": ["src/zine-plugin.mts"]
}
```

Run `npx tsc --project tsconfig.json`, then use the emitter with
`public/zine-plugin.mjs` as above.
The type-only import disappears from the generated module, leaving no bare
runtime import for the browser to resolve.
`apiVersion: 1` is the contract version, separate from the npm package's
staging or release version.
Generated browser-client types currently return `any`; plugin descriptors have
the more specific declarations shown here.

## Lifecycle, limits, and reference

- Selection is explicit `format`, then detectors in registration order, then
  the longest case-insensitive filename suffix. No match is an error.
  Duplicate names or exact extension claims fail registration.
- Plugins are trusted code at generation time and runtime, not sandboxed.
  The host validates shapes and copies bytes; it does not validate that output
  is semantically valid BDF or constrain a plugin's permissions.
- API v1 options are `format`, `name`, `password`, `params`, and empty `pages`.
  Primitive string/number/boolean params normalize to strings. Unknown options,
  nonempty page selection, and font options fail explicitly.
- Convert-only plugins, including the builtin DocuWorks adapter, support `open`
  by returning a complete document with `pages: 0` and no lease.
  Streaming plugins require `open`, `page`, and `finish`; clients must `close`
  the stream in `finally`, even after `finish`.
- `terminate()` stops a Worker immediately; it is not graceful plugin disposal.
  A plugin whose `open` fails before returning a handle must release its own
  resources. The host can only clean up handles it has received.

For signatures, error codes, streaming examples, ownership transitions,
shutdown ordering, and the complete trust model, see
[`docs/format-plugin-api.md`](../../docs/format-plugin-api.md), which ships
inside this package. For the diagram input formats (Excalidraw scenes and
static Mermaid flowcharts) and their documented subset limits, see
[`docs/diagram-plugins.md`](../../docs/diagram-plugins.md), which also ships
inside this package.
The native Worker and JS-plugin registry remain separate; extending one does
not add formats to the other.

## Licenses

MIT; see `LICENSE`, `NOTICE.md`, and the shipped third-party license texts.
Packaging uses an explicit allowlist and excludes tests, sample corpora,
source maps, and local paths.
