# PDF conic gradient comparison

The two fixtures are generated from synthetic paths and colors; no external
document or font is needed. They compare a full rectangular conic fill and an
offset, quarter-turn rotated, clipped ordinary path with a different angle.
The pinned Go exporter is `shibukawa/bdf` commit
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`; its
`vector/pdfbdf/paint.go` has SHA-256
`b132847056face32a134f0e8ef5738c2331af405c63a6e6bb2063fef6a19b5f3`.

Build the oracle against a clean, local checkout of that commit, with its
already available Go dependencies. The verification requires Poppler
`pdftoppm`, Node.js and the repository's `pngjs` dev dependency.

```sh
PRODUCT_ROOT="$PWD"
# Set ORACLE and OUTPUT to distinct scratch paths; OUTPUT must not exist.
(
  cd "$PINNED_GO_CHECKOUT"
  test "$(git rev-parse HEAD)" = a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22
  GOPROXY=off GOTOOLCHAIN=local go build -p 2 -o "$ORACLE" "$PRODUCT_ROOT/compat/pdf_conic/oracle.go"
)
moon build -j 2 --target js compat/pdf_conic
node compat/pdf_conic/verify.mjs "$ORACLE" "$OUTPUT"
```

The check compares the emitted Type 4 shading dictionary and all 540 decoded
RGB vertex records (not PDF file bytes or compressed bytes). Poppler checks
exact RGB at selected axes, both sides of the seam, inside and outside the
clip, and a regular fill after restore; it does not claim full-image equality
on arbitrary transforms. The existing `compat/pdf_gradient` Poppler test
continues to cover axial and radial gradients.

This slice requires 2–64 finite, strictly ordered stops after sorting, both
endpoints, all stop alphas 255 and unmodified global alpha. It covers regular
rectangle and single-contour move/line/quadratic/cubic path fills within
the inscribed mesh. The regular fill rule is preserved; paths may end with
an explicit close or the usual implicit fill closure. Contours with a
small or cancelling signed area stay on the prior fallback, as do multiple
subpaths and nonrepresentable or ignored transforms. Signed area is not a
topology guarantee for arbitrary self-overlapping paths. At most 128 6,480-byte mesh streams are issued per
document. Stroke, text, placed/repeated paths, and out-of-scope input still
use the old fallback. No transparency-mask support is added.
