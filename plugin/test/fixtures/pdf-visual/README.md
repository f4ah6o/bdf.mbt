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
