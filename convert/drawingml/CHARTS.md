# Shared chart renderer

The shared chart model and renderer follow `shibukawa/bdf` commit
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22` (MIT).
PPTX and XLSX adapters preserve caller font and table registration while emitting
BDF paths, text, FIGURE/DATA metadata and Parquet chart tables.
Supported worksheet charts use child BDF objects rather than SVG pictures;
chart sheets use the same renderer.

Worksheet text extraction follows the chart child through its tile reference
and any placement wrapper. Tiles reference the child directly when its bounds
match the placement and it needs no graphics-state wrapper. A label belongs
to the tile containing its text anchor, even when several tiles draw the chart.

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
path. PPTX chart data tables and custom point labels retain that path.
Embedded XLSX shares the Go chart even when it has a `dTable` declaration.
Go and the previous worksheet SVG omit the worksheet's extra chart table
drawing. The shared chart still exports the series as a BDF data table.

Chart titles support wrapping, styled runs and multiple paragraphs for printable
ASCII and Han ideographs with common East Asian punctuation. Han line breaks
follow East Asian punctuation rules, and wrapped lines join in the text index
without an inserted space. Supported styles include alignment, line breaks,
text insets, Latin family, size, bold, italic, spacing and solid fills. The rich-title path
is limited to 16,384 characters and 16,384 nodes per title. Each rendered line
must fit its text box, and the title must fit the chart even when the plot has a
manual layout. The shared preflight uses the same legend, axis-label and plot
layout as the renderer. Complex formatting and charts with no remaining plot
area after layout retain format-specific rendering. Embedded XLSX preflights with the actual anchor
dimensions and font before skipping SVG. Kana, Hangul and explicit East Asian
language or font overrides retain the previous handling. Previously supported
simple titles outside the shared wrapping path keep their single-line layout.

Rich chart titles can use explicit horizontal text rotation. The renderer uses
the full title frame as the rotation pivot and checks each laid-out line against
the chart, plot and the visible axis labels. A rotated title that leaves the
chart, overlaps the plot or visible axis labels, or extends into the legend
region keeps its format-specific rendering.

XLSX worksheet ChartEx frames can display an embedded picture preview. Preview
geometry comes from the picture transform when it specifies a positive extent.
Stretched previews preserve destination insets, source cropping and opacity.
An unusable image reference leaves the frame anchor in place. Frames without a
preview report the upstream unsupported-frame warning and keep their extent.
ChartEx series themselves have no fixed Go drawing implementation.

The shared renderer paints bounded linear and radial gradients on bar and
column series and individual points, including the series legend keys. Radial
paths support circle, rectangle and shape with percentage insets. As in fixed
Go, rectangle and shape use a radial approximation. Office's default
`rotWithShape` and empty `tileRect` markers are accepted for radial fills.
The shared path accepts 1–16 stops and up to 4,096 chart data entries.
Stops can use sRGB, system colors with the stored RGB or the fixed Go default,
or linear RGB with components between zero and one.
It sorts stops by position, preserving source order at ties for hard edges,
and uses a solid fill for a single stop. A stop can include an absolute alpha.
Chart-area and plot-area backgrounds also accept the bounded sRGB gradients,
with an optional simple solid RGB outline. Other gradient colors and positions,
picture and pattern fills, and nonempty effect lists use their format-specific
routes.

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


Explicit label positions and separators, custom leader-line styling and pie
explosions retain legacy rendering. For charts with drawable data, the shared
path follows the fixed Go renderer and omits axis titles and the extra strokes
requested by the standard pie leader-line flag. Pie data labels still draw.
The format-specific route remains available when the shared plot cannot draw
the series. XLSX XML has an 8 MiB input check and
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

The initial comparison retained its leader-line pie and the embedded XLSX
axis title. It recorded 555 structural differences in the PPTX chart and
443,937 differing pixels on the full slide, plus 28,368 differing pixels in
the full XLSX worksheet viewport and zero in the chart sheet. With the new
shared routing, the public PPTX chart body, XLSX embedded
chart and XLSX chart-sheet object agree with the fixed Go decoded drawing and
chart tables. The synthetic probe compares those routes and the new title
layout cases. Full-document parity and coverage of other legacy inputs continue
to be separate acceptance conditions.

Public reproduction tools are in [compat/shared_chart](../../compat/shared_chart/README.md).
They verify the complete fixed source archive and compare synthetic chart cases;
they do not replace the separately described browser comparisons.
