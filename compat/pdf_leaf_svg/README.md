# Standalone leaf SVG images in PDF export

The PDF exporter rasterizes a limited kind of ordinary BDF IMAGE with its
existing RGB image and per-image grayscale alpha streams. It does not apply
SVG styling, fetch resources, or add general PDF soft-mask support.

Supported sources are UTF-8 SVG in an identity BDF image part, with the
ordinary unprefixed SVG namespace, positive unitless width and height from
1 to 128, and an optional whitespace-separated proportional viewBox. Flat
root-level rect and circle elements accept unitless decimal coordinates and
explicit opaque #RRGGBB fills. They draw in authored order over transparent
paper; coordinates outside the viewport are clipped. A normal XML 1.0
UTF-8 declaration can be present. Comments and other XML declarations,
namespace changes, links, entities, styling, nested groups, gradients, text,
strokes, rounded rects, unit suffixes and other elements or attributes are
not in this subset. An SVG compressed by the BDF container is also outside
this subset; the existing BDF writer may compress otherwise eligible SVG
source when it reaches 512 bytes.

The exporter accepts positive axis-aligned IMAGE geometry with the existing
page flip and a displayed scale of 1/8 to 8 points per source CSS pixel in
each direction. IMAGE_SUB and unsupported IMAGE placements are still omitted
with their previous warning. They do not become supported because a full
IMAGE of the same SVG was already rendered, nor can that rejection prevent
a later properly placed full IMAGE. Image parts continue to be retrieved
under the existing PDF contract; only the new SVG work is bounded below and
starts after inspecting the decoded bytes and manifest.

Limits: 32 KiB of identity bytes, 256 markup start/attribute indicators,
32 leaf shapes at depth at most two, bounded coordinates and viewport,
16 distinct SVG candidates including fallback entries, 262,144 pixels
per image and 1,048,576 per document. A separate per-document limit of
8,388,608 worst-case shape × subsample checks is charged before allocating
a raster. The raster is fixed at four device pixels per source CSS pixel
(ceiling per dimension), with 2×2 subsamples per device pixel; covered
samples are composited in source order. Direct PNG/JPEG image caches and the
RepeatXY tile resources are separate and do not consume this budget.

## Reproduce

Use the repository's supported Moon SDK, Node with the existing project
dependencies, and Poppler pdftoppm. Build the read-only Go oracle using the
fixed out-of-tree Go checkout at
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`; its
`vector/pdfbdf/image.go` uses `raster/imagebdf.SVGImage`.

```sh
PRODUCT_ROOT="$PWD"
(
  cd "$PINNED_GO_CHECKOUT"
  test "$(git rev-parse HEAD)" = a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22
  GOPROXY=off GOTOOLCHAIN=local go build -p 2 -o "$ORACLE" "$PRODUCT_ROOT/compat/pdf_conic/oracle.go"
)
moon build -j 2 --target js compat/pdf_leaf_svg
node compat/pdf_leaf_svg/verify.mjs "$ORACLE" "$NEW_OUTPUT" "$BASELINE_JS"
```

Use product base `08edb354e20b12a3e02b138777e4453133d59673` for
`BASELINE_JS`: use an isolated checkout and copy this harness's
`compat/pdf_leaf_svg` into it, then build the same JS package. Do not copy
any exporter code into the old checkout.

The neutral SVG is processed via the regular image converter, preserving
the nonzero-origin viewBox. The harness verifies the RGB XObject and the
grayscale alpha plane and seven interior/transparent points on a 288-dpi
Poppler render against the fixed Go exporter. The recorded acceptance rule
is exact Go/Moon equality at those points (within two PDF output channel
values of nominal colors) and a maximum one final pixel transition
difference on an isolated rect edge. It does not claim whole-raster edge
equivalence with Go's first-use SVG rasterizer. Two mixing orders verify
PNG/JPEG dictionaries, payloads, prior pixels, unaffected paint and
half-opacity reuse on the second page. Pure PNG/JPEG, pure crop/rotated
unsupported SVG, and unsupported leaf SVG compare entire PDFs and warnings
against the old exporter. For each of the two unsupported placements, the
harness also exercises both orders around a supported same-hash full IMAGE.

For the no-regression paint check, build `compat/pdf_gradient`,
`compat/pdf_conic` and `compat/pdf_tile` with `moon build -j 2 --target js`
at both roots. Copy only the current `compat/pdf_gradient/fixture.mbt`
(warning reporting harness, not runtime) into the old checkout before
building it. Obtain `pptx-off-grid.bdf` via the tile verifier's fixed Go
reproducer. Then run:

```sh
node compat/pdf_leaf_svg/verify-existing-paints.mjs "$PRODUCT_ROOT" "$BASELINE_ROOT" "$TILE_ORACLE_OUTPUT"
```

Checks nine axial/radial, two conic and seven RepeatXY controls for complete
old and new PDF bytes and warnings. It does not certify arbitrary SVG,
other image formats, or all of the parent PDF export issue.
