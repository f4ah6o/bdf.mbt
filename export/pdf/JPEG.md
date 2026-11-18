# JPEG image export

`write_bytes` and `write_document` now draw BDF IMAGE and IMAGE_SUB references
whose parts contain supported JPEG data. The public API is unchanged. The
original JPEG bytes are embedded without recompression in a PDF image XObject
with `/DCTDecode`, `/BitsPerComponent 8`, and `/DeviceRGB` or `/DeviceGray`.

Accepted frames use 8-bit Huffman baseline, extended sequential or progressive
coding (SOF C0/C1/C2), with one or three components and positive dimensions.
The parser checks segment bounds, component identifiers/sampling, quantization
and Huffman table structure, scan selectors and spectral fields, scan framing
and a final EOI. It does not decode or validate the entropy-coded pixel values;
this is **not an image sanitizer or a guarantee that every accepted stream is
fully decodable**. No pixel allocation is derived from untrusted dimensions.
Metadata and scan traversal is bounded by the supplied byte length.

EXIF TIFF directory offsets/counts are bounded within their APP1 segment.
Missing orientation or orientation 1 is accepted; other orientation values,
malformed EXIF directories and conflicting orientation entries are warned and
omitted instead of drawing a wrongly oriented image. Adobe RGB/YCbCr transform
metadata and RGB component identifiers are reflected in `/ColorTransform`;
JFIF selects YCbCr for three-component images. Contradictory RGB
JFIF/Adobe-RGB declarations are omitted; grayscale Adobe transform 0 does
not request an RGB color transform.
CMYK/YCCK, non-8-bit, arithmetic/lossless/hierarchical coding and malformed or
truncated streams are not decoded as a fallback.

Image XObjects are cached by BDF part hash across pages and nested objects.
A failed/missing part is also cached, so it emits one warning rather than one
per use. As in the pinned upstream, smoothing is taken from the **first use**
of a hash; later smoothing changes do not create another XObject. Smoothing is
on by default and follows save/restore. `/Interpolate true` is emitted only
for a first use with smoothing enabled; the quality hint is not implemented.

Placement uses the upstream y-flipped PDF image-unit transform. IMAGE_SUB
clips to the destination rectangle and scales/translates the complete image
from pixel source coordinates. Negative source/destination sizes and
out-of-range source rectangles retain upstream behavior. Zero destination
sizes are no-ops before loading the part. Zero source sizes are no-ops after
loading/caching the part. Each draw's clip, alpha and image matrix are enclosed
in q/Q; only global alpha applies, not the fill-color alpha. Parent transforms
and clips are preserved, including child-object save/restore isolation.

Non-finite image/crop/alpha values and overflowing placements are omitted with
warnings. Non-finite/overflowing Transform, Translate and Scale commands are
ignored with warnings; non-finite UseAt placements omit that child object.
These guards prevent those commands from emitting invalid PDF numeric syntax;
they do not claim to validate every unrelated drawing command in a document.

## Upstream and scope

The placement/cache semantics follow fixed `shibukawa/bdf`
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`, `vector/pdfbdf/image.go`.
Its JPEG sniff returns immediately at SOF and its EXIF helper defaults malformed
metadata to orientation 1. This implementation intentionally rejects more
malformed/ambiguous metadata, checks scans/EOI, rejects trailing bytes after
EOI and does not decode unsupported cases. Explicit color-transform handling
and finite-number guards are also documented differences, not hidden parity
claims. Source attribution is retained in [Shibukawa BDF MIT](../../licenses/Shibukawa-bdf.txt).

PNG and alpha soft masks are covered separately in [PNG export](PNG.md).
SVG rasterization, other decoders, shadows and image filters are not added. Unsupported image parts retain explicit warnings; the
parent PDF exporter issue stays open.

[Independent synthetic verification](../../compat/pdf_jpeg/README.md) compares
exact embedded DCT streams and Poppler-rendered pixels with independently
constructed PDFs based on the fixed Go header/crop routines. It does not claim
to execute the entire upstream exporter. Standalone three-target tests include
all byte truncations and metadata mutations, EXIF endian/offset cases, cache,
crop, alpha and finite-number behavior.

## Verification snapshot

Code commit `c6671360`: scoped tests pass 14/14 on JS, wasm-gc and native.
Whole-repository check/test/build pass on all three targets; test totals are
JS 7103, wasm-gc 7018 and native 7016. The 63 independent PDF cases were
regenerated at this commit and all pass with maximum pixel channel error 0.
