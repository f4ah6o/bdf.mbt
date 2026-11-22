# RepeatXY PNG tiles in PDF export

This is the opaque rectangular subset, not general image pattern or SVG
support. Both axes repeat. The source must be a valid non-interlaced 8-bit
grayscale/RGB/RGBA PNG in a size-bounded identity BDF image part; RGBA is
accepted only if every alpha is 255. Explicit tRNS and separate transparency,
one-axis repeats, no-repeat, skew, and arbitrary contours keep the old output.

The bounds are 256 KiB of stored/input PNG, 256 by 256 pixels, 32 unique
tile-source attempts (including failed reads or decodes) and 128 unique PDF
patterns per document. The page-space tile lattice must be nonsingular and
at least 2 pt per cell axis. The repeat bound is 2,048 cells per fill with
a conservative allowance for phase and boundary cells. Placement accepts
ordinary positive rectangles and a single exact rectangular contour. Unit
global alpha and unskewed axis-aligned or quarter-turn transforms are
required. Unsupported cases use the same fallback and warnings as before.

Fixtures include a two-tone-per-axis asymmetric tile, a rotated and clipped
rectangular path, and a generated PowerPoint presentation. The presentation
runs through the normal PPTX converter, producing opaque pct5 as an 8×8 tile
at 0.75 scale and off-grid origin (37,73) pt. The test independently checks
the actual BDF tile, the output PDF matrix, Poppler's off-grid foreground and
background, and whether moving the origin by one point changes those pixels.
Ordinary image and crop operators use their existing separate image cache.

Compared with the fixed Go source `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`
(`vector/pdfbdf/paint.go` SHA-256
`b132847056face32a134f0e8ef5738c2331af405c63a6e6bb2063fef6a19b5f3`),
selected Poppler samples and the colored tiling pattern dictionary/cell
geometry are checked, not whole PDF compression or arbitrary-image equality.

```sh
PRODUCT_ROOT="$PWD"
# ORACLE and OUTPUT are separate scratch paths, and OUTPUT does not yet exist.
(
  cd "$PINNED_GO_CHECKOUT"
  test "$(git rev-parse HEAD)" = a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22
  GOPROXY=off GOTOOLCHAIN=local go build -p 2 -o "$ORACLE" "$PRODUCT_ROOT/compat/pdf_conic/oracle.go"
)
moon build -j 2 --target js compat/pdf_tile
node compat/pdf_tile/verify.mjs "$ORACLE" "$OUTPUT" "$BASELINE_JS"
```

For the direct-image regression check, `BASELINE_JS` is the JS `pdf_tile`
module built at product base `070a05336f719f4a49221a9bad9c5001c3ff8764`
in an isolated checkout with the same `compat/pdf_tile` harness copied over,
leaving the legacy exporter unchanged. The four mixed arms exercise IMAGE
before and after a tile fill and IMAGE_SUB before and after a tile fill, all
sharing the same image part. Each arm checks a live colored candidate pattern,
the actual PDF draw order and distinct ordinary/cropped operators, exact equality of the ordinary image dictionary and XObject stream, warnings,
and 400 Poppler pixels around the ordinary image. Two additional no-tile arms
(IMAGE only and IMAGE_SUB only) compare the entire legacy PDF byte for byte,
plus warnings. Omitting `BASELINE_JS` runs only the three Go/Poppler examples,
not any of the six old-exporter controls.
