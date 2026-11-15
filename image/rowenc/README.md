# Streaming image rows

`new_tiff` writes an uncompressed, single-strip TIFF to a caller-provided
synchronous sink. It emits the header immediately and then one packed row at a
time; the sink controls output storage. `write_rows` accepts contiguous rows
in top-to-bottom order: four premultiplied RGBA bytes per pixel for `RGBA`,
one gray byte for `Gray`, or one gray byte thresholded at 128 for `Bilevel`.
The TIFF stores associated alpha for RGBA and min-is-black for gray and bilevel.

Call `close` after all declared rows are written. Invalid byte counts, too
many rows, incomplete images and sink errors are reported; after an error the
writer refuses further rows. Dimensions and the TIFF strip size are checked
before the header is emitted. The optional DPI defaults to 72. PNG output,
compression and indexed-palette inputs are not implemented in this package.

The TIFF layout and row packing are adapted from
[`shibukawa/bdf` at `a5e4d7a6`](https://github.com/shibukawa/bdf/tree/a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22/image/rowenc)
under the MIT license in `licenses/Shibukawa-bdf.txt`.
