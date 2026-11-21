# Fixed-fit Word table progressive preview

This is a narrow Worker opt-in for the unselected, default two-view (both)
preview. It does not change the existing MoonBit preview entry point, any
JavaScript messages, or fallback decisions for other preview modes. It accepts
one later table with one exact-height, unsplittable row, one or two fixed dxa
columns whose widths agree with their cells, and one ASCII literal run per cell. The existing fixed-page
layout still emits the table. Opening checks conservative fit from measurements
only, and the existing batch writer still returns the complete Word document.

Use an exact candidate JS Worker, an unchanged preceding baseline Worker, the
viewer and renderer from a retained build incorporating the established
`docxBoth` protocol, and local Playwright Chromium:

```sh
moon build -j 2 native_converter_worker --target js --release
node compat/viewer/docx/fixed-table-test.mjs \
  _build/js/release/build/native_converter_worker/native_converter_worker.js \
  /path/to/verified/baseline/native_converter_worker.js \
  /path/to/verified/pages /path/to/new-evidence-directory fixed-two --benchmark
```

The tests generate their synthetic Office files locally with Python's standard
library and do not require fonts or network access. They instrument precisely
one compiled entry each for table flow, cell layout and actual row drawing, leaving
the Worker response timing alone. A shared counter orders the first opaque ink
in the genuine visible page-1 canvas before those page-2 actions. They also
verify the page-2 table pixels, native Viewer search, standalone partial page
text, byte-identical final pages/scroll versus baseline, and matching warnings.
The default command mode (omit `fixed-two --benchmark`) keeps the original
one-cell control. The two-cell fixture uses unequal 1321/1680 twip columns.
It samples visible ink in both cell regions below the leading paragraph,
checks each cell's search and partial/final text index, and includes left
and right wrapping, width mismatches, row-height/position, merge, and
out-of-scope view controls.

With `--benchmark`, use the exact #268 Worker (progressive one-cell but
batch two-cell) as the baseline and the same unchanged viewer/renderer for
both. After two warm-up rounds, eight alternating paired rounds measure
the Worker Open round trip and the separate Viewer visible first ink for
each small synthetic fixture. The runner emits raw samples, paired differences,
median and min/max. This is not a full-document performance estimate. The existing official Word progressive suite and Phase 12
provide independent broader regressions; this test is not a full CI suite.
