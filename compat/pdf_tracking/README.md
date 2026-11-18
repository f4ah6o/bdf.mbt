# PDF character-spacing compatibility

`TEXT_STYLE.spacing` is PDF character spacing (`Tc`) for ordinary text runs.
The reference behavior is `vector/pdfbdf/content.go` (OpTextStyle) and
`vector/pdfbdf/text.go` (glyphText) at upstream `shibukawa/bdf` commit
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`.
This fixture does not execute the complete upstream exporter.

```sh
moon test export/pdf --target js
moon test export/pdf --target wasm-gc
moon test export/pdf --target native
moon build compat/pdf_tracking --target js
node compat/pdf_tracking/verify.mjs
```

Requires Node with the repository's `pngjs` dependency, Poppler `pdftoppm`, and
the existing bundled `site/form/fonts/MPLUS1p-Regular.ttf`. No additional font
is downloaded or redistributed. Output goes to `_scratch/pdf-tracking/pixels`.

Eighteen cases compare complete Poppler renders at 144 dpi against independently
specified, separately positioned glyphs with zero spacing. Expected positions
are fixed fixture geometry, not extracted from candidate output. Both PDFs
use the same exporter for font embedding and drawing, so this is an independent
spacing/placement oracle, not an independent font-embedding implementation.
Cases cover positive, negative and zero spacing, reset, save/restore, transform,
stroke, right/center alignment, and the existing fixed-cell form contract.
Additional cases cover fixed-cell standard-font fallback and zero advance,
NaN, both infinities, huge positive/negative values, and tiny exponent values.
Invalid or extreme (`abs > 1,000,000` pt) spacing is ignored, not allowed to
poison the PDF stream. Values below 1e-6 pt follow the existing number helper
and become zero; accepted exponent notation is expanded to PDF decimal form.
The negative cases also require error-free Poppler text extraction retaining
both the affected and the following run.
Every pixel must match exactly and each case must contain visible ink.
Fixed-cell output must also remain byte-identical with and without tracking.
MoonBit tests check ordinary zero-spacing byte compatibility and state isolation.

An optional argument accepts the synthetic DOCX-converted BDF containing
`漢字。` at x = 36 / 76 / 116 points:

```sh
node compat/pdf_tracking/verify.mjs \
  _scratch/text-parity/synthetic/canonical/docx_tracking_default.moon.bdf
```

This additionally exports that actual converter result, renders it, and checks
those three glyph positions using independent `pdftotext -bbox` extraction.
The input is a task-generated artifact, not required for the default fixture.

The change intentionally does not redesign shaping, baseline, direction,
font selection, advance-based horizontal scaling, or fixed-cell layout.
Nonzero spacing is scoped with PDF q/Q to prevent leaking persistent Tc into
later untracked or grid text; zero-spacing streams retain their previous bytes.
