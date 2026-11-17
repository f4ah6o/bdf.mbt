# Independent PNG / PDF soft-mask oracle

The PNGs are self-authored 8×8 synthetic patterns, built from chunks and filtered
scanlines with Python's standard `struct`/`zlib`, not the candidate encoder.
`fixtures/manifest.json` pins each file by SHA-256 and independently declares
whether it is within this increment's supported subset. No external image
assets are used; synthetic assets and fixture code use the repository license.

## Reproduce

```sh
python3 compat/pdf_png/generate.py
python3 compat/pdf_png/oracle.py /path/to/pinned/shibukawa-bdf
python3 export/pdf/generate_png_tests.py
MOON_CORE_OVERRIDE=/path/to/matching/core moon build compat/pdf_png --target js
node compat/pdf_png/run.mjs /tmp/pdf-png-acceptance
python3 compat/pdf_png/verify.py /tmp/pdf-png-acceptance
```

Requires local Python/Pillow, Go 1.25.5, Node, MoonBit and Poppler
(`pdftoppm`/`pdfinfo`; measured version 24.02.0). Oracle execution is offline.
The generator refuses a different pinned Go version or PNG decoder source hash.
Compare fixture files, manifest, oracle and sources metadata after regeneration.
The additional generator creates the fixed cross-target white-box tests from
PNG bytes and Go straight-plane expectations, normalizing only Gray/RGB channel
representation.
Temporary PDFs, PNG renders and verification reports belong in the output
directory, not source control.

## Oracle provenance

`oracle.py` checks SHA-256 of upstream `vector/pdfbdf/image.go` at commit
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22` and extracts the unchanged `pixels`,
`parms` and `unfilter` routines. Go's standard `image/png` decodes the inputs.
The extracted code runs against a minimal stream-recording writer with
compression disabled. `sources.json` records source/toolchain hashes. The
upstream MIT license and Go BSD license are retained as `UPSTREAM-LICENSE`
and `GO-LICENSE`.

This is not execution of the entire upstream exporter. Its Go 1.27 module and
broad dependencies are not needed for this standalone Go 1.25.5 harness.
A separately authored minimal PDF writer renders those oracle planes using
explicit fixture geometry. Both candidate and reference PDFs are rasterized
by Poppler, comparing every RGB channel of every 100×100 pixel (tolerance 2).
The expected planes and reference PDF never use candidate output.

### Straight-alpha compatibility difference

Two independently obtained expectations are preserved:

- `streams` follows upstream `decoded`: non-NRGBA images are converted with
  `draw.Draw` before `pixels`. Paletted transparent RGB is thereby blackened,
  and partial-alpha RGB can be rounded through a premultiplied representation.
- `straight_streams` uses Go's decoded colors converted directly through
  `color.NRGBAModel`/`SetNRGBA`, retaining straight alpha before the same `pixels`
  routine. This is the candidate's intentional straight-alpha contract.

Both references are rendered. The strict pixel assertion uses the straight
reference; `upstream_pixel_max_error` records the original upstream comparison
rather than concealing differences. Measured: straight comparison is exact
(maximum difference 0) in all supported cases. The original upstream conversion
has maximum difference 30 for the small repeated indexed image
`indexed-filter4-7`, caused by transparent-color differences at resampled edges.
All other original-upstream comparisons are within 2. This is **not claimed as
full pixel equivalence to the original Go exporter**.

The candidate also keeps RGB/indexed planes as RGB rather than automatically
choosing grayscale solely from their decoded values. Cross-target white-box
adapters may expand Go grayscale expectations to three identical channels to
compare the same colors; they must not obtain expected values from candidate
output.

## Coverage

89 PNG inputs: 60 supported, 29 intentionally rejected. 116 PDF cases cover:

- 8-bit noninterlaced Gray/RGB/indexed/GrayAlpha/RGBA, each of all five filters;
  additional varied samples exercise bytes-per-pixel 1/2/3/4, row boundaries,
  wraparound, and Paeth choices.
- Alpha zero/partial/opaque, nonzero transparent RGB, palette tRNS and default
  opaque entries after short tRNS; Gray/RGB tRNS exact keys.
- Full images, crop, negative source/destination sizes, out-of-range crop,
  rotation, alpha over a yellow background, save/restore, zero source height,
  two-page resource deduplication, first-use interpolation and a green sentinel.
- Exact unpremultiplied color and alpha stream bytes, dimensions/color space,
  8-bit planes, SMask references, no redundant mask for fully opaque input.
- Adjacent and bytewise split IDAT (including empty chunks and split zlib
  header/checksum), allowed sRGB/gAMA45455/unknown ancillary, raw TIFF EXIF1.
- CRC (including unknown ancillary), order, missing/truncated data, invalid
  filter, palette index/length/alpha bounds, noncontiguous IDAT, extra/short
  inflated data, concatenated zlib, trailing bytes, dimensions and expansion
  bounds. The compact expansion probe inflates to 1 MiB although the dimensions
  authorize only 200 scanline bytes; it is not an exact 64 MiB-limit benchmark.
- Valid Go-decodable sub-byte, 16-bit and Adam7 files are explicitly unsupported,
  as are APNG, ICC/chromaticity/nonstandard gamma and rotated EXIF.

`oversize.png` is intentionally not passed to Go decoding, to avoid a huge
allocation; its declared dimensions exceed the candidate's pixel bound. This
single safety skip is recorded explicitly in oracle JSON, while the candidate
still must warn and emit no image. Go may accept other inputs rejected by the
stricter candidate (e.g. palette bounds, tRNS high bytes, trailing bytes or
unsupported metadata); their Go results are retained. Every rejected candidate
must leave a renderable PDF with no image XObject and an explicit warning.

No general image-decoder, color-management, PDF/A or browser equivalence is
claimed. The existing JPEG 63-case acceptance suite is maintained separately.
