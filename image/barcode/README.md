# Barcode: linear subset

This package currently implements **EAN-13 (JAN), EAN-8, UPC-A, UPC-E, MSI, Code 39, Code 93, Code 128, GS1-128,
ITF, ITF-14 and NW-7 (Codabar)**, as a slice of
upstream `image/barcode`, plus Code 93/basic/full-ASCII and the UPC-E/MSI APIs extending existing PDFMe formats. `encode` returns a linear symbol with `text`,
`width`, `height`, `at`, and `rects` accessors. `path` and `object` create a
scalable BDF drawing; the bounds include the quiet zone. Other symbologies
are not implemented here. PDFMe shares the encoder for compatible Code 39,
Code 128 and EAN/UPC inputs and retains its existing handling for the rest.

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
`quiet` overrides both sides and is capped at 64. Their paths include
human-readable digits as font-independent outlines; pass `no_text=true` to
omit them. The outlines derive from M PLUS 1p and are covered by
`licenses/MPLUS-OFL.txt`.

`Symbol::mark` returns a BDF BARCODE mark payload and `Symbol::fill` adds
that mark followed by a filled path to an existing object, using its current
fill color. The mark contains the encoded text as plain JSON and records the
`no_text` option.
`Symbol::object` continues to create a drawing without a mark, matching the
upstream object helper. A marked box must have positive width and height.
`parse_mark` reads marks for the implemented formats, and `Mark::symbol`
recreates their modules and drawing options. MARK payloads are limited
to 16,640 UTF-8 bytes, including JSON escaping; generating a larger payload
returns an error before changing the object.

Drawing coordinates and dimensions must be finite; negative dimensions are
rejected (upstream permits them), while zero dimensions produce a degenerate
object. A positive width is rejected if float32 division underflows the module
width to zero, avoiding an invisible drawing. An EAN/UPC drawing with digits
is also rejected if its digit scale underflows.

The object contains black vector bars over a transparent background and does
not need a font resource. **The bars encode the payload and can be decoded**. Treat generated BDF data according to the sensitivity of the input.

