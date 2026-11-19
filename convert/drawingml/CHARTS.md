# Shared chart renderer

The shared chart model and renderer follow `shibukawa/bdf` commit
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22` (MIT).
PPTX and XLSX adapters preserve caller font and table registration while emitting
BDF paths, text, FIGURE/DATA metadata and Parquet chart tables.
Supported worksheet charts use child BDF objects rather than SVG pictures;
chart sheets use the same renderer.

## Supported subset and fallback

The shared path supports bar, line, area, pie, doughnut and scatter charts.
It maps `bar3D` to bar, `line3D` and stock to line, `area3D` to area,
and `pie3D` and ofPie to pie, following fixed Go's two-dimensional plots. Stacked and
percent-stacked area plots follow its sparse-series handling, and doughnut
plots use its first-series ring, hole size, start angle and label placement.
For mixed charts, the first plot selects the renderer. The axes path draws
bar, line and area plots, and draws scatter when the first plot enables a
numeric X axis. A later pie or doughnut stays in the chart table and legend.
Scatter uses numeric X/Y columns, leaves missing X cells null in the table
and uses numbered positions for a text-only X series.
Radar, bubble and surface plots are skipped with the fixed Go warning, even
in a mixed plot. Other chart kinds without a shared rendering path, complex
rich text, gradients, picture/pattern fills and effects retain their existing
format-specific paths. A scatter plot after a categorical axes plot also
retains legacy routing. The fixed Go converter reports an internal error for
that ordering in both PPTX and XLSX.

PPTX requires the standard chart `graphicData` URI for the shared path. Its
previous tolerant handling of missing URIs remains available in the legacy
path. Existing axis titles, data tables and custom point labels that the fixed
shared upstream does not implement are also preserved through that path.

Simple rich titles support a single unformatted paragraph/run without line
breaks or leading/trailing whitespace. A title requiring wrapping at the given
width is detected before writing and uses the legacy format-specific path.

## Resource and integration boundaries

Parsing caps each and aggregate cache at 1,048,576 entries, series at 256,
plots at 16, XML at 100,000 nodes/depth 128 and text at 4 MiB. Numeric values
must be finite and have absolute value at most 1e12; rendering also validates
finite coordinates and valid axes. A scatter chart with finite X outside this
range uses the existing format-specific converter. Nonfinite data and the
existing Y/data/cache limits keep their validation behavior.

`sheet.draw_sized_grid_no_fonts` accepts optional `shape_objects`, keyed by
picture index. The empty default preserves the image path. Child objects are
bounded to 16 MiB and checked for valid indices and finite bbox/scale. Callers
must register their fonts, tables and other dependencies in the document.
The child uses the existing picture placement/rotation machinery but preserves
its BDF bounding box rather than applying the image-only rectangular clip.

Independent checks distinguish chart object structure and table data from full
document parity. Unrelated document/font/render differences must not be reported
as fixed merely because the chart subset matches. Original issue remains open
unless every acceptance condition is separately verified.


Explicit label positions/separators, leader lines and pie explosions retain
legacy rendering in both adapters. XLSX additionally opts into axis-title
compatibility: embedded charts keep the prior rotated value title, while chart
sheets retain horizontal value titles. The default shared renderer omits axis
titles like the fixed Go implementation. This opt-in is an intentional upstream
difference, not an exact comparison pass. XLSX XML has an 8 MiB input check and
iterative node/depth/text checks before recursive conversion; materialization
of cell-reference caches also has an aggregate node budget.

## Fixed verification

Runtime `5fc2794e99bd681c776998e4949ae6176d1b5b45` passed all three targets'
check/test/build (9 commands), with JS 7,290 / wasm-gc 7,202 / native 7,200 tests.
Scoped chart/adapters/sheet tests: 357 per target. Existing PPTX test expectations
were not rewritten. Six ordinary sheet-image cases retain exact prior BDF bytes;
eight normal-URI advanced chart cases preserve legacy BDF bytes.

Six synthetic bar/line/pie inputs across PPTX/XLSX match fixed Go chart objects
and table metadata exactly, including fonts, instructions, paths and strings.
They also match all pixels and glyph calls with the same fixed Canvas renderer,
Chromium DPR 1 and a forced common audit font. This is a same-font control,
not proof that product fallback font systems are identical.

Public `features.pptx` retains its leader-line pie on the old renderer; the other
three charts use the shared path. Its final chart comparison has 555 structural
difference records and the full chart slide has 443,937 differing pixels.
Public `features.xlsx` embedded charts are BDF objects; its extra axis title is
intentional and table page metadata matches. The full worksheet viewport has
28,368 differing pixels. Its chart-sheet page has zero pixel differences.
These full-page results include non-chart behavior and are not all passing.
The original issue therefore remains open for remaining chart/full parity.

Public reproduction tools are in [compat/shared_chart](../../compat/shared_chart/README.md).
They verify the complete fixed source archive and compare synthetic chart cases;
they do not replace the separately described browser comparisons.
