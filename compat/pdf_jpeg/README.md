# JPEG PDF independent acceptance fixtures

All JPEG images are synthetic 16×16 quadrants authored by this fixture generator;
no external photographs or image licenses are involved. Fixture code/assets use
the repository MIT license. Pillow 10.2.0 creates baseline RGB, baseline grayscale,
progressive RGB, Adobe RGB (`keep_rgb=True`), orientation-6 EXIF, CMYK, and deliberately truncated/non-JPEG
inputs. `fixtures/manifest.json` records the exact bytes. The quadrants distinguish
top/bottom and left/right; grayscale quadrants have four different intensities.

## Reproduce

```sh
python3 compat/pdf_jpeg/generate.py
python3 compat/pdf_jpeg/oracle.py /path/to/pinned/shibukawa-bdf
MOON_CORE_OVERRIDE=/path/to/matching/core moon build compat/pdf_jpeg --target js
node compat/pdf_jpeg/run.mjs /tmp/pdf-jpeg-acceptance
python3 compat/pdf_jpeg/verify.py /tmp/pdf-jpeg-acceptance
```

Required local tools: Python/Pillow, Go (measured with 1.25.5), Node, MoonBit,
Poppler `pdftoppm` and `pdfinfo`. The reference generation is offline. Compare
fixture SHA-256 before/after regeneration; Pillow/libjpeg changes can produce
new JPEG bytes, so review such updates rather than silently accepting them.

## Independent oracle and limits

`oracle.py` verifies SHA-256
`672bbd3fd1cc35500d7dc737b866341b0ce803be2e6c58e49320de385cf1e544`
for `vector/pdfbdf/image.go` at upstream commit
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`. It extracts the original
`jpegInfo` function and IMAGE_SUB matrix calculations, executes them with Go,
and writes `oracle.json`. The upstream MIT license is retained verbatim in
`UPSTREAM-LICENSE`.

This is **not execution of the complete upstream exporter**. That repository's
module requires Go 1.27 and a broad dependency graph, unlike the local Go 1.25.5
fixture environment. The extracted calculations and metadata are executed
unchanged; the minimal reference PDF writer is independently authored here.
Reference page geometry, transform matrices, clipping, alpha and sentinel marks
come from the explicit fixture design and upstream equations, never from the
candidate PDF. Both reference and candidate PDFs are rasterized by Poppler.
Every RGB channel of every 100×100 pixel is compared (tolerance 2/255), and
restored-state sentinel pixels are checked separately.

The 63 cases cover baseline RGB, grayscale, progressive JPEG, full IMAGE,
IMAGE_SUB crop, negative source/destination widths, negative destination height,
out-of-range source rectangle without clamping, 90° rotation, alpha, save/restore,
repeated image uses across two pages, first-use smoothing cache behavior,
failed-image warning deduplication, and zero source height. Additional cases
verify explicit Adobe RGB ColorTransform 0, default interpolation, saved/restored
interpolation on a different image hash, and Use/UseAt child-object alpha and
interpolation isolation. Gray+JFIF+Adobe0 metadata is also tested across all
ten placement cases. All original 39 cases remain unchanged. Structural checks
require exactly one image XObject for each supported case, matching dimensions,
8-bit color space, DCT filter, and byte-for-byte original JPEG stream, including
across both pages. Unsupported EXIF orientation, CMYK, truncation, non-JPEG and
missing parts require a warning and no image XObject, while the independent
sentinel remains rendered. The document must remain renderable.

The upstream `jpegInfo` accepts EXIF6 and truncated data at the header level;
this does **not** imply full upstream-export success or candidate acceptance.
Upstream decodes/orients EXIF and CMYK via a broader decoder fallback. This
incremental candidate deliberately warns/omits those formats and rejects a
truncated scan/EOI boundary rather than copying damaged streams. Differences
are explicitly retained in `oracle.json`; they are not hidden by changing
upstream expected values. No full JPEG entropy validator, PDF/A, color-profile,
print-production, browser, or general image decoder equivalence is claimed.

Generated PDFs/PNGs/results belong in the requested temporary output directory,
not in source control. The Moon-generated `pkg.generated.mbti` is also temporary.
