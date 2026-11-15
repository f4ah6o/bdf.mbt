# Barcode: linear subset

This package currently implements **EAN-13 (JAN), EAN-8, UPC-A, Code 39, Code 128, GS1-128,
ITF, ITF-14 and NW-7 (Codabar)**, as a slice of
upstream `image/barcode`. `encode` returns a linear symbol with `text`,
`width`, `height`, `at`, and `rects` accessors. `path` and `object` create a
scalable BDF drawing; the bounds include the quiet zone. Other symbologies,
the PNG/TIFF row writer and use by `form/pdfme` are
not implemented here. The PDFMe barcode path and its input rules are unchanged.

For Code 39, `quiet=0` uses ten quiet modules at each side, a negative value
omits the quiet zone, and a positive value is capped at 64. An optional leading or
trailing `*` is treated as a start/stop marker; an empty payload or an internal
`*` is invalid. Payloads are case-sensitive: lowercase and non-ASCII inputs are
rejected, as is text exceeding 8192 UTF-8 bytes. No optional Code 39 check
character (Mod-43) is added or verified; supplied data characters are encoded
unchanged. ITF uses two modules per quiet unit, pads odd-length digit input
with a leading zero, and accepts surrounding whitespace. ITF-14 accepts 13
digits and adds the check digit, or validates a supplied 14th digit. Other
non-digit ITF inputs are rejected. NW-7 accepts digits and `- $ : / . +`,
ignores surrounding whitespace, and uses A–D as start/stop guards; when both
guards are absent it adds A at each end. A guard appearing inside the data is
invalid. Symbology names are normalized incrementally, without
allocating a copy proportional to the input length.

Code 128 accepts ASCII, including control characters, and switches among code
sets A, B and C. GS1-128 accepts parenthesized application identifiers or raw
ASCII with a group separator (U+001D); `ean128` is an alias. As in the pinned
upstream encoder, the parenthesized form checks the identifier syntax and
nonempty data but does not validate every GS1 field's length or content.

EAN-13, EAN-8 and UPC-A accept the complete GTIN or the digits without its
check digit, which is added automatically. An incorrect supplied check digit
is rejected. Their standard quiet zones differ by format; an explicit positive
`quiet` overrides both sides and is capped at 64. Unlike upstream's default
EAN/UPC drawings, these BDF paths and objects do **not** include human-readable
digits. Applications that need those digits must draw them separately.

`Symbol::mark` returns a BDF BARCODE mark payload and `Symbol::fill` adds
that mark followed by a filled path to an existing object, using its current
fill color. The mark contains the encoded text as plain JSON. EAN/UPC marks
set `noText: true` because their current paths omit the readable digits.
`Symbol::object` continues to create a drawing without a mark, matching the
upstream object helper. A marked box must have positive width and height.
`parse_mark` reads marks for the implemented formats, and `Mark::symbol`
recreates their modules. Marks that request EAN/UPC readable digits cannot be
recreated until those digit paths are implemented. MARK payloads are limited
to 16,640 UTF-8 bytes, including JSON escaping; generating a larger payload
returns an error before changing the object.

Drawing coordinates and dimensions must be finite; negative dimensions are
rejected (upstream permits them), while zero dimensions produce a degenerate
object. A positive width is rejected if float32 division underflows the module
width to zero, avoiding an invisible drawing.

The object contains black vector bars over a transparent background. It adds
no readable text or font, but **the bars encode the payload and can be
decoded**. Treat generated BDF data according to the sensitivity of the input.

Code 39 framing and pattern tables are adapted from
[`shibukawa/bdf` at `a5e4d7a6`](https://github.com/shibukawa/bdf/tree/a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22/image/barcode),
under the MIT license reproduced in `licenses/Shibukawa-bdf.txt`.
