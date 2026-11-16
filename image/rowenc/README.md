# Streaming image rows

`new_png` and `new_tiff` write to a caller-provided synchronous sink. They
emit the header immediately and process rows in top-to-bottom order without
retaining the entire image. Each input row contains four premultiplied RGBA
bytes per pixel for `RGBA`, one gray byte per pixel for `Gray`, one gray byte
thresholded at 128 for `Bilevel`, or a black/white index (0 or 1) per pixel
for `BilevelIndexed`. Invalid indices are rejected. PNG unpremultiplies RGBA
and uses the PNG black/white palette; TIFF preserves associated alpha and
min-is-black samples. PNG compression levels 1–9 are supported; level 0
selects 6. PNG uses the None filter and does not reproduce upstream's byte
stream or parallel filtering. TIFF is uncompressed.

Call `close` after all declared rows are written. Invalid byte counts, too
many rows, incomplete images and sink errors are reported; after an error the
writer refuses further rows. Dimensions are checked before writing the header.
The optional DPI defaults to 72 for TIFF; PNG omits resolution when DPI is not
positive. The sink controls output storage, so a sink that retains all chunks
will still consume memory proportional to the output.

Run `moon test image/rowenc --target js`, `--target wasm-gc` and `--target native`
for row and lifecycle tests. After `moon build compat/rowenc --target js`, run
`npm run test:rowenc` to decode PNGs independently with pngjs and check pixels,
CRC and DPI.

The TIFF and PNG framing and row packing are adapted from
[`shibukawa/bdf` at `a5e4d7a6`](https://github.com/shibukawa/bdf/tree/a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22/image/rowenc)
under the MIT license in `licenses/Shibukawa-bdf.txt`.
