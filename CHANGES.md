# Changes

## Unreleased

### Added

- Add `bdf_form_fill_xlsx_print(template, data, strict)` to `bdf.mbt/forms`.
  Raw XLSX and XLSX-backed BDFT can now be filled into fixed print pages
  for PDF export. The existing form API still returns interactive sheets.
  XLSX Fit To scaling ignores manual breaks, as in Excel.

- Ship the conversion and export bridges as `bdf.mbt/export.js` and
  `bdf.mbt/wasm-gc.wasm` so npm consumers can run them without MoonBit.

- Extend `compat/formula` (`formula_extended_fixture`, `readback.go`,
  `viewer-test.mjs`) to verify fractions, indexed radicals, display `\sum`
  limits, `\int` side scripts, stretchy `\left(\frac{x}{y}\right)`
  delimiters, unary `-`/Greek/relational layout, and 2× scaling against pinned
  upstream Go 1.27.0 (`shibukawa/bdf` `a5e4d7a6`) `imagebdf` readback and
  Playwright Chromium Viewer, and close
  [Formula layout parity](issues/done/20261122-image-formula-layout.md).

- Complete pinned upstream Go 1.27 (`shibukawa/bdf` `a5e4d7a6`) oracle
  verification for `image/svg` across `js`, `wasm-gc`, and `native`
  (`compat/svg/compare_upstream.py`, `compare_tree_upstream.py` including
  `xml-decl-utf8`, and `compare_css_upstream.py`), align `image/svg/README.md`
  with upstream's actual `xmlro`/`xmltree` reader configuration, and close
  [SVG reader parity](issues/done/20261122-image-svg-parity.md).

- Extend `sign/document` and `sign/cms` with split BDF (`signatures.json`,
  `verify_split_signatures`, `append_split_signature`), lossless
  single-to/from-split DER transfer (`extract_signatures`,
  `frame_single_signatures`, `decode_split_signatures`,
  `encode_split_signatures`), encrypted BDF (`flags == 1` single and split)
  signing/verification over stored bytes without decryption keys, and direct
  bidirectional interoperability verification against pinned upstream Go
  `shibukawa/bdf` fixtures (`demo.bdf`, `demo-encrypted.bdf`, `demo-split`, and
  password/ECDH sealed BDFs).
  [BDF signatures](issues/done/20261109-sign.md)

- Extend `sign/cms` with RFC 3161 / RFC 5816 Time Stamp Authority (TSA)
  request building, response/token verification (`VerifiedTimestamp`,
  `build_timestamp_request`, `build_signature_timestamp_request`,
  `extract_timestamp_token`, `verify_timestamp_token`,
  `verify_timestamp_response`, `attach_signature_timestamp`,
  `verify_signature_timestamp`, `expected_hash_alg_oid` / `request_der`
  binding, `TSTInfo.tsa` subject/SAN matching, sub-second `genTime` bounds, and
  RFC 3161 §3.3 historical verification at `genTime`), and integrated CMS
  `id-aa-signatureTimeStampToken` verification on `verify_attached_with_ca`,
  `verify_p256_attached_with_ca`, `cms_ca_verifier`, and `p256_ca_verifier`.
  [BDF signatures](issues/done/20261109-sign.md)

- Extend `crypto` (`sha1_bytes`) and `sign/cms` with RFC 6960 OCSP
  revocation verification (`ocsp_responses_der`, CMS v5
  `[1] OtherRevocationInfoFormat` for `id-ri-ocsp-response` and
  `id-pkix-ocsp-basic`, `require_ocsp`, `require_revocation`,
  `max_ocsp_age_seconds`, mandatory `now_unix_seconds` under strict revocation
  flags, direct CA and delegated `id-kp-OCSPSigning` responders with
  `id-pkix-ocsp-nocheck` or CRL fallback, and `oid_eku_ocsp_signing`).
  [BDF signatures](issues/done/20261109-sign.md)

- Extend `crypto` and `sign/cms` with RSASSA-PKCS1-v1_5 SHA-256 (2048–4096
  bit) and Ed25519 / SHA-512 primitives, PKCS#1 / PKCS#8 / SEC1 / raw private
  key support, mixed-algorithm X.509 and CRL verification, and generic attached
  CMS APIs (`parse_x509_certificate`, `sign_attached`, `verify_attached`,
  `verify_attached_with_ca`, `cms_signer`, `cms_verifier`, `cms_ca_verifier`).
  [BDF signatures](issues/done/20261109-sign.md)

- Extend `sign/cms` with X.509 v1/v2 CRL revocation checking (`crls_der`,
  embedded `SignedData.crls`, `require_crl`, `KeyUsage.cRLSign`, and
  `CertificateRevoked`) and `ExtendedKeyUsage` policy enforcement
  (`required_eku_oids` with public `oid_eku_*` constants) on
  `verify_p256_attached_with_ca` / `p256_ca_verifier`.
  [BDF signatures](issues/done/20261109-sign.md)

- Extend `sign/cms` with attached chain embedding
  (`sign_p256_attached_with_chain` / `p256_chain_signer`) and bounded X.509
  P-256 CA path verification (`verify_p256_attached_with_ca` /
  `p256_ca_verifier`), enforcing `BasicConstraints` (`cA` and
  `pathLenConstraint`), `KeyUsage` (`digitalSignature` / `contentCommitment` /
  `keyCertSign`), critical extension rejection, and UTC validity window checks.
  [BDF signatures](issues/done/20261109-sign.md)

