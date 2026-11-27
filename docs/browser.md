# Browser integration and viewer

The `browser` package compiles to a JS-target foreign library exporting
`mount_bdf_async`, `mount_bdf_split_async`, the encrypted-document entry points,
`mount_bdf`, the Worker-backed `Viewer` (`bdf_create_viewer`), converter Worker
clients, audio/MIDI players, and thumbnail helpers. It draws BDF documents into
Canvas elements using the MoonBit BDF parser, command decoder, and page layout
engine without the original TypeScript renderer.

For prebuilt npm package imports and static-file quickstart examples, see
[plugin/library/README.md](../plugin/library/README.md).

## Contents

- [Direct Canvas mounting and encryption](#direct-canvas-mounting-and-encryption)
- [Worker-backed viewer](#worker-backed-viewer)
- [Audio and MIDI playback](#audio-and-midi-playback)
- [Converter Worker](#converter-worker)
- [Region rendering](#region-rendering)
- [Split and encrypted document loaders](#split-and-encrypted-document-loaders)
- [Interactive text, selection and search](#interactive-text-selection-and-search)
- [Progressive previews](#progressive-previews)
- [PNG thumbnails](#png-thumbnails)

## Direct Canvas mounting and encryption

```sh
moon build --target js
# Find the linked browser artifact under _build/js.
```

```js
// import { mount_bdf_async, mount_bdf_split_async, mount_bdf_encrypted_async, mount_bdf_encrypted_split_async, mount_bdf } from "<compiled browser JS module>";
const bytes = new Uint8Array(await (await fetch("/sample.bdf")).arrayBuffer());
const pageCount = await mount_bdf_async(document.querySelector("#preview"), bytes, "spread");
// mount_bdf is synchronous and supports documents without images or embedded fonts.
```

Encrypt an unencrypted single-file document with Web Crypto in a secure
browser context. A zero iteration count selects the upstream default of
600,000 PBKDF2 iterations. For P-256, pass the recipient's uncompressed
65-byte raw public key.

```js
const protectedBytes = await encrypt_bdf_password(bytes, password, 0);
const publicKeyBytes = new Uint8Array(await crypto.subtle.exportKey('raw', recipientPublicKey));
const recipientBytes = await encrypt_bdf_ecdh(bytes, publicKeyBytes);
// A caller-authorized request for zero-based page 13, in 10-page segments.
const have = JSON.stringify([{ view: 'pages', from: 0, to: 10 }]);
const segmentBytes = await encrypt_bdf_segment_ecdh(bytes, publicKeyBytes, 'pages', 13, 10, have);
```

`encrypt_bdf_segment_ecdh` uses fresh Web Crypto keys and returns a sealed
single-file segment. The view may be an empty string to select the first view;
nonpositive segment sizes select 10. `have` is a JSON array of previously held
half-open ranges, or an empty string. The host must authorize the request
before calling it. Segment writing validates the source's stored parts and
supports unencrypted page documents without sheet or music views.

This currently supports fixed/flow, scroll and sheet BDF documents whose BOBJ parts use
the implemented drawing subset. It does not try to convert
PDF/Office documents. The asynchronous entry point loads image and embedded font
parts before drawing and retains them for the lifetime of the mounted view. It supports raster images, SVG,
and image patterns. A Worker-backed viewer is available as described below; additional viewer features remain in progress.

## Worker-backed viewer

```js
const viewer = bdf_create_viewer(document.querySelector('#preview'), {
  workerUrl: '/render_worker.js',
  layout: 'single',
});
await viewer.open({ kind: 'single', url: '/sample.bdf', range: true });
viewer.setLayout('spread');
viewer.setZoom(1.5);
await viewer.find('text');
viewer.destroy();
```

The returned object provides `stage`, `surface`, `renderer`, document and view
getters, and emits `documentchange`, `viewchange`, `findchange`, and conversion
events. Supply an existing `renderer` to retain ownership of that client. A
converter with `open`, `page`, `finish`, and `close` methods can be passed to
`openFile` for incremental conversion. The viewer exposes the upstream
methods and events; remaining behavioral differences are tracked in
[port status](port-status.md).

Asynchronous page mounts use an `IntersectionObserver` with a 600-pixel
margin to load and draw nearby pages. They release a page's Canvas backing
store when it leaves that region and redraw it when it returns. Split
documents fetch image, path and other drawing resources on demand. Interactive
mounts currently preload text objects and fonts for synchronous search and
selection. Without `IntersectionObserver`, mounts fall back to eager drawing
and a 256-page limit; the synchronous `mount_bdf` also uses eager drawing.

For a sheet, the asynchronous mount uses the host's width and height as its
viewport, fetching visible tiles as it scrolls. Give the host dimensions in CSS;
when they are absent, it defaults to 640 by 400 pixels. It returns `1` for the
sheet view. `unmount_bdf` releases images, fonts, observers and pending work.
The interactive entry points add selectable text and safe links for loaded
tiles, retaining visited text layers while scrolling. Each tile currently has
its own accessible table; a single combined accessibility tree and frozen
panes are still being ported. The synchronous `mount_bdf` entry point supports
fixed/flow pages and scroll strips without asynchronous resources.

Scroll strips are stacked without gaps regardless of the requested page layout.
For fixed and flow views, `continuous` mounts full pages without gaps, matching
the upstream viewer. A constrained host remains a scrollable viewport while
the page surface holds the full document extent. To render the cropped body
rectangles and configured gap of a flow view, use the continuous-region
renderer below.

For a mounted fixed, flow, scroll or sheet view, the controls change the
rendering without reloading the document:

```js
bdf_set_zoom(host, 1.5);           // finite values greater than 0 and at most 8
bdf_set_layout(host, 'spread');    // 'single', 'spread', or 'continuous'
bdf_scroll_to_page(host, 2);      // zero-based; an invalid index is ignored
```

Zoom redraws from the original objects at the current device pixel ratio and
keeps the active text selection and search results aligned. A sheet redraws
the visible tiles asynchronously and returns to its origin on zoom or layout
changes, as the upstream viewer does. Raster images and
fonts remain loaded until the host is unmounted, remounted, or removed from
the document. Page bitmaps are limited to 8192 pixels per side and 16,777,216
pixels in total; a zoom that exceeds these limits for a visible page fails
without changing the current view. Newly visible oversized pages report an
`error` event. Page zoom rendering is asynchronous. Layout choice and page navigation apply to page views; a sheet
keeps its layout. A page view with MIDI can switch between its score and a
piano roll:

```js
await bdf_set_music_mode_async(host, 'piano-roll');
await bdf_set_music_mode_async(host, 'score');
```

The piano roll follows zoom, has no searchable text, and loads split MIDI parts
on demand. Views without a MIDI sequence remain in their current display.

## Audio and MIDI playback

Views containing a recording can create a player after mounting. Pass an
existing audio element to show its native controls, or `null` to create one:

```js
const player = await bdf_audio_player_for_view_async(host, null);
if (player) {
  player.onUpdate = () => console.log(player.state, player.position);
  playButton.addEventListener('click', () => player.play());
  pauseButton.addEventListener('click', () => player.pause());
  // player.seek(10) seeks in seconds.
  // player.cursorAt(player.position) returns the current cue line.
  // player.timeAt(0) returns the nearest occurrence of system 0.
}
```

Create the player before the click, then call `play()` in the user gesture;
browsers may block playback started outside one.

The player also exposes `duration`, `playing`, `speedPercent`,
`setSpeedPercent`, `stop`, `onEnd`, and `onError`. Split recordings and cues
are loaded on demand. Unmounting or replacing the host disposes its players;
an absent recording returns `null`. For independent data, use
`bdf_audio_player(bytesOrBlob, mediaType, cuesOrNull, elementOrNull)` and
dispose the returned player when finished. The cue object uses the upstream
`{ systems, cues }` format.

For a MIDI view, prepare a player and start it from a user gesture:

```js
const music = await bdf_music_player_for_view_async(host, null);
if (music) {
  music.onUpdate = () => console.log(music.state, music.position);
  playButton.addEventListener('click', () => music.play());
  pauseButton.addEventListener('click', () => music.pause());
  music.setSpeedPercent(125);
  music.setMetronome(true);
  // music.cursorAt(music.position) locates the cursor in the score.
  // music.timeAt(system, x) finds the nearest playback time at that position.
}
```

The player synthesizes General MIDI instruments and drums with Web Audio,
including pitch bend, channel controls, sustain, tempo changes and the
metronome. It loads split MIDI and cue parts on demand, and closes its audio
context when disposed or when the host is unmounted. An absent MIDI sequence
returns `null`. `bdf_music_player(bytesOrSequence, cuesOrNull, optionsOrNull)`
creates an independent player. Options include `context`, `volume`,
`lookahead`, and `interval`, as in the upstream player. Playback currently uses
a snapshot of the sequence at construction; later changes to the supplied or
exposed sequence object are not reflected yet.

## Converter Worker

The MoonBit converter runs the full native converter set without a Go runtime:
PDF, Office, image, music, reader-mode, audio, and CAD formats. Build with
`moon build --target js` and serve the generated
`native_converter_worker/native_converter_worker.js`:

```js
const converter = bdf_create_native_converter('/native_converter_worker.js');
const formats = await converter.ready;
const result = await converter.convert(inputBytes, { name: 'picture.bmp' });
converter.terminate();
```

`open()` returns the complete document with `pages: 0` for single-page
formats and a `stream` for multi-page formats; `page(stream, index)` returns one
page and `finish(stream)` returns the whole document, as upstream does. The
Worker advertises every format it dispatches (see `converter.ready`) and reads
a `fonts` directory URL through `index.json` plus TrueType/OpenType files.
JPEG, PNG, WebP and AVIF support EXIF and XMP metadata, GIF supports XMP, SVG
supports RDF metadata, and JPEG also supports IPTC. Some malformed SVG or XMP,
other XML character encodings and PNG Creation Time timezone abbreviations are
not yet supported. `bdf_converter_client` can also wrap its Worker; pass an
empty Wasm URL.

The converter client can also run an existing compatible Go or TinyGo converter Wasm
module in a dedicated Worker. Build with `moon build --target js` and serve the
generated `converter_worker/converter_worker.js` alongside the matching
compiler's `wasm_exec.js` and the converter Wasm file. The `runtime` query
parameter identifies the JavaScript runtime relative to the Worker URL:

```js
const workerUrl = new URL('/converter_worker.js', location.href);
workerUrl.searchParams.set('runtime', '/wasm_exec.js');
const converter = bdf_create_converter(workerUrl.href, '/converter.wasm');
const formats = await converter.ready;
const result = await converter.convert(inputBytes, { name: 'report.pdf' });
const opened = await converter.open(inputBytes, { name: 'report.pdf' });
if (opened.stream) {
  const firstPage = await converter.page(opened.stream, 0);
  const complete = await converter.finish(opened.stream);
  await converter.close(opened.stream);
}
converter.terminate();
```

`bdf_converter_client(worker, wasmUrl)` accepts an existing Worker instead.
The runtime JavaScript must match the compiler used for the Wasm module. The
Go/TinyGo Worker transport requires a separately supplied converter module.

## Region rendering

```js
const bandsDrawn = await render_bdf_continuous_region_async(host, bytes, x, y, width, height, scale);
// For split BDF: await render_bdf_continuous_region_split_async(host, manifest, loadPart, x, y, width, height, scale);
// For encrypted BDF: await render_bdf_continuous_region_encrypted_async(host, bytes, credential, x, y, width, height, scale);
// For encrypted split BDF: await render_bdf_continuous_region_encrypted_split_async(host, manifest, loadPart, credential, x, y, width, height, scale);
```

The region uses page-body coordinates, draws body and annotation layers, and
returns the count of intersecting page bodies. Gaps and areas outside the
bodies are transparent. The asynchronous split renderer loads only intersecting
pages, including when the document is encrypted.

To draw a single sheet region instead of a scrolling view, use the single or
split viewport entry point. Coordinates and dimensions are document units;
`scale` is device pixels per unit. The returned number is the count of visible
tiles drawn.

```js
const tilesDrawn = await render_bdf_sheet_region_async(host, bytes, x, y, width, height, scale);
// For split BDF: await render_bdf_sheet_region_split_async(host, manifest, loadPart, x, y, width, height, scale);
```


## Split and encrypted document loaders

For a split document, supply the UTF-8 manifest bytes and a loader that
returns each stored part as a `Uint8Array`. The loader receives the validated
part hash and the maximum stored size from the manifest. It must enforce this
limit while reading or downloading, before buffering the entire response. The
library verifies the returned size and decodes the part. Only parts referenced
by the selected view are requested, at most once each.

```js
const manifest = new Uint8Array(await (await fetch('/split/manifest.json')).arrayBuffer());
const loadPart = async (hash, limit) => {
  const response = await fetch(`/split/parts/${hash}`);
  if (!response.ok || !response.body) throw new Error('part request failed');
  const reader = response.body.getReader();
  const chunks = [];
  let size = 0;
  try {
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      size += value.length;
      if (size > limit) throw new Error('part exceeds declared size');
      chunks.push(value);
    }
  } finally { await reader.cancel(); }
  const bytes = new Uint8Array(size);
  let offset = 0;
  for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.length; }
  return bytes;
};
const pages = await mount_bdf_split_async(host, manifest, loadPart, 'single');
```


Encrypted single-file documents can be mounted in a secure browser context
using a password or a Web Crypto P-256 `CryptoKeyPair`:

```js
await mount_bdf_encrypted_async(host, bytes, password, 'single');
// Alternatively: await mount_bdf_encrypted_async(host, bytes, keyPair, 'single');
```

For split documents, use the same bounded part loader described above:

```js
await mount_bdf_encrypted_split_async(host, manifest, loadPart, password, 'single');
```

The browser derives the wrapping key with PBKDF2 or ECDH/HKDF and opens the
content key and authenticated parts with Web Crypto. Wrong credentials,
invalid key slots, and altered ciphertext cause the promise to reject. The
password is normalized using NFKC. These entry points require Web Crypto, which
browsers expose in secure contexts such as HTTPS and localhost.


## Interactive text, selection and search

Selectable text and safe links are available through the interactive variants (import these functions from the same compiled module):

```js
await mount_bdf_interactive_async(host, bytes, 'single');
// mount_bdf_interactive_split_async(host, manifest, loadPart, layout)
// mount_bdf_interactive_encrypted_async(host, bytes, passwordOrKeyPair, layout)
// mount_bdf_interactive_encrypted_split_async(host, manifest, loadPart, passwordOrKeyPair, layout)
const selectedText = bdf_selection_text(host);
const selectedCells = await bdf_selection_cells_async(host); // absent unless the selection spans cells
// selectedCells, when present, has text (TSV) and html properties.
const found = await bdf_find_async(host, 'example', 0); // { query, index, total, more, detail, rects }
bdf_open_find(host); // show the search field
bdf_clear_find(host); // clear highlights and close the field
unmount_bdf(host);
```

For top-baseline text in a single-layer page with a simple root drawing object
and an explicit font, the main-thread interactive page mount uses Canvas font
metrics to position selection and search rectangles. Multiple-layer pages,
objects containing child objects, groups, masks, figures, or transforms, and
runs with alternative text or no font retain their previous positioning.
Middle, bottom, hanging, and ideographic baselines also retain previous
positioning. Worker-backed viewers and sheet views retain
their previous positioning. These cases, Worker font handling, and figure
accessibility bounds need further work. If the browser does not provide usable
font metrics, positioning falls back to the previous behavior.

The text layer includes headings, lists, tables, figures, language attributes,
and links restricted to HTTP, HTTPS, mailto and BDF internal fragments. Copy
and cut serialize selected text using the document's run separators. A selection
spanning cells of the same table expands to include intersecting merged cells;
copy and cut provide both TSV and an HTML table. A selection within a single
cell stays a text selection. Oversized cell ranges fall back to text for copy
and cut; the cell-selection APIs reject them. Sheet selections expand across
merged cells and omit hidden rows and columns. To avoid incomplete copies, a
selection may load the text of unvisited tiles. `bdf_selection_cells_async`
waits for this data; `bdf_selection_cells` throws while it is still loading.
Copying during that interval uses the browser's asynchronous ClipboardItem
API; if it is unavailable, a `clipboarderror` event asks the user to copy
again after loading.
Page selections in the Worker-backed viewer (`bdf_create_viewer`) keep the
text of their pages when the selection is scrolled out of the lazily
rendered region, and a copy spanning pages whose text is not yet loaded is
refused with a `clipboarderror` host event instead of silently copying only
part of the selection; the viewer prepares the missing pages' text in the
background and reports `clipboardready` when the selection is complete, so a
later copy succeeds. Selections spanning more than 4096 pages are refused,
and a page whose text cannot be loaded is retried by the next copy or cut;
when it still fails, the copy is refused again with `clipboarderror`. If a
page in the selection is replaced during streaming conversion, the selection
is cleared to avoid copying stale text; select the updated text again.
The search field handles Command/Ctrl+F, Command/Ctrl+G, F3, Enter,
Shift+Enter, and Escape while the host has focus. It waits for IME composition
to finish before searching and marks matches using the loaded font metrics.
`bdf_find_async` accepts step `0` for the current match, `1` for next, and `-1` for
previous; the result's index is zero-based and `more` indicates a 1,000-hit
limit. An interactive split page mount attempts to prefetch its stored text index;
if that fails, rendering remains available and search reports the error. Sheet
search loads a stored index on demand, or rebuilds one from tile text when it
is absent; it loads fonts only for hits being located. The synchronous
`bdf_find` API remains available for fixed/flow views.
Embedded fonts remain loaded until the host is unmounted, remounted, or removed
from the document. The viewer exposes `setView(id)` to switch views; the host
owns the view tabs.

## Progressive previews

### PowerPoint preview

PowerPoint preview requests execute serially inside the native Worker. A request for a later
slide or an early `finish` converts the remaining prefix synchronously. A queued `close`
takes effect at the next request boundary. When another file is selected, the site aborts
the obsolete preview immediately and the Viewer discards its in-flight reply. Only the
current document publishes completion and enables its finished BDF download.

### DocuWorks preview

Native Workers advertise `progressiveXdw` for XDW documents and XBD binders.
With `open(data, {progressivePreview: true})`, a nonempty fixed page view
returns a provisional outline with page sizes and a stream. Opening expands
the shared properties block. Each page's drawings, pictures, annotations and
text index runs are decoded only when rendering through that page. Binder
pages retain record order across child documents. A later page request or
early finish may synchronously render the remaining prefix before the Worker
can process a queued close. Finish returns the canonical BDF, summary and warnings.

Default open returns the completed BDF with `pages: 0` and no stream.
Explicit page selections and alternate views keep that behavior, including
the historical handling of XDW page selections. For Chromium regression tests
set `BDF_XDW_REFERENCE_WORKER` to the release native Worker from
`caad48cc10aef77bab9bb8ba2e9d9d88d08c8cae`.

### Excel worksheet preview

A native Worker advertises `progressiveXlsx`. The Viewer explicitly accepts sheet
responses on each supported open, including when a workbook has a PDF filename.
Direct clients that implement this protocol pass both options:

```js
const opened = await converter.open(bytes, {
  progressivePreview: true,
  acceptedPreviewKinds: ["sheetViews"],
});
```

A `previewKind: "sheetViews"` response contains the provisional outline, the stream
ID and the number of selected worksheet/chart views in workbook order. Each
`page(stream, index)` returns a standalone BDF for one view. A later index
processes its predecessors synchronously. Finish produces the complete canonical
document, summary and ordered warnings. Close releases the stream after an
in-flight synchronous request returns. The Viewer waits for the first visible
worksheet canvas before requesting the next sheet, and enables search, clipboard
and download on completion. The current canvas must have a positive-area
intersection after ancestor clipping. Pointer event handling is independent of
this measurement. If clipping prevents confirmation, the Viewer waits for exposure,
document replacement or destruction. Browsers without intersection measurement
report a preview error before requesting the next sheet.

This initial implementation supports the default sheet view of canonical XLSX
packages with multiple selected sheets, starting with a worksheet. Hidden sheets
follow the existing hidden option. Worksheets may have external HTTP(S) hyperlinks with simple DNS hostnames and
one internal legacy comments part with an optional companion VML part. Comment
and VML targets must have canonical names, matching content types and a single
owner. The converter reads the comments when rendering the owning sheet and
uses the existing cell corner markers. It does not render the VML itself. The
qualification pass reads package metadata and sheet relationship files before
opening sheet content. Unsupported packages, explicit page/view selections,
single-sheet workbooks, drawings, threaded comments, print and both views use the batch
response (`pages: 0`, no stream). Default open and convert retain their batch
contracts. For the Chromium compatibility test, set `BDF_XLSX_REFERENCE_SITE`
to a release site build from `71f8098e4645a30977fef98606ad09d2e7d1844b`
and `BDF_XLSX_NOTES_REFERENCE_SITE` to a release site build from
`5731bad05333d028284d0f83b85c8082cc251d6d`.

### Word page preview

With **Word をページ表示で開く** unchecked, the site can show physical pages
as they finish and offer the Scroll view when conversion completes. It
checks ZIP content with the native converter and negotiates support with
the Viewer and render Worker. The provisional manifest has one view,
`pages`. The completed BDF contains `pages` followed by `scroll` in the
usual order. Selecting the checkbox requests a pages-only document.

For a pages-only preview, a
native Worker advertising `progressiveDocx` accepts the Word-specific
`docxPreview: { view: "pages" }` after detecting DOCX content. An API
consumer implementing page replacement opts into the outline with
`progressivePreview: true` and `acceptedPreviewKinds: ["docxPages"]`.
A `provisional: true`, `previewKind: "docxPages"` response owns a stream.
Read zero-based pages, call `finish` for the canonical BDF, summary and
warnings, and close abandoned streams. For both views, the native Worker
advertises `progressiveDocxBoth`. Use `docxPreview: { view: "both" }`,
`progressivePreview: true` and accept `docxBoth` in the same open request.
Only the final BDF contains the Scroll strips and their search index. The Viewer waits for the first canvas
to paint and intersect the viewport before requesting the next page.
With the default Word selection, the site keeps the previous BDF and Markdown
downloads until it adopts a provisional outline or a complete replacement.
A complete fallback is adopted once. Ordinary Word filenames keep their batch
notification behavior. Names already handled by preview (such as PDF aliases)
retain their existing completion event.

The page preview supports explicit paragraph breaks in simple packages and
natural wrapping in single-section, single-column horizontal text. Ordinary
styles, theme fonts, paragraph spacing, indentation and keep/widow settings
can participate in natural pagination. Opening measures line heights and
source ranges. A page request positions only the characters on that page,
including a paragraph continued from the previous page. Finish writes the
complete page view in document order. A page range keeps the matching
physical pages in document order, with repeated page numbers collapsed.
Preview requests address the selected pages by zero-based index. In the
two-view result the Scroll view includes the whole document. Tables, fields,
headers, notes and supplied fonts use the existing converter, as do ranges
that select zero pages. Default conversion
retains both views. With an older Worker the
explicit selection privately opens the input once, closes an intermediate
Word stream, and converts confirmed Word content in page mode.

Set `BDF_DOCX_REFERENCE_SITE` to a release site built from #253
(`ad1d72ecdce1401b6a6e31541f7a1031008e54f8`) for the Chromium test.

For natural paragraph pagination also set `BDF_DOCX_NATURAL_REFERENCE_SITE` to a release site built from #254 (
`537d38cd7028d3821aebf62a6c24840a31d5c6f6`).

The default two-view browser test uses `BDF_DOCX_BOTH_REFERENCE_SITE` from #255
(`8b9e6ea91cc4ad50ca9df1d3a97f89cb3089d660`).

## PNG thumbnails

Render a single-file BDF in a dedicated worker. The default sizes are 96, 160,
256 and 480 pixels, in that order. Each entry contains `size`, `width`,
`height`, the resolved `mode` and a PNG `Blob`.

```js
const thumbnails = await bdf_make_thumbnails(bdfBytes, renderWorkerUrl, {
  sizes: [96, 160, 256, 480],
  mode: "auto",
});
```

Import `bdf_make_thumbnails` from the browser bundle and pass the URL of the
matching `render_worker.js`. Use `view` to select a view by ID. `crop` draws
a top-left square, and `fit` fits the first page to the requested longer side.
Continuous views start at the top and sheets start at A1. For sheets,
`sheetDpi` sets the sampled area and defaults to 72. Automatic mode uses the
source in the BDF metadata, with the optional `source` string as fallback.
The input bytes remain available after the call. Browser canvas output can
vary with the available fonts. On non-browser targets, `thumbnail.plan`
and `thumbnail.make_png` provide the layout and PNG encoding for a host rasterizer.
