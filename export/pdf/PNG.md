# PNG image export

The existing `write_bytes` / `write_document` API accepts bounded PNG image
parts, using the same hash cache, first-use smoothing, placement, clipping,
negative geometry, global alpha and child-object isolation as [JPEG](JPEG.md).
No decoder API is added. The parent PDF-export issue remains open.

## Accepted subset and limits

Only noninterlaced, 8-bit grayscale, RGB, grayscale-alpha, RGBA and indexed
palette PNGs are decoded. All five PNG row filters are supported. Palette
`tRNS`, grayscale transparency keys and RGB transparency keys produce alpha;
unspecified palette alpha entries are opaque. Palette indexes must be in range.

Input is limited to 64 MiB, pixels to 16 × 1024 × 1024, and the exact filtered
scanline length to 64 MiB. Dimensions and products are checked with division
before allocation. These are per-image limits, not a document-wide memory cap;
input, inflated data, two byte rows, output planes and compression buffers can
coexist. No allocation is based on unchecked dimension products.

The parser validates chunk lengths, names/reserved bits and every CRC, IHDR
first/unique, metadata order, palette and transparency sizes, contiguous IDAT,
and a zero-length final IEND with no trailing input. IDAT fragments form one
zlib stream. The core bounded inflater checks DEFLATE framing and Adler-32;
trailing or concatenated streams, excess output and short rows are rejected.
Unknown ancillary chunks are CRC-checked but not interpreted. Unknown critical
chunks, APNG, sub-8/16-bit depths and Adam7 are explicitly unsupported.

## Pixel and color policy

Pixel samples are straight (not premultiplied). Source color at alpha zero is
retained. Gray/GrayAlpha uses DeviceGray; RGB/RGBA/indexed uses DeviceRGB even
when all colors happen to be gray. Main planes are Flate-compressed 8-bit
samples. A nonopaque alpha plane becomes a same-size DeviceGray8 `/SMask` with
matching interpolation; all-opaque images omit the mask. Global alpha multiplies
the mask through the existing graphics state. No matte color is introduced.

This is not an ICC/color-managed exporter. `sRGB` and standard `gAMA=45455` are
accepted without a color-space conversion; other gamma, ICC, chromaticity and
HDR metadata are warned and omitted rather than silently misinterpreted.
PNG eXIf is parsed as bounded TIFF using the JPEG metadata validator: absent
orientation or orientation 1 is accepted, other orientations or malformed EXIF
are omitted. EXIF must precede IDAT. Animation is not flattened silently.

The pinned upstream PNG decoder/exporter supports a broader image set. This
subset intentionally differs: it preserves palette RGB samples exactly instead
of Go's palette-to-NRGBA rounding/zero-alpha color loss, and does not convert
RGB images to Gray merely because their samples match. Structural plane
comparisons therefore distinguish these declared differences from pixel errors.
When interpolation mixes transparent palette colors at a scaled edge, this
straight-color policy can also produce different edge pixels from upstream;
independent straight-color reference PDFs are checked separately from upstream
rendering, and both differences are reported.
Independent Go decode and Poppler verification live in
[compat/pdf_png](../../compat/pdf_png/README.md). No parity with the complete
upstream exporter or general-purpose PNG decoder is claimed.

## Verification snapshot

Code commit `ceb34798`: scoped JS / wasm-gc / native tests each pass 105/105,
including 89 independent Go-derived fixture cases. Whole-repository check, test
and build pass on all targets: JS 7194, wasm-gc 7109, native 7107 tests.
PNG 116 PDF cases and the existing JPEG 63 cases were regenerated and rendered
from this fixed code commit. Straight-reference pixel errors are all zero; the
declared upstream palette-interpolation difference is retained separately.
