# PDF export visual fixtures

These are regression references for the installed `bdf.mbt/pdf` API, not
claims of complete fidelity to an office application. `receipt-1.png` comes
from `site/form/samples/text-receipt.txt` and its JSON data with the bundled
M PLUS 1 Code font. `pages-1.png` and `pages-2.png` are the first two pages
of `form-pages.docx` and its JSON data with M PLUS 1p. The fonts and their
OFL license are in `site/form/fonts/`.

The references were inspected and captured from main `3c78c4b9` using the
release JS package and Poppler `pdftoppm` 26.05.0 at 72 dpi with text and
vector antialiasing disabled. The first page contains the heading and table;
the second checks the page break and continuation. Compare against these
images with:

```sh
BDF_PDF_VISUAL_REQUIRED=1 node plugin/tools/library-smoke.mjs
```

This requires Poppler's `pdftoppm` and previously built release bundles.
Without `BDF_PDF_VISUAL_REQUIRED=1`, the visual case is skipped if Poppler
is unavailable. The comparison checks dimensions, page count, and changed
pixels relative to visible ink. It allows a small rasterizer tolerance; it is
not a pixel-perfect proof of typographic or PDF conformance. When an intended
rendering change requires new references, review the rendered pages and the
diff before replacing the PNGs; do not update them merely to make a test pass.

## Reviewed legacy-color correction (2026-11-18)

The two `pages` references above retained blue text, but the unchanged source
DOCX has only `000000` / `444444` explicit text colors and white shading. The
filled BDF also contains only neutral text colors. A fresh package built from
main `9be8469b` and the independently frozen 13-PR candidate `142fc546` produce
byte-identical form BDFs **and PDFs** for this input. This is a stale reference
failure, not an integration runtime regression.

The correction does not copy pixels from either current PDF render. From the
old images at `057567dd1fe1936e886c9aed0fc2304b42fbe0d0`, it changes only the
blue channel of pixels with `r == g < 255 && b == 255` to `r`, leaving pixel
positions, red/green/alpha, all neutral pixels and dimensions unchanged.
Page 1 changes 4,078 channels and page 2 changes 974. An independent comparison
then found only 4 and 1 residual pixels respectively, within the **unchanged**
3% visible-ink tolerance. Receipt's reference is unchanged.

Reproduce/check deterministically, without a converter or renderer:

```sh
node plugin/test/fixtures/pdf-visual/repair-legacy.mjs        # byte check
node plugin/test/fixtures/pdf-visual/repair-legacy.mjs --write # explicit repair
```

The script pins both original PNG SHA256s and source DOCX/data SHA256s. It
rejects unrelated chromatic pixels or transparency rather than generalizing
this correction to future colored documents. The helper's positive and
negative tests run as part of the formal package smoke. No renderer output is
normalized. No tolerance is widened and no failing test is skipped.

A later PDF initial-state color fix is visible in history, but its direct causal
relationship to the old blue capture has not been established; it is not used
as the justification for this correction.