- Extend `image/formula` with quadratic/cubic Bezier glyph outlines,
  `font_glyph_provider` / `layout_object_with_font` for parsed TrueType and
  CFF `@sfnt.Font` faces, binary `-` / `=` / `<` / `>`, unary `-`,
  parenthesized/bracketed groups and stretchy `\left`..`\right` delimiters,
  `\frac{num}{den}`, indexed/nested `\sqrt`, large operators (`\sum`, `\prod`,
  `\int`), Greek/relational TeX commands, and optional path-only formula object
  embedding for fenced ```` ```math ```` blocks in `convert/markdown`
  (`formula_font` / `formula_glyph`) with automatic linear-text fallback.
  [Formula layout parity](issues/done/20261122-image-formula-layout.md)

- PDFMe barcode fields can opt into checksum-free MSI with
  `format: "msi-standard"`. This draws standard patterns for 8 and 9
  and reserves white space on both sides. The existing `msi` format is unchanged.
  [PDFMe barcode parity](issues/open/20261109-image-barcode-rowenc.md)

- Preserve simple single-page tables with explicit column headers when
  importing tagged PDFs. Markdown export can retain these tables; the
  PDF preview's drawing and saved search index are unchanged.
  [Tagged PDF structure](issues/open/20261109-parity-pdf-structure.md)

- Preserve simple Word tables that fit on one physical page, including
  header cells and merged-cell ranges. Markdown export can retain the table
  when it uses the pages view. Scroll views and page drawing are unchanged.
  [Document structure parity](issues/open/20261109-parity-mark-emission.md)

- Add and verify attached CMS signatures on supported single-file BDF
  documents through a caller-supplied CMS provider. The library does not
  bundle a signing backend or decide certificate trust.
  [BDF signatures](issues/done/20261109-sign.md)

- PDF export includes SVG images made from supported solid rectangles and
  circles. Images with unsupported SVG features still use the previous
  fallback.
  [PDF export parity](issues/open/20261109-vector-pdfbdf.md)

- PDF export preserves supported opaque repeating PNG fills on rectangles,
  including PowerPoint's opaque pct5 dot pattern. Transparent and one-axis
  patterns keep the previous fallback.
  [PDF export parity](issues/open/20261109-vector-pdfbdf.md)

- PDF export preserves opaque conic gradients on supported rectangles and
  paths instead of replacing them with a solid color. Transparent stops,
  stroked paths, and text still use the previous fallback.
  [PDF export parity](issues/open/20261109-vector-pdfbdf.md)

- Word previews honor page ranges during progressive conversion. The selected
  pages appear in document order, and the completed Scroll view covers the
  whole document when requested.
  [Word progressive preview](issues/open/20261120-docx-progressive-preview.md)

- Generate four PNG thumbnails directly from BDF with the browser render
  worker. MoonBit hosts can use the same thumbnail layout with their own
  rasterizer and seal page segments through their platform crypto provider.
  [Thumbnails and segments](issues/done/20261109-thumbnail-segment.md)

- PowerPoint previews show the first slide while the remaining slides are
  converting. The completed document supports search, copy, and BDF download.
  [PowerPoint progressive preview](issues/done/20261120-pptx-progressive-preview.md)

- BDF-to-Markdown export can attach CSV files for related tables in
  `tables: "files"` mode. The default inline mode shows the first 100
  rows and includes a CSV attachment when more rows are available.

### Fixed

- Preserve column widths in XLSX previews that use 11 pt MS PGothic when no
  font file is supplied, and honor vertical clipping for worksheet shape text
  so overflow does not cover cell borders.

- Place pdfme fields at their top-left coordinates on both blank and PDF-backed
  pages. [Placement regression](issues/open/20261130-pdfme-top-left-pdf-export.md)

- Fix blank Japanese PDF exports in MuPDF when embedding a CID-keyed
  OpenType/CFF font such as Noto Sans CJK JP. Use the embedded CFF's CIDs
  consistently for glyph selection, widths, and Unicode extraction, and warn
  when the CFF mapping cannot be embedded.

- Show legacy XLSX form checkboxes beside their captions and preserve their
  saved state. [Form checkboxes](issues/open/20261126-xlsx-form-checkboxes.md)

- Match the upstream XLSX hairline border width and dot spacing.

- Preserve XLSX shape text fonts, frame insets, alignment, and wrapping.

- Render dense raster tiling patterns as a single repeating paint so small
  hatches can cover large PDF shapes without expanding into thousands of draws.

- Preserve character widths and table-column spacing in EMF text runs
  that contain arrows, including DocuWorks table headings.
  [EMF arrows and character advances](issues/open/20261126-emf-arrow-text-width.md)

- Draw parentheses in the correct orientation in vertical EMF text and keep
  DOCX text highlights within their own runs.
  [Vertical parentheses](issues/open/20261126-emf-vertical-parentheses.md)
  [DOCX run highlighting](issues/open/20261126-docx-run-highlight.md)

- Keep positioned EMF text searchable in exported PDFs without painting or
  extracting a second copy of the logical text.
  [Positioned PDF text](issues/open/20261126-pdf-positioned-text.md)

- Restore externally referenced and RLE4-compressed image strips in DocuWorks
  previews. Honor per-character EMF positioning while retaining text search.

- Preserve labels on transparent worksheet shapes in XLSX previews.
  [Worksheet shape labels](issues/open/20261125-xlsx-transparent-shape-labels.md)

- Inherit vertical text alignment for PPTX placeholders and keep it when the
  text box allows overflow. Use the break's text style for empty lines.
  [Placeholder text alignment](issues/open/20261125-pptx-inherited-overflow-anchor.md)

- Preserve text and shapes after a metafile resets its clipping region,
  including EMF graphics embedded in PowerPoint slides.
  [EMF clip reset](issues/open/20261125-emf-reset-clip-region.md)

- Open XLSX worksheets with compatibility-wrapped form controls and drawings
  on fractional-height rows. Render worksheet line shapes at their cell anchors.
  [Worksheet controls and drawings](issues/open/20261125-xlsx-worksheet-controls-and-drawings.md)

- Simple inline PNG pictures in Word page previews align their bottom edge with
  the surrounding text baseline. Scroll previews are unchanged.

- BDF-to-Markdown preserves deeper nested lists, superscripts and subscripts,
  and escapes link destinations inside nested quotations.
  [Text structure and links](issues/done/20261121-markdown-export-text-structure.md)

- BDF-to-Markdown keeps Dublin Core dates, numeric-looking identifiers, and
  YAML keywords as strings in exported front matter.
  [Markdown export](issues/done/20261109-text-markdownbdf.md)

- BDF-to-Markdown now exports a picture with proven figure ownership in a
  supported single-tile sheet. The first selected view to emit a shared image
  determines attachment registration order and ownership of a colliding short
  file name.
  [Markdown export](issues/done/20261109-text-markdownbdf.md)

- BDF-to-Markdown retains explicit figure descriptions in pages where other
  direct images are drawn outside those figures.
  [Markdown export](issues/done/20261109-text-markdownbdf.md)

- BDF-to-Markdown retains the original figure description above supported
  inline related-data tables in sheets.
  [Markdown export](issues/done/20261109-text-markdownbdf.md)

- BDF-to-Markdown retains the explicit alternative text of supported
  image-free figures in single-tile sheets.
  [Markdown export](issues/done/20261109-text-markdownbdf.md)

- BDF-to-Markdown keeps a standalone image before its following paragraph
  when the original drawing commands identify that block boundary.
  [Markdown export](issues/done/20261109-text-markdownbdf.md)

- BDF-to-Markdown retains verified bold speaker labels before a standalone
  period in supported ordinary paragraphs.
  [Markdown export](issues/done/20261109-text-markdownbdf.md)

- BDF-to-Markdown preserves embedded-font bold across supported standalone
  spaces in ordinary paragraphs without duplicating the source spaces.
  [Markdown export](issues/done/20261109-text-markdownbdf.md)

- BDF-to-Markdown retains explicit alternative text for supported figures
  without images, including reference numbers and URLs in forms.
  [Markdown export](issues/done/20261109-text-markdownbdf.md)

- BDF-to-Markdown retains extracted paragraphs and links inside supported
  text-only figures, including transparent text already present in extraction.
  [Markdown export](issues/done/20261109-text-markdownbdf.md)

- BDF-to-Markdown keeps explicit line feeds in supported ordinary replacement
  text for formulas and other outlined content.
  [Markdown export](issues/done/20261109-text-markdownbdf.md)

- BDF-to-Markdown preserves bold text in supported ordinary paragraphs when
  the weight is declared by the embedded font.
  [Markdown export](issues/done/20261109-text-markdownbdf.md)

- BDF-to-Markdown includes inline related chart tables at the positions of
  their figures on supported single-tile sheets.
  [Markdown export](issues/done/20261109-text-markdownbdf.md)

- BDF-to-Markdown keeps an isolated bullet list tight when each item has just
  one paragraph.
  [Markdown export](issues/done/20261109-text-markdownbdf.md)

- Unrotated XLSX shrink-to-fit cells with rich text use the supplied font to
  measure each run, keeping text that previously overflowed visible within
  the cell. [XLSX font metrics](issues/open/20261112-xlsx-font-metrics.md)

- Related DATA CSV attachments preserve all bytes of unannotated binary values
  that previously used abbreviated hexadecimal. The inline preview keeps its
  bounded display. [Markdown export](issues/done/20261109-text-markdownbdf.md)

- BDF を PDF に出力するとき、円グラフの扇形や回転した楕円弧を正しい角度と向きで描画するよう修正した。塗り、線、クリップで既存パスとの接続を保持する。[PDF 出力の差分](issues/open/20261109-vector-pdfbdf.md)

- BDF-to-Markdown keeps carriage returns inside related table preview cells.
  CSV attachments preserve the original values.

- BDF-to-Markdown keeps nonbreaking spaces between words when prose crosses
  an emphasis or link boundary.

- BDF-to-Markdown preserves link destinations and literal exclamation marks
  in paragraphs inside a single block quote.

- BDF-to-Markdown preserves list link destinations and literal exclamation
  marks in ordinary list text, supported nested lists, and flat lists in a
  single block quote.

- BDF-to-Markdown preserves link destinations, literal exclamation marks, and
  line breaks in positioned table cells and worksheet grids.

- BDF-to-Markdown heading links preserve their destinations and keep a
  preceding literal exclamation mark from turning the link into an image.

- Native BDF bar gradients preserve DrawingML system colors and bounded linear
  RGB colors, including stop opacity.

- Sheet-only XLSX output repeats tiled ChartEx preview images within their
  clips. Print and combined output preserve the existing preview drawing.

- Worksheet views include the declared extent of embedded XLSX charts with
  absolute or one-cell anchors.

- Embedded XLSX ChartEx previews with an empty stretch crop retain the figure
  metadata and image resource in BDF without emitting an image draw command.

- Native BDF bar charts retain linear gradient fills with standard Office
  metadata, including a tile rectangle without geometry attributes or the
  default linear direction.

- Native PPTX and XLSX charts preserve supported linear and radial gradients
  on the chart and plot backgrounds, including a simple solid outline.

- BDF-to-Markdown tables use the marked first column-header row, or an empty
  header when no column header is marked. Empty page cell marks and empty
  figures no longer take the place of populated header cells. Page and sheet
  tables use compact Markdown separators.

- BDF-to-Markdown export preserves explicit tables, cell values, and links in
  sheets without a grid when their text can be carried by the structured output.

- BDF-to-Markdown export restores bold and italic from explicit font attributes
  in prose and link labels. Heading weight continues to be represented by the
  heading itself.

- BDF-to-Markdown export restores explicitly marked blockquotes and their
  nesting, including fenced code marked inside a top-level quote.

- BDF-to-Markdown export reports when a selected page layer exceeds the
  repeated drawing limit instead of returning partial Markdown.

- BDF-to-Markdown export reports excessive object nesting on pages and inline
  sheet tiles as an error instead of returning partial text.

- BDF-to-Markdown export reports missing or unreadable inline sheet tiles as
  errors, even when a text index is present.

- BDF-to-Markdown export reports a missing or unreadable selected page layer
  as an error. The viewer clears its Markdown preview and download link when
  switching documents or when an export fails.

- BDF-to-Markdown export uses level one for a marked heading without a usable
  level. Explicit levels 1 through 6 are preserved.

- Empty BDF-to-Markdown exports now end with one newline. Metadata-only
  exports end immediately after the closing front-matter line.

- BDF-to-Markdown export rejects invalid table modes after checking view
  selection. The empty mode and `inline`, `files`, and `none` remain valid.

- BDF-to-Markdown export restores fenced code blocks from explicit code marks on
  top-level paragraphs, retaining indentation and literal backticks.

- PDF export skips CLEAR_RECT inside groups with a warning instead of painting
  an incorrect white rectangle. Ordinary page clears and Save/Restore behavior
  remain unchanged; this does not implement group compositing or soft masks.

- PPTX first-line height and baseline account for resolved text-bullet ascent
  and descent. Leading break-created empty lines retain the larger of bullet
  and paragraph-end metrics. Image-bullet layout and bullet-style selection
  remain unchanged.

- PDF optional-content membership dictionaries support AnyOn, AllOn, AnyOff,
  and AllOff for registered indirect groups in named marked content and
  annotations. Unsupported members and non-null visibility expressions remain
  visible; full optional-content parity remains incomplete.

- PDF Image and Form XObjects with hidden optional content are skipped
  before image/form decoding and drawing, using the existing OCG and bounded
  OCMD visibility rules. Text flushing and soft-mask setup before XObject dispatch are unchanged.

- BDF-to-Markdown sheet export preserves nonempty cell values at tile boundaries
  when an earlier clipped tile contributed only an incomplete empty placeholder.
  Complete values and the first nonempty value retain their precedence.

- XLSX unwrapped, unrotated numeric formats preserve non-drawing `_` gaps
  and the first `*` fill glyph with ordinary left/right/center alignment,
  including merged cells. Cell copy values remain unchanged. Wrapped,
  rotated, justified/distributed/fill alignment and text-section formats
  remain outside this bounded support.

- PDF export preserves supplementary Unicode characters in Title, Author,
  and link text strings using UTF-16BE surrogate pairs, instead of replacing
  them with U+FFFD. Existing ASCII and BMP serialization stays unchanged.

- PDF import omits link areas and annotation appearances belonging to
  registered indirect optional-content groups disabled by the default layer
  configuration. Existing flags and annotation coordinates are preserved;
  membership dictionaries and visibility expressions remain outside this fix.

- Magnified PostScript Type3 text retains full placement precision instead of
  collapsing small advances. Type3 resource exhaustion uses the public output
  byte `Limit` error, consistent with page-body exhaustion.

- PostScript opaque solid text fills use bounded Type3 fonts to match upstream
  glyph-cache rendering, including multi-page reuse and explicit fallback.
  Stroke and non-solid text keep outline paths; unsupported compositing and
  raster flattening remain outside the supported subset.

- PostScript excludes omitted-only text from written-font counts. Opaque group
  bounds and negative image extents retain pinned Go behavior, with known Canvas
  differences documented and protected by compatibility regressions.


### Added

- PPTX and XLSX share a bounded BDF chart renderer for supported bar, line and
  pie charts. Supported worksheet charts use BDF child objects instead of SVG;
  unsupported features retain their previous format-specific paths.

- Supported PPTX and XLSX bar charts retain linear gradient fills on bars
  and legend keys when rendered as native BDF.

- Native PPTX and XLSX bar charts preserve unordered or coincident gradient
  stops and stop opacity. Single-stop gradients draw as a solid fill.

- Supported PPTX and XLSX bar charts retain radial gradients on bars and
  legend keys when rendered as native BDF.

- PPTX and XLSX now use the shared BDF chart renderer for supported area,
  3D area and doughnut charts. The area and ring geometry follows fixed Go
  behavior, and supported embedded XLSX charts use child BDF objects.

- The shared BDF chart renderer handles numeric and text-category scatter
  plots, fixed-Go plot aliases and supported mixed plots in PPTX and XLSX.
  Radar, bubble and surface plots follow the fixed Go warning behavior.

- Supported PPTX and XLSX charts render wrapped and styled titles as native BDF
  text. The shared renderer follows Go by omitting axis titles and pie leader
  lines while retaining the plots and data labels.

- PPTX and XLSX charts render rotated rich titles as native BDF text when
  the title fits inside the chart and stays clear of the plot and legend.

- XLSX worksheet text indexes now include the visible titles, labels and
  tick text of embedded charts rendered as BDF objects.

- Embedded XLSX ChartEx frames use their supplied preview image. Frames without
  a preview report the upstream warning without adding a blank SVG.

- Supported Han chart titles render as BDF text in PPTX and XLSX, including
  styled runs and wrapping that preserves adjoining text in the worksheet index.

- Embedded XLSX charts with data-table declarations use native BDF when the
  chart can use the shared renderer.

- Worksheet tiles reference embedded XLSX chart objects directly when no
  placement transform or graphics-state wrapper is needed.

- Added `sign/jcs` to produce RFC 8785 canonical UTF-8 JSON from raw JSON
  or MoonBit values. The raw entry point rejects duplicate property names.
  ([issue](issues/done/20261109-sign.md))

- Separate upstream, fresh-process and browser benchmark groups; add generated Office fixtures and native conversion; the macOS power harness fails closed until sample coverage and domains can be proven.

- Added `export/postscript` for bounded opaque BDF pages, paths, gradients,
  images and embedded-font outlines. Unsupported compositing is rejected by
  default; explicitly requested diagnostic omission returns warnings.
  This is not full PostScript parity or raster-flattening support.
- `conformance` exposes a pinned 248-case reference suite, typed observations,
  explicit callback I/O and a safe new-directory Node adapter with readback.
  Current-reader differences remain separate from reference expectations.
  `fixture.demo()` builds a licensed-font slide/flow/sheet demonstration document.

- Shared barcode APIs add validated UPC-E and no-checksum MSI symbols, paths, objects and BARCODE marks. PDFMe reuses only exact legacy module matches; existing incompatible legacy outputs remain unchanged. ([issue](issues/open/20261109-image-barcode-rowenc.md))

- Shared Code 93 supports opt-in full ASCII with distinct BARCODE marks;
  basic Code 93 and PDFMe compatibility behavior are unchanged.

- PDF export decodes bounded noninterlaced 8-bit RGB, Gray, RGBA, GrayAlpha
  and indexed PNG parts, preserving straight alpha with PDF soft masks.
  Unsupported image variants and color metadata emit explicit warnings.

- PDF export draws supported RGB/Gray 8-bit JPEG image parts without
  recompression, with shared XObjects, crop/transform/alpha placement and
  save/restore isolation. Unsupported or malformed images remain explicit
  warnings; unsupported formats do not use a general decoder fallback.

- Shared barcode encoding supports the basic Code 93 alphabet with C/K
  checksums, vector paths/objects and BARCODE mark round trips. PDFMe reuses
  identical module rows while preserving its existing output and long-input
  checksum behavior.

- `encoding/htmlro` adds a UTF-8 Bytes-input document/fragment tree parser
  with opaque read-only nodes, adoption/table/foreign/template handling and
  depth/token limits. Invalid UTF-8 is explicitly rejected; six pinned-upstream
  fixture exclusions remain. The existing HTML converter is unchanged.

- `encoding/htmlro` adds an immutable Bytes-input pull tokenizer with raw,
  script/RCDATA, attribute, declaration and bounded-token handling. Stream I/O and
  converter integration remain out of scope for the tokenizer API.

- `encoding/htmlro` exposes standalone context-sensitive byte values with
  single-pass reference, CRLF and NUL decoding. The HTML converter shares its
  reference-only decoder without changing existing output. The standalone Value API
  remains independent of tree construction.

- Experimental source-only linear-wasm CLI inspects a single BDF with `manifest`
  and versioned `ls` JSON. Input reads are bounded and read-only; an isolated
  matching experimental core bundle is required. No CLI package is published.

### Fixed

- PPTX direct shape fills retain the `pct5` dot pattern (including the missing-preset default) and embedded PNG/JPEG stretch fills clipped to rectangles, rounded rectangles or ellipses. Unsupported direct modes emit omission warnings rather than a solid approximation. ([issue](issues/done/20261118-pptx-pattern-fill.md))

- Markdown source-only line breaks between East Asian characters no longer add
  unwanted spaces, including across emphasis and links. Explicit whitespace,
  and hard-break nodes retain their existing handling. Inline code with trailing
  whitespace before a source newline now keeps a separating space; other
  code-span newline normalization gaps remain. Two-space breaks are scoped to
  unprotected paragraphs; ambiguous link/image destinations keep the legacy
  paragraph join, including other breaks in the same paragraph. List task
  selection uses the first emitted paragraph consistently across nested lists
  and HTML. Full Markdown parity remains open.

- Metafile conversion corrects stock pen null/cosmetic flags and renders
  supported bitmap-less BITBLT/STRETCHBLT raster operations as fill-only paths,
  without spurious outlines. Unsupported bitmap-less operations warn.

- DOCX page-view CJK-containing text-only justification and distributed alignment use
  letter spacing instead of stretching glyph runs, including single/final
  distributed lines. Positional gaps after Latin words do not widen the word.
  Shared Canvas advance correction remains unchanged. Vertical sections, scaled/source-spaced/shadowed text, object/field
  lines, complex character clusters and scroll-view justification retain their
  existing behavior. PDF export now honors tracking for ordinary text, with
  reset/save-restore isolation; fixed-cell form layout is unchanged.

- DXF TEXT resolves STYLE font families and cap-height-based size/anchors locally,
  without changing shared font metrics. Model backgrounds and ACI palettes now
  follow the fixed reference; POINT uses PDMODE/PDSIZE strokes, including isolated
  point fitting. Unknown font names retain their explicit decoration flags.
  Full MTEXT formatting, SHX outlines and general CAD fidelity remain separate.
  See [DXF appearance](issues/done/20261118-dxf-appearance-parity.md).

- DXF polyface meshes now draw edges from signed face indices instead of
  connecting face-record coordinates to the origin. Triangles, quads and hidden
  edges preserve their topology; invalid indices and nonfinite vertices are skipped.
  Ordinary polylines and separate DXF appearance gaps are unchanged.
  ([issue](issues/done/20261118-dxf-polyface-indexed-geometry.md))

- ASCII DXF string tags now remove the CRLF line terminator without trimming
  meaningful spaces, and decode single-pass `\U+XXXX` / `\u+XXXX` Unicode escapes.
  Malformed escapes remain literal; isolated surrogate escapes become U+FFFD.
  Legacy multibyte interchange escapes and binary DXF decoding are unchanged.
  ([issue](issues/done/20261118-dxf-string-tag-decoding.md))

- PPTX percentage paragraph spacing uses the first line for spacing before and
  the last line for spacing after, avoiding oversized gaps with mixed text sizes.

- DOCX text honors horizontal run scaling when wrapping, aligning tabs and
  drawing pages/scroll, without merging runs that have different scales.

- PPTX centered and bottom-aligned text ignores paragraph spacing outside the
  text body, while preserving spacing between paragraphs.

- DOCX scroll text shares a line baseline across mixed sizes and retains distinct
  run positions, so superscript, subscript and explicit shifts are rendered.

- PPTX trailing explicit breaks reserve empty-line height, correcting vertical
  alignment and following-paragraph placement while preserving break structure.

- DOCX page-view superscript and subscript baseline offsets match upstream,
  retaining reduced text size and explicit position adjustments.

- PPTX explicit line breaks preserve paragraph or title-heading boundaries
  instead of being reported as automatic wrapping; slide drawing is unchanged.

- DOCX right, center and decimal tabs account for run letter spacing; decimal
  tabs stop at the decimal character in character-based text runs.

- PPTX title and centered-title placeholders mark every paragraph as a heading,
  including bulleted title paragraphs, without changing their drawing.

- DOCX fallback layout treats nonbreaking spaces like ordinary spaces and gives
  zero-width space and zero-width no-break space zero advance without removing text.

- PPTX tables expose table and cell structure, including header roles and
  merged-cell ranges, without changing the table drawing.

- Markdown places supported standalone root figures between their surrounding
  text blocks using exact command provenance. Mixed/nested figures and layers
  containing ActualText retain the previous image-at-end fallback.

- DOCX ASCII justified paragraphs expand inter-word gaps instead of stretching
  whole text runs, excluding trailing spaces and respecting the last tab stop.

- DOCX conversion preserves word separation when a space falls just beyond a
  line boundary, instead of joining the surrounding words on the next line.

- PPTX text emits list and list-item structure for bullets and numbering,
  including nested levels, without changing their visual layout.

- PDF conversion respects font embedding permissions: restricted and bitmap-only
  fonts use system fallback, while permitted no-subsetting fonts retain every
  glyph. Repeated uses do not repeat the permission warnings.

- Markdown image alternative text stays with its containing figure, including
  nested figures and reused objects, instead of shifting onto unrelated images.
  Empty alternatives retain the existing `image` fallback.

- PDF text extraction honors inline and named ActualText replacements across
  horizontal and vertical text runs, including nested and empty replacements,
  without changing the displayed glyphs. Nested optional-content markers no
  longer reveal hidden content prematurely.

- XLSX sheet selection honors page ranges and hidden-sheet options, preserving
  requested order across worksheets and chart sheets.

- PDF JPEG 2000 decoding uses the upstream 9/7 wavelet scaling and float32
  rounding boundaries, correcting one-level RGB pixel differences in lossy images.

- HTML conversion recognizes the full named character-reference table with
  text/attribute-specific semicolon omission. Image alternative text preserves
  case and reference context. Named nonbreaking spaces now retain U+00A0 instead
  of being replaced with ASCII spaces.

- HTML conversion decodes decimal and hexadecimal numeric character references,
  including optional semicolons and HTML Unicode replacement rules, without
  recursively decoding escaped references.

- PDF export writes embedded CFF and TrueType descendant font subtypes as PDF names, preventing strict readers from misidentifying the embedded font.

- HTML conversion decodes supported character references exactly once in text,
  titles and image alternative text, preserving escaped references as literal text.
- DOCX footnotes and endnotes now render numbered paragraphs with their list-level
  font, size, weight and color in both page and scroll views, including table
  cells. Notes retain their separate kind/ID and list counters follow first
  reference order together with the document body. Formatted note heights are
  reserved before short referring paragraphs are drawn.
- DOCX run colors already stored as RGBA are no longer shifted a second time
  during rendering, preserving the requested label and body colors.

### Added

- XLSX conversion supports `views=print` and `views=both`, with print areas,
  repeated titles, page breaks, paper settings, scale/fit, headers, footers and
  row/column headings. The default sheet view remains unchanged.

- HTML conversion selects article content in `extract="auto"` mode, with
  `article` to request extraction and `none` to retain the complete document.
  Short or uncertain documents fall back to the original content. The shared
  `reader_document` API continues to retain full chapters for existing callers.
  This is conservative article selection, not full HTML5/Readability parity.

- `render.extract_text_with_baselines` returns legacy text content and a
  parallel array marking the currently supported top-baseline runs.
- `segment.plan` validates requested and previously held page ranges and
  selects the aligned segment range. `segment.write_unsealed` builds the
  corresponding unencrypted segment and omits already held dependencies.
  The JS `encrypt_bdf_segment_ecdh` entry point seals segments for a P-256
  public key using Web Crypto; callers must authorize access.

- PDF export writes opaque axial and radial gradient fills, including text,
  as PDF shading patterns when their stops include both endpoints and remain
  distinct at PDF numeric precision.
  Other gradient fills still fall back to a solid color with a warning.

- PDF export also uses those gradients for stroked paths and rectangles;
  unsupported gradient strokes fall back to a solid color with a warning.

- `image/rowenc` streams RGBA, grayscale and bilevel rows to PNG or an
  uncompressed TIFF sink without retaining the entire image. PNG supports
  compression levels 1–9 and converts premultiplied RGBA to straight alpha.

- BARCODE marks for the implemented linear formats can be parsed and their
  modules and drawing options recreated.

- Barcode symbols can emit a BDF BARCODE mark and draw the marked bars into
  an existing object, retaining the selected readable-text option.

- Code 128 and GS1-128 barcodes support ASCII, automatic code-set switching,
  check characters and GS1 group separators in `image/barcode`.

- The barcode encoder now supports ITF, ITF-14 and NW-7 (Codabar), including
  ITF-14 check digits and BDF vector output.
- The barcode encoder supports EAN-13, EAN-8 and UPC-A with GTIN check digits
  and font-independent outlines for readable digits. `no_text=true` draws bars
  alone.

- PPTX shape and picture click links to slides now use the selected output
  page numbers, including next, previous, first and last slide actions.
  Links to hidden, excluded or unresolved slides are omitted.

- A Code 39 barcode encoder in `image/barcode` generates module grids and
  scalable BDF path and object drawings. PDFMe uses the shared encoder for
  compatible Code 39, Code 128, GS1-128 and EAN/UPC inputs while retaining
  its prior input and drawing behavior.

- Multipage text selection and copy for page views in the `Viewer`
  (`bdf_create_viewer`): a selection now keeps its pages' text when scrolled
  out of the lazily rendered region, and copying while a selected page's
  text is still loading is refused with a `clipboarderror` host event
  instead of silently copying partial text; the missing pages are prepared
  in the background and a later copy succeeds with the complete ordered
  text once the host reports `clipboardready`. A page that fails to load is
  retried by the next copy or cut, and selections spanning more than 4096
  pages are refused. If streaming conversion replaces a selected page, the
  selection is cleared and must be made again after the page updates.
- A sheet clipboard extension to the rendering Worker client
  (`bdf_render_worker_client`): `sheetClipboard(view, range)` copies an
  inclusive rectangular cell range `{ row0, col0, row1, col1 }` as
  `{ text, html }` (TSV and an HTML table) with hidden rows and columns
  skipped, merged cells clipped by `cell_clipboard`, and scope marks
  preserved as `th` cells. Because a merged cell keeps its text in the
  tile of its anchor while its span can cross any number of tiles, the
  worker resolves a range against every tile of the view's tile table,
  like the in-browser sheet, instead of a window around the selection;
  tiles sharing one object part are extracted once per request and split
  parts are fetched lazily through the document's part cache. Selections
  beyond 1,000,000 cells, views whose tile table exceeds 4,096 tiles (an
  explicit error instead of silently losing merged anchors), ranges
  outside the sheet and results whose serialized text and HTML together
  exceed 8,388,608 UTF-16 code units (a `String.length()` count of the
  finished serialization, not a byte or allocation cap) are rejected as
  worker errors. `compat/render_worker/clipboard-test.mjs` covers the request
  contract for short spans, offscreen data, invalid ranges, hidden axes
  and split sources; the new
  `compat/render_worker/merge-clipboard-test.mjs` covers merged spans
  wider than one tile for buffer, split and password-encrypted sources
  against the generated `compat/sheet/merge.bdf` fixture; and the new
  `compat/render_worker/tile-cap-clipboard-test.mjs` covers the tile cap
  on a 4,097-tile sheet rejected before any tile object part is loaded
  (`npm run test:render-worker-clipboard` runs all three). The installed
  package smoke (`plugin/browser/library-smoke.mjs` through
  `npm run library:smoke`) additionally drives the tarball-installed
  client and render Worker so packaging omissions of the client method or
  the merged-cell fix fail the staging gates.
- Interactive multi-cell selection and copy for sheet views in the browser
  `Viewer` (`bdf_create_viewer`): selecting a cell rectangle between two
  mounted cells includes cells whose tiles are outside the viewport (merged
  cells expand the range) and copies the rectangle as TSV and a HTML table
  through the rendering Worker, subject to its cell and tile limits; late
  or failed clipboard fetching is reported as `clipboarderror` events
  (`npm run test:sheet-selection`).
- Generic multiple-page and embedded raster-image document support in the
  shared diagram encoder (`bdf.mbt/plugin/diagram-bdf`):
  `encodeDiagramDocument({source, title, pages, images})` emits one obj
  part per page and one img part per unique embedded resource, with
  content-hash deduplication, per-part relative offsets, actual image
  hash tables (opset-1 image op), two-way reference integrity, positive
  drawn image rectangles, and caps on pages, primitives, resources, image
  bytes, raster dimensions and total volume. Embedded PNG and JPEG data
  is validated structurally and bounded (complete PNG chunk table with
  IHDR/IDAT/IEND; complete JPEG segment table with frame, scan
  entropy and EOI; truncation, trailing bytes and out-of-range lengths
  rejected; CRCs left to the decoder), never fetched from remote URLs,
  file paths, strings or other image formats. `encodeDiagram` keeps its
  single-page API, vector-only primitive union and byte-identical output;
  documented types ship in `types/diagram-bdf.d.ts` with a document-only
  primitive union that adds the image primitive; the independent-reader
  tests extend to multi-page documents
  (`plugin/test/diagram-document.test.mjs` with in-process synthetic
  genuinely decodable PNG/JPEG fixtures) plus a real-Chromium render
  smoke that decodes and draws both formats through the upstream
  `@bdfkit` renderer (`plugin/browser/diagram-render-smoke.mjs`,
  `npm run test:plugin:diagram`).
- A public PDF export API `bdf.mbt/pdf` (`exportPdf`) that writes BDF bytes
  as PDF bytes with the page count, the count of fonts used and the
  writer's warnings, in the browser and in Node: an explicit caller-provided
  fallback font with subset embedding for form text and Japanese, view
  selection, rejection of wrong types, broken BDF, unknown views and
  page-less selections, and never an empty PDF as a success. The writer now
  also warns about the characters the PDF standard font writes as `?` when
  no usable fallback font is supplied, instead of hiding the replacement.
  See the usage examples, the limits table and the warning contract in
  [plugin/library/README.md](plugin/library/README.md).

- XLSX compatibility fixture measurement and migration evidence is recorded
  in [docs/xlsx-fixture-storage.md](docs/xlsx-fixture-storage.md) and
  [the oracle measurements](compat/xlsx/oracle/measurements.md).

### Changed

- DOCX conversion warns when a footnote or endnote paragraph has a list
  label that its plain-text note renderer cannot draw. Paragraph text remains
  available; nested note content and all unsupported style cases may not be detected.

- XLSX conversion with a supplied font now uses that face's line metrics
  for default rows and ordinary automatic row sizing, and its glyph advances
  for plain wrapped text, plain shrink-to-fit text and numeric width fitting.
  Explicit row heights remain authoritative. Varying rich text and rich-run
  shrink-to-fit still use estimated metrics; no-font conversion keeps its
  previous estimate path.
- XLSX sheet rendering uses the supplied face's positive descent for baseline
  placement, keeping multiline spacing and clipping consistent with the
  font's ascent and descent.

- The local-font picker can search face metadata while retaining checked
  selections, and offers a manual font-file chooser when enumeration is not
  available or desired. File and API selections remain local to the browser.

- The local-font picker now shows the same human-readable face names in its
  selection summary as in its list, while preserving converter file names and
  PostScript face selectors.

- XLSX compatibility tests generate fresh expectations from a pinned Go
  oracle, while retaining the original expectations for 264 notes cases.
  The migrated fixture data was audited against all 804 files in the fixed
  Git baseline. Tests now require a separately provisioned oracle build and,
  outside Linux ARM64, the approved emulator; generation adds to test time.
  See [the oracle guide](compat/xlsx/oracle/README.md) for setup and the
  scope of the retained inputs and notes.

- PPTX shapes, pictures, non-table graphic frames and groups with
  alternative text draw inside a FIGURE mark of that text, as upstream
  `beginFigure`/`endFigure` wrap them: the trimmed `cNvPr` `descr` wins
  over `title`, and a shape marked decorative, hidden or without
  alternative text draws unmarked. Group FIGURE marks nest in document
  order around their children, and a normal shape's text stays outside
  its drawing's FIGURE. A graphic frame is treated as a table exactly
  when its `graphic/graphicData` holds a `tbl` element — for such frames
  the port suppresses the frame's FIGURE and keeps the port's existing
  table rendering (which still draws nothing for a table with no text);
  no change to upstream's own table structure or empty-table drawing is
  implied. SmartArt, charts and other embeddings draw inside the
  frame's FIGURE.

### Fixed

- Newly converted CSV and XLSX sheets retain full display values in cell copy
  and Markdown export, preserving line breaks, tabs and text beyond visual
  truncation. Existing BDF files keep the drawing-derived fallback.
  ([issue](issues/done/20261115-sheet-cell-copy-value-fidelity.md))
- Re-pin the XLSX compatibility oracle to a Linux ARM64 binary independently
  reproduced on Linux and macOS; historical fixture expectations remain fixed.

- DOCX footnote and endnote list-label omission warnings now include nested
  paragraphs such as table cells. Note text extraction and rendering are unchanged.

- PDF and DOCX conversion through `convert/all` now forwards supported params.
  The PDF Wasm bridge preserves its ABI and adds summary/warnings, with safe
  fixed diagnostics for missing or incorrect passwords.

- Align the selection and search rectangles of explicit-font, top-baseline
  text in simple, single-layer main-thread interactive pages with Canvas font
  metrics. Worker-backed views, sheets, transformed or composite objects,
  figures, alternative text and other baselines retain their previous
  behavior; see `docs/browser.md` for the current scope.

- ASCII DXF encoding detection now stops at the EOF tag, so trailing junk
  cannot change the decoding of preceding UTF-8 or Shift-JIS text.

- Markdown export writes each repeated image once and reuses its path. Image
  files now use the first 16 hexadecimal characters of their content hash
  instead of sequential `image-N` names; the reported image count is unique.
  BMP, AVIF and XML-prefixed SVG image types are recognized.

- Markdown export renders sheet cells as tables, preserving cell positions,
  links and text across tiles. Very large sparse tables fall back to their
  text index with a warning.

- Markdown export reconstructs external links in paragraph, heading, list,
  structured table-cell and unstructured text from BDF link rectangles.
  Internal links are included when `internal_links` is enabled.

- Markdown export suppresses detected repeated running headings, footers and
  page numbers in structured page views. `keep_running` preserves them, and
  scroll views keep their contents.

- The thumbnail page now finishes for blank or sparsely drawn documents,
  using the viewer’s completed-render state instead of looking for dark pixels.

- Markdown conversion now decodes non-UTF-8 input using the same Shift_JIS,
  EUC-JP and Windows-1252 fallback order as upstream, preserving Japanese
  text and Western accented characters in legacy documents.

- Markdown export preserves the requested view order, includes every scroll
  view by default, rejects missing view IDs, and keeps layer exclusions when
  running text is requested.

- Markdown front matter preserves multiple Dublin Core values as YAML arrays,
  includes the remaining metadata fields, and quotes values that would be
  interpreted as YAML syntax or contain control characters.

- Markdown export escapes literal markup characters and block-leading list
  or heading markers in extracted text, so they remain text in the result.

- PDF export restores the saved graphics state after nested drawing, so
  transparency and other settings do not leak into later objects.

- PDF export uses black as the default drawing color and correctly applies
  the text rendering mode inside each PDF text object.

- Cancelling a lazy page mount now releases its host without clearing a newer
  mount that has replaced it.

- ASCII DXF Japanese text without a codepage (or with the default ANSI_1252)
  now uses conservative Shift-JIS detection based on upstream. Valid UTF-8 and
  modern DXF remain UTF-8; codepage declarations are read from header tags
  rather than a substring in the first 8192 bytes. Binary DXF and other
  legacy-codepage support are unchanged.

- DOCX body, header and footer list labels now apply numbering-level run
  formatting over the paragraph mark, including level overrides, theme fonts
  and symbol bullets. Unsupported header or footer numbering preserves the
  story text and emits a warning.
  Footnotes and endnotes do not yet use this numbering path.

- PPTX shapes, connectors and pictures preserve supported external click links
  with bounds that follow their placement and rotation.

- draw.io non-curved connectors now use upstream-compatible rounded corners by
  default, respecting `rounded=0` and `arcSize`. Short segments limit corner
  radii; existing curved edges and marker placement are unchanged.

- draw.io unconstrained horizontal-facing rectangular terminals now route through
  a shared midpoint with horizontal entry/exit, fixing the AWS Current branch
  positions. Constrained, rotated, custom-perimeter and close terminals retain
  the existing fallback; rounded joins are separate.

- draw.io stencil elliptical arcs now recover signed angles correctly, fixing
  distorted AWS Cloud icons and arc paths that escaped their intended bounds.

- draw.io block/classic markers now use upstream default sizing, inset tips,
  classic notches, configured stroke width and fill/stroke behavior, and shorten
  the rendered line without changing route or label anchors.

- draw.io open-arrow markers now draw a V with the configured stroke width and
  shorten the connecting line to match upstream; other marker types and routing
  are unchanged.

- draw.io labels now honor directional spacing, including AWS group-label icon clearance,
  block-spacing suppression, rotated content bounds, and exhausted-width wrapping.

- DOCX character-unit indents now shape layout: a `w:ind` attribute of
  `leftChars`/`rightChars`/`firstLineChars`/`hangingChars`
  (hundredths of a character, `startChars`/`endChars` included) replaces
  the corresponding point attribute scaled by the paragraph mark's font
  size, the way upstream's `para.indents()` does — `hangingChars` pulls
  the first line back, and an explicit zero or absent attribute keeps the
  point (`w:left`/`w:right`/`w:firstLine`/`w:hanging`) value. First-line
  origins, tab origins, wrap edges and the flow's re-based line starts
  all use the scaled indents in the page and scroll layouts, and the
  keepNext look-ahead sizes the next paragraph the same way;
  documents without character-unit attributes lay out exactly as before.

- PPTX connectors (`p:cxnSp`) are drawn: the slide tree admits them like
  `p:sp` shapes with their transforms, line styles, dashes and arrowheads,
  their placeholders are read through `p:nvCxnSpPr` the way upstream's
  `PlaceholderOf` does, and a connector box with a zero width or height
  (a straight connector between aligned shapes) keeps its shape instead
  of being skipped; upstream `drawSp` has no size guard. A connector
  without a transform stays out, matching upstream. A shape whose
  `p:cNvPr` carries `hidden="1"` — connectors included — is no longer
  drawn, as upstream `drawElem` leaves it out. The relaxed zero-extent
  rule is bounded to connectors; pictures, tables and charts keep the
  port's existing sizing admission.

- Installation and release guides now point to the published `bdf.mbt@2026.11.1`
  and document the remaining staged bootstrap reservation.

### Deprecated

### Removed

### Security

### Migration

- MoonBit callers should use `XlsxWorkbook.ooxml_package`,
  `ZipEntry.compression_method`, and `SpecimenNames::localized` in place of
  the former reserved identifiers. HTML reader callers should use
  `namespace_uri` for the attribute field, node accessor, and
  `Node::element` argument.
- Remove `no_subset` and `no_woff2` arguments from
  `convert_plain_with_font` calls. The converter did not use these flags.
  Font specimen and standalone-font helpers and chart title, description,
  and string helpers now have non-raising signatures.
- Use `@debug.to_string` for JPEG 2000 diagnostic types that previously
  derived `Show`. Use `XdwError::to_string` for user-facing DocuWorks errors
  and `@debug.to_string` for diagnostics. Remove matches on the unused
  `ReaderInvalid` error variant.

- Rebuild the cached XLSX oracle with the documented pinned Go toolchain before
  running compatibility or visual checks. Old build caches fail the new exact
  identity check; see `compat/xlsx/oracle/README.md`.

## 2026.11.1 - 2026-11-12

### Added

- Manual CalVer npm release preparation using `f4ah6o/calver-action` and
  Trusted Publishing. Default runs retain an artifact without publishing;
  local staging artifacts remain private. See [the release procedure](docs/npm-release.md)
  for publication evidence and validation requirements.

- A versioned file-format plugin API with explicit startup registration,
  deterministic detection, validated conversion results, stream leases and
  asynchronous cleanup. DocuWorks uses the same public adapter contract.
  See [the API guide](docs/format-plugin-api.md) for supported options and
  differences from the native converter Worker.
- Excalidraw and Mermaid flowchart adapters convert supported diagram
  primitives to BDF. Hand-drawn strokes and fonts are outside the Excalidraw
  adapter's scope; [the diagram guide](docs/diagram-plugins.md) lists the
  supported elements and syntax.
- The published `bdf.mbt` JavaScript package with viewer, forms, converter Workers,
  plugin exports, TypeScript declarations, consumer examples and third-party
  license notices. Version `2026.11.1` uses npm Trusted Publishing; default local
  staging artifacts remain `private: true`. Downstream
  adapters can be composed in a browser-resolvable Worker without modifying
  the public dispatch code.

- The viewer can ask for access to local fonts and use selected faces during
  conversion. The request begins only when the user selects the control; font
  data stays local, while the generated BDF or PDF may embed selected faces.
  The picker is optional and unavailable in browsers without Local Font Access.
- The native converter Worker accepts `options.fontFiles`, named font byte
  arrays, in addition to the existing `options.fonts` directory URL. Byte
  input is copied, validated and isolated per request. PDF and DOCX do not
  use the supplied database, and XLSX uses only its first face.

- `compat/parity/render-diff.mjs` compares fixed fixtures through upstream and
  MoonBit converters and renderers independently, recording environment and
  input hashes.

- `npm run verify:local` runs the self-test, lint, CI, demo, parity, visual and
  site gates through `actrun` in the current worktree and writes a manifest,
  logs and actrun run records under `_scratch/local-verify/`. Per-workflow
  shortcuts are `verify:local:self`, `verify:local:lint`, `verify:local:ci`,
  `verify:local:parity`, `verify:local:visual` and `verify:local:site`;
  `verify:local:plan` is a dry run.

- `npm run test:local-verify` runs the deterministic runner tests: status
  aggregation, empty and skipped steps, missing prerequisites, the
  retained-scope marker and the site server checks.

- `.github/local/moon-test.mjs` runs the retained packages using
  `compat/retained-test.mjs`; if the selector is missing, it reports
  `retained-scope: pending` rather than claiming retained coverage.

- DocuWorks (`.xdw`) documents now carry a text index, so body text and
  annotation text are searchable in the converted BDF.

- `include_hidden` keeps text that a later opaque fill covers; the default
  leaves covered text out. It is reachable as `xdw_convert(include_hidden=)`,
  as `convert(..., params={"include_hidden": "1"})`, and through the browser
  worker's existing `request.options.params.include_hidden`. There is no CLI
  flag for it yet.

- Word (`.docx`) conversions accept a `pages` selection such as `1-3,5,8-`
  and keep only those pages of the page view, in document order; the scroll
  view still holds the whole document. It is reachable as
  `docx_convert(pages=)`, as `form/docx.fill(pages=)`, and through the browser
  worker's existing `request.options.pages`. The page count, summary and text
  index describe the selected pages, and a link to a page left out is dropped.
  An invalid selection is an error, as upstream's `ParsePages` makes it.

- `npm run test:retained` and `npm run test:retained:js` run the MoonBit tests
  of the retained packages only, per target. A bare `moon test` still collects
  the dormant packages.

- `form` is the entry point of template filling, as upstream's `form`
  package. `compile` checks a template and makes a `.bdft` that holds it with
  the names its tags look up, the JSON Schema of its data and an optional
  sample; `fill` fills a template or a compiled template; `fields`,
  `describe` and `schema_of` read a template without filling it. The formats
  are xlsx, docx, pptx, pdf, pdfme and text.

- A fill that leaves names of the data open (`Options::open`, `OPEN_ALL`)
  makes a partly filled form (`.bdff`) of the values it holds, which another
  fill completes into the document that the template filled with all of the
  data at once. The description of a compiled template is the `tpl` part of
  upstream (version 1, the `source`/`from`/`digest` hashes, `filled`, `open`
  and `signed`), and `read_template` checks its version, its hashes and the
  256 MiB template and 64 MiB description limits.

- `form/xlsx`, `form/docx`, `form/pptx`, `form/pdf`, `form/pdfme` and
  `form/textform` read the fields of a template without filling it
  (`inspect`), with the location of each tag: the cell of a workbook, the
  part of an OOXML document, the line and column of a text template.

- `form/schema` gains `names`, `schema_open` and `has_name`: the names of the
  data of a template, and the schema of the names that a fill leaves open.

- `form/tag` fields carry the locations of their tags (`at`) and convert to
  and from the JSON of upstream's `Field`.

- `core` gains `sha256_hex` and `hash_of` for the hashes that a compiled
  template names its parts by.

- A fill without `strict` reports missing names for OOXML and pdfme: `the data has no "name"; it is left empty` for a tag of an OOXML
  document and for a field of a pdfme template. `form/xlsx` and `form/pptx`
  now keep the warnings of the fill instead of dropping them.

- `form/pdf` reads a field name as the parts of an object (`applicant.name`)
  when the data has no value under the whole name, as upstream does.

- A field of several variables of a pdfme template is filled by the values of
  its variables when the data has no object under the name of the field.

- `form/textform.show_result` shows a text template as it is, with its tags,
  on the pages of its paper, as upstream's `Show` does.

### Changed

- Required visual verification excludes musical-score and piano-roll suites;
  audio playback and excluded-format rejection checks remain required.

- The site marks upstream MHTML documentation as unsupported by bdf.mbt and
  identifies the excluded porting formats.

- DocuWorks annotations use a separate `annotation` layer, which renderers can
  show or hide. Stored annotation text is indexed even when its drawing has no
  text or is missing. The static index reflects visible annotations: hiding
  them can reveal body text excluded from search unless `include_hidden` is set.

- DOCX view titles use the document title when no title is supplied, and
  conversion summaries and font warnings follow the upstream wording.

- The converter Worker no longer registers or dispatches PCB/KiCad (Gerber,
  Excellon, `.kicad_pcb`), musical-score (MML, MIDI, MusicXML/MXL) or EPUB
  conversions. A request for one of those formats fails with
  `unknown format "<name>"`, and their filename extensions are no longer
  detected. Audio playback and non-PCB CAD (DXF, Jw_cad, SXF, CGM, HP-GL/2)
  are unchanged.

- The viewer no longer offers those formats in its file picker, sample
  shortcuts or gallery, and the site no longer publishes their format pages.

- The four verification workflows run locally through `actrun` and cannot be
  triggered on GitHub. Pages deployment remains available separately through
  the manual `.github/workflows/pages-deploy.yml`; local verification never
  dispatches it or publishes the site.

- `form/tag.Field.kind` is mutable, so that a field that several tags name
  merges into one.

### Fixed

- Metafile pen widths now follow the logical-to-page transform, correcting
  overly thick DocuWorks shape outlines: a geometric pen emits
  `width * matrix.scale()` page points, and a cosmetic pen emits a fixed
  0.75pt hairline instead of dividing by the scale. The hairline is a
  96dpi-inspired approximation of one pixel, not a guarantee of one output
  device pixel, and browser zoom scales it. An anisotropic matrix uses the
  geometric mean of its axes, which approximates GDI's elliptical pen. A
  positive geometric width below one page point is left unclamped.

- DocuWorks image annotations with kind 7 bitmap bands now retain their
  stored top-to-bottom row order. Ordinary page DIBs and RLE8 keep their
  existing orientation.
- DocuWorks DW03 and DW06 clips replace the previous clip, so images in
  subsequent disjoint regions remain visible. EMF `SELECTCLIPPATH` with
  `RGN_COPY` also replaces rather than intersects the previous region.

- DocuWorks kind 7 bitmap annotations with more than one band now decode every
  band and join them in order, instead of reading only the first. The band
  count, each band's stored and expanded sizes, and the joined output and
  stored copies are checked against the bytes that are really there and the
  picture caps, so a truncated or oversized body is refused rather than read
  past. The bitmap offset and band-header bounds use subtraction, so a crafted
  header cannot wrap a check and read out of bounds.

- DocuWorks body images compressed as BI_RLE8 now decode with their palette,
  bottom-up or top-down row orientation, encoded and absolute runs,
  end-of-line/end-of-bitmap and delta escapes, and absolute-run padding.
  Truncated records, out-of-range palette indices, runs or deltas outside the
  bitmap, end-of-line escapes past the last row, streams without an
  end-of-bitmap escape, and bitmaps above 64 Mi pixels (256 MiB of RGBA) are
  rejected instead of being read as uncompressed rows. DIB headers are
  validated before their palette offset is used: an undersized, oversized or
  wrapped biSize, and a biClrUsed above the 2^bpp table (256 for 8 bpp), are
  rejected. The pixel limit applies to uncompressed DIBs too, so a header that
  would previously overflow the RGBA size now fails explicitly; a 600 dpi A4
  scan (about 34.8 Mi pixels) stays below it. Unsupported bit depths are
  rejected before the stride calculation, so an untrusted biBitCount cannot
  overflow it.

- Files named for excluded formats no longer fall through to CSV detection,
  while the excluded converters remain unregistered.

- CSV visual checks now wait for each page to finish rendering before capture,
  while retaining the nonblank and exact pixel comparisons.

- CAD paths now retain the pen line cap, including round caps on Jw_cad paths.

- PDF streams whose `/Length` runs 1–8 bytes into the `endstream` marker are
  read up to that marker, preserving the reported content stream and binary
  payloads whose correct length does not overlap the marker.

- The converter Worker advertises the Office extensions upstream registers on
  the workbook, word-processing and presentation converters (`.xlsm`, `.xltx`,
  `.xltm`, `.docm`, `.dotx`, `.dotm`, `.pptm`, `.ppsx`, `.ppsm`, `.potx`,
  `.potm`), so a client's file picker offers them. A macro-enabled or template
  package is the same OPC package as its plain counterpart: macros are never
  executed and a VBA project is not carried into the BDF.

- A workbook is detected by its content like a document or a presentation, so
  a macro-enabled or template workbook converts under any name. A name with one
  of those extensions falls back to its converter when no detector claims the
  content, as upstream's `detectNamed` does, instead of failing as an
  unsupported image.

- JPEG 2000 sample conversion now uses float32 rounding and clamps extreme
  values before integer conversion, matching upstream for common precisions.

- DOCX formula warnings now include formulas in tables, headers and footers.

- EMF text with a Shift_JIS font charset now preserves Japanese characters,
  including searchable body text in DocuWorks documents.

- Covered text is left out of the DocuWorks index only when a fill provably
  hides it. A fill clipped away from the run, a translucent fill, a gradient or
  pattern fill, and an image no longer count as covers.

- DocuWorks index runs keep the ordinal the viewer draws them with, so a search
  hit lands on the right character after an earlier run is left out.

- DocuWorks index runs keep the separator the viewer computes, so phrases that
  span a line break stay searchable.

- A section of an OOXML template repeats the rows, paragraphs or table rows
  it covers instead of the raw XML between its tags, so a list that spans
  rows of a workbook or a table of a document fills to one row per item
  instead of a sheet with duplicate row numbers or a table with broken rows.
  A section that opens and closes in one cell or paragraph fills in place. A
  block that holds only control tags is dropped, and the rows of a filled
  worksheet are numbered again in the order of the document.

- A worksheet that no section repeats keeps its rows and cell references as
  they are, and a worksheet that a section repeats keeps the gaps of its
  rows: a template with rows 1 and 10 still has rows 1 and 10, and a row
  after a repeated row moves by the number of rows the section added. The
  merged cells and the dimension move with the rows; a formula, a hyperlink,
  a data validation, a conditional format, an auto filter or a table part
  that the fill cannot move is an error instead of a wrong cell.

- The references outside a worksheet that a section repeats are moved with
  its rows or refused before conversion: a defined name and a row break move
  with the row they name, a merge that covers a dropped row is an error, and
  a drawing, a chart, a pivot table or a formula of another sheet that names
  a sheet whose rows move is an error instead of a stale reference. A
  self-closing `<f/>` counts as a formula. A comment, a VML drawing, a
  slicer, a sparkline, an external link or a drawing that anchors to a sheet
  whose rows move is an error too. A row or a cell written across lines, with
  spaces around `=` or with single quotes is renumbered like any other,
  without a duplicate attribute. A `>` inside a quoted attribute value does
  not end the tag, and a namespaced `<x:row>`/`<x:c>` is renumbered like an
  unprefixed one. A `<sheet>` or `<Relationship>` written across lines, with
  tabs or with single quotes is read like any other, so the guards that need
  the sheet name still run; a worksheet whose rows move but whose name cannot
  be resolved from the workbook and its relationships is an error instead of
  a skipped guard. A close tag with a space, a tab or a newline before the
  `>`, as in `</rowBreaks >`, ends the block it closes, so a row break and a
  defined name still move; a block that is not closed at all is an error
  instead of a reference left behind. A calculation chain, a form control, a
  rich value or a web extension in a workbook whose rows move is an error
  too. A prefixed
  reference element that the fill does not move (`<x:mergeCell>`,
  `<x:dimension>`, `<x:rowBreaks>`, `<x:brk>`, `<x:hyperlink>`,
  `<x:dataValidation>`, `<x:conditionalFormatting>`, `<x:autoFilter>`,
  `<x:tablePart>`, `<x:drawing>`, `<x:legacyDrawing>`, `<x:sheet>`,
  `<x:definedName>` or `<x:Relationship>`) is an error when a section repeats
  rows, instead of a stale reference. So is an `<oleObject>`, `<control>`,
  `<sortState>`, `<protectedRange>`, `<ignoredError>`, `<cellWatch>` or
  `<customSheetView>` element, prefixed or not, and an opaque part whose
  references the fill cannot read (`xl/metadata.xml`, `xl/model/`,
  `customXml/`, `vbaProject.bin`). Macros are never executed, so a workbook
  with a macro project is refused rather than filled with references the fill
  cannot check. A sheet whose rows do not move keeps every reference
  untouched. An extension type outside this list may still need support
  before a row-expanding workbook that uses it can be filled.

- The options of a tag are applied by the fill of an OOXML document:
  `{{total | fmt:"#,##0.00"}}` writes the number in its format instead of
  warning that the data has no `total | fmt:"#,##0.00"` and leaving the cell
  empty. `fmt:` uses the XLSX number formats, as upstream's `Formatter` does.

- A list of an OOXML template fills `_index`, `_count`, `_first`, `_last`
  and, for a section of pages, `_page` and `_pages`; a list of values fills
  `{{.}}`; and a comment tag `{{! ... }}` leaves nothing instead of warning
  that the control tag is not supported.

- A text template whose UTF-8 character is cut by the 1024-byte or the
  `MAX_TEXT_HEAD` sample that detection reads is still read as a text
  template, instead of being refused as a file that is not one. Bytes that
  are not UTF-8 at all, and NUL bytes, are still refused, and the detection
  of ZIP and PDF templates is unchanged.

- `form.compile` without sample data shows the template with its tags instead
  of filling it with an empty object, which replaced every tag with nothing.
  A template of pdfme keeps what its designer left in its fields as its
  sample, and that sample is not checked strictly, as upstream does.

- `form.fill` reports the fields of the template it filled (`Result.fields`)
  instead of an empty list.

- `form/pdfme.inspect` leaves out the shapes of a template (`line`,
  `rectangle` and the other types that nothing fills) instead of reporting
  them as text fields, keeps the options of a `select`, and reads a
  `circleMark` as a boolean.

- `Options.strict` is honored by every format, not only by text: a name that
  the data does not have is an error in xlsx, docx, pptx, pdf and pdfme, as
  upstream's `Strict` makes it. A name inside a branch that is not taken is
  not asked for, a name of a list is asked for in each item, `null` is a
  value (an empty one), and the name of a condition is asked for before the
  branch is chosen. A fill that leaves names open turns strict off, as
  upstream does.

- `form/pdf` reads the type of a field (`/FT`) from the whole object that
  holds its name, so a PDF whose writer puts `/FT` before `/T` (as most do)
  gets the right field types instead of the type of the next field.

### Deprecated

### Removed

- The `test:visual` aggregate no longer requires the dropped-format suites.
  Their individual scripts stay defined so the dormant packages can still be
  run by hand.

### Security

### Migration

- Callers that converted Gerber/Excellon, KiCad, MML, MIDI, MusicXML or EPUB
  through the Worker need another converter for those files. The packages,
  sources and fixtures stay in the tree as dormant assets, but they are not
  maintained and are not part of the required verification.

- Run `npm run verify:local` before pushing. GitHub no longer runs the checks.
  Once separately authorized, Pages can be published by manually dispatching
  `.github/workflows/pages-deploy.yml`. Branch protection may still require the
  old check names. The local flow uses existing `node_modules`, `.mooncakes` and
  Playwright Chromium and does not run `npm ci`, `moon update` or
  `npx playwright install`.

- A section of an OOXML template that spans cells, paragraphs or rows
  repeats the blocks it covers, and a block that holds only control tags is
  dropped. A template that relied on the raw span between the tags, which
  produced malformed XML, now fills to a valid document. A section that
  opens and closes in one cell or paragraph still fills in place. A sheet
  that a section repeats is renumbered, and a formula or a reference that
  the fill cannot move is an error. A section that starts in a table row and
  ends outside it is an error, a section of `| slots` is an error (write
  `| rows`), and a picture tag (`{{%name}}`) is reported and left empty.

- `form/pdf.read_fields` now reports the type of a field whose writer puts
  `/FT` before `/T`. A caller that treated an empty type as a text field sees
  `/Tx` instead.

- A partly filled form (`.bdff`) is completed with `form.fill`; `form.compile`
  refuses it, as it refuses a compiled template (`.bdft`).

- A text template that is not UTF-8 is an error (`text: the template is not
  text of UTF-8`) instead of being filled with replacement characters.

- `form.fill` reads the fields of the template before it fills it, so a PDF
  without form fields is an error even without `Options::open`, as upstream's
  `ErrNoForm` makes it.

- `form/xlsx.fill`, `form/docx.fill`, `form/pptx.fill`, `form/pdf.fill_pdf`
  and `form/pdfme.fill` take `strict?`, and `form.fill` passes
  `Options.strict` to all of them. A fill of an OOXML document or of a pdfme
  template without `strict` now reports a warning for each name that the data
  has not, and `form/xlsx` and `form/pptx` return those warnings instead of
  an empty list.