Code 39 framing and pattern tables are adapted from
[`shibukawa/bdf` at `a5e4d7a6`](https://github.com/shibukawa/bdf/tree/a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22/image/barcode),
under the MIT license reproduced in `licenses/Shibukawa-bdf.txt`.

## Code 93

`code93` accepts digits, uppercase A–Z and `- . space $ / + %`, without case
conversion or trimming. Empty input, lowercase, `*`, control and non-ASCII
characters are rejected. Full ASCII is available only through the explicit
`code93-full-ascii` format.
It adds the C checksum with weights 1–20 and the K checksum (including C) with
weights 1–15, then the stop pattern and termination bar. The common 8192-byte
input bound applies. Quiet zones follow Code 39's ten-module default, negative
suppression and positive cap at 64. Paths, objects and BARCODE marks use the
existing shared machinery; no readable label is generated.

`encode("code93-full-ascii", text)` accepts all ASCII bytes 0–127, including
control characters and lowercase. Non-ASCII and empty inputs are rejected. The
8192-byte input limit applies before expansion; a character can expand to two
symbols. C and K are computed over the expanded symbols. The original text is
retained, and BARCODE marks use the distinct `code93-full-ascii` kind so
`parse_mark(...).symbol()` reconstructs the same modules, subject to the
existing mark payload size limit (JSON escaping can exceed it). Consumers that
only understand basic `code93` cannot recreate this extension. This mode does
not change PDFMe's behavior.

The pattern table was reused from this repository's existing PDFMe encoder.
Its values and C/K rules were independently checked against ZXing
[`Code93Reader`](https://github.com/zxing/zxing/blob/cbc6f347928ffc3daf1990c8670e09b7d3ab8a63/core/src/main/java/com/google/zxing/oned/Code93Reader.java)
and [`Code93Writer`](https://github.com/zxing/zxing/blob/cbc6f347928ffc3daf1990c8670e09b7d3ab8a63/core/src/main/java/com/google/zxing/oned/Code93Writer.java).
The basic-mode fixed rows were calculated from the integer patterns and weighted
sums. The full-ASCII fixed rows come from this implementation and were
independently decoded (including checksum verification) by `@zxing/library`
0.21.3; `scripts/verify-code93-oracle.cjs` reproduces that check. This is not a
claim of full ZXing or upstream BDF parity; ZXing has a different input-length
policy.

PDFMe retains its historical uppercase conversion, per-module rectangle output,
and K checksum behavior (weights through 20). It selects the shared symbol only
when every module matches, otherwise keeping its original output. In particular,
long payloads can differ from standard Code 93; this change does not silently
correct existing PDFMe documents. ITF and NW-7 reuse remains separate because
their legacy ratios/guard patterns differ from the shared encoders.

Pinned BDF upstream `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`
[`Kinds`](https://github.com/shibukawa/bdf/blob/a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22/image/barcode/barcode.go)
does not list Code 93. This addition extends the common encoder for an existing
PDFMe format; it is not a port of an upstream Code 93 implementation.


## UPC-E and MSI (no checksum)

`upce` (also `UPC-E`) accepts exactly 6, 7 or 8 ASCII digits, without trimming:

- 6 digits are the compressed body with implicit number system 0.
- 7 digits are number system 0/1 plus the six-digit body; the expanded UPC-A check digit is computed.
- 8 digits also supply the check digit, which must be correct.

`text()` and MARK text contain the normalized 8-digit form. Number-system 1 uses the inverse parity of number-system 0. Every final-body-digit expansion branch is supported. Like the pinned BWIPP oracle, this implementation does not impose an additional canonical-compression restriction on representable bodies. Strict here means ASCII, length, number system and checksum validation, not a new canonicalization policy. Default quiet zones are 9 modules left and 7 right, following [GS1 quiet-zone guidance](https://gs1.se/en/guides/how-to-guides/size-guide/); negative quiet removes them and a positive value sets both sides, capped at 64. UPC-E's default path includes the same centered M PLUS digit outlines/layout policy as existing EAN/UPC-A. `no_text=true` emits bars only; both modes survive MARK roundtrip. This extends the existing drawing policy, not a claim that a separate upstream UPC-E visual layout was ported.

`msi` encodes nonempty ASCII digits unchanged, with **no checksum**. It is not MSI Mod10/Mod11/Mod1010. The default quiet margin is 10 modules per side, with the same negative/positive overrides. It is bars-only; `no_text` is retained in MARK but does not add a new text layout. A nonempty MSI MARK `level` is rejected by `Mark::symbol`, rather than silently interpreting a requested checksum mode as no-checksum. MAX_TEXT remains 8192 bytes; maximum no-quiet MSI width is 98,311 modules.

Independent bwip-js 4.7.0/BWIPP module rows, exact package/source fingerprints, license notices and regeneration scripts are in [compat/barcode/upce-msi](../../compat/barcode/upce-msi/README.md). There are 400 UPC-E rows covering NS0/1, all expansion branches/check digits, plus 18 MSI rows. BWIPP requires 7/8 UPC-E digits, so the six-digit shorthand uses an explicit NS0-prefix adapter. BWIPP's trailing-space UPC-E addon parser and empty-MSI framing behavior are intentionally not accepted by the shared API.

The pinned BDF upstream `a5e4d7a6` has neither format in `image/barcode`; these are shared API extensions, not an upstream migration claim. PDFMe preserves its original inputs, errors, per-module rectangles and BDF bytes. It delegates only when **every** module agrees with the standard symbol, not merely the width. NS1 with valid check and MSI digits 0–7 have actual shared cases. Existing PDFMe bugs remain on fallback: UPC-E NS0 parity is inverted, supplied checks are not validated, and MSI digits 8/9 have an incorrect pattern. These outputs are preserved for compatibility, not endorsed as correct. Fixing legacy output requires a separate compatibility decision, as does the existing Code93 long-input K20 issue.

At runtime commit `29eef1c5`, focused image/barcode + form/pdfme tests pass 502 cases on each JS/wasm-gc/native target. Full repository check/test/build succeeds on all three targets (tests 7686/7598/7596 respectively). Independent acceptance repeats focused tests and checks all 418 oracle rows and 15 pre-change PDFMe BDF hashes. Distribution/browser/release gates are not claimed here.
