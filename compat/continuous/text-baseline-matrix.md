# Baseline acceptance measurement protocol

This protocol is declared before running the matrix. It is a research test, not
an assertion that every coordinate API already satisfies the measured contract.
Runtime changes are excluded.

## Fixed inputs and conditions

Two synthetic pages, each with three separate text lines: Latin `Hello`, Japanese
`日本語`, and mixed `Hello日本語`. Each line has a top and an alphabetic specimen.
Use the repository OFL M PLUS 1p font for a common-font control; use the repository
STIX font followed explicitly by M PLUS for a real fallback control. Verify cmap
coverage and record Chrome's CSS.getPlatformFontsForNode results per text span.
Await both FontFace loads and document.fonts.ready before mounting.

Run zoom 0.75, 1, 1.5 crossed with DPR 1, 2. Use the main-thread interactive
continuous viewer, scroll each page into view, and record canvas CSS/device sizes.
Pin source commit, browser version, package lock, JS bundle, fonts and BDF hashes.
No private documents or consumer-specific adapter are involved.

## Measurements and predeclared criteria

* Record pixel ink bounds (dark pixels with alpha >100), DOM span and Range boxes,
  search rectangles, midpoint hit/caret, actual drag text and copy-event payload.
* CSS versus BDF coordinate transforms: maximum absolute discrepancy 0.25 CSS px.
* Glyph ink must be inside the selection/search boxes with 2 device pixels of
  antialiasing allowance (converted to CSS using DPR). Font em/line boxes are not
  expected to equal ink bounds. Record signed overflow on each edge, not just pass.
* Exact Unicode text is required for single-line drag and clipboard payloads.
  Multi-line/page ranges compare their explicitly recorded text order and newline
  policy; do not normalize away missing characters or arbitrary whitespace.
* Hit/caret at an ink interior must identify the corresponding run. A DOM hit is
  recorded separately from the viewer's search rectangle.
* Do not assert identical raster pixels across zoom or DPR. Report those conditions
  individually. A failed metric is retained as a finding, never waived by threshold
  adjustment after observation.

## Negative and compatibility controls

Run the existing text-baseline-test.mjs: Worker content/search/viewer intentionally
retain their legacy baseline-less contract. Run render/text_baseline_wbtest.mbt to
verify transformed, nested and grouped objects keep the legacy route. Missing font
coverage/loading is an error, not a passing fallback test. Copy-event extraction
checks application clipboard serialization, not OS clipboard permissions.

## Interpretation

A loaded font's glyph bearing/line gap is not itself a baseline bug. The simple
main-thread top-baseline normalization can be assessed independently of unsupported
Worker/composite cases. Public evidence cannot establish whether a private consumer
applies a second offset. Such consumer reproduction remains explicitly unverified.

## Harness implementation notes (before final fixed run)

The full canvas is partitioned at the midpoints between row anchors; every column
is scanned and missing ink or ink touching a partition boundary is an error. This
avoids hiding overflow by clipping a pre-estimated glyph box. Exactly six spans per
page and twelve in the multi-page range are required. Search rectangles are in
layout coordinates, not viewport coordinates: origin/scroll are removed before
comparison. Searches may scroll the viewer, so all search calls precede geometric
sampling. Single-line selection uses real mouse drag at ink mid-height; multi-page
selection uses an explicit DOM Range and is reported separately, not as drag.
