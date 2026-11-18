# DOCX text justification parity slice

Reference: [shibukawa/bdf a5e4d7a6](https://github.com/shibukawa/bdf/blob/a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22/converter/internal/wordproc/inline.go#L354-L452), with [run emission](https://github.com/shibukawa/bdf/blob/a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22/converter/internal/wordproc/emit.go#L345-L423).

The shared Canvas renderer's `advance / measureText().width` correction also
exists upstream and is not removed. This slice changes the DOCX page converter's
inputs to that renderer: text-only, unscaled justified lines distribute space
into tracking and positional gaps rather than only enlarging glyph advance.

- ASCII word justification keeps its existing path.
- CJK-adjacent gaps use letter spacing; a Latin word before CJK keeps its natural
  width and receives a positional gap after the word.
- Distributed alignment includes single/final lines, with no gap after the final
  character. Trailing breakable spaces are not expanded.
- Run merging separates unequal tracking and preserves explicit positional gaps,
  including gaps smaller than the previous merge tolerance.
- Emphasis style boundaries are retained; tracked emphasis marks follow the
  distributed character cells. Existing square mark geometry is not replaced.
- Each nonzero tracking change is reset after drawing, preserving subsequent
  runs and objects. Source explicit horizontal scaling is not modified.

## Reproduction and limits

Using the repository's `compat/parity/fixtures/docx/basic.docx`, convert with both
`@bdfkit/convert-all@0.2.1` and the MoonBit native worker in the same Chromium
session. The `compat/parity/verify.mjs --case=docx/basic#default --dump` outputs can
be rendered through the same upstream `PageRenderer` to isolate converter output
from renderer differences. The single distributed Japanese paragraph now spans
the available width using tracking, not a stretched glyph run.

This is not full DOCX or fontset parity. Word/CJK automatic spacing, line metrics,
run highlighting, numbering/indentation, inline-image placement, field/object or
scaled/source-spaced/shadowed-text justification, vertical-section tracking, float reflow, and scroll-view justification remain
outside this slice. Existing rendering for unsupported lines is retained. The
broader [fontset issue](../issues/open/20261109-parity-fontset-metrics.md) remains open.
Canonical operation counts can increase as new TEXT_STYLE/reset and run boundaries
are emitted; a smaller positional diff count is not the acceptance criterion.
