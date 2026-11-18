# PostScript export (bounded opaque subset)

`write(document, options~)` and `write_bytes(singleFileBytes, options~)` return
real Level3 PostScript bytes and page/font-program/warning counts. The library
never starts a process, accesses host fonts/files or sends a print job. Output
uses DSC page comments and ASCII-safe escaped strings; images use ASCIIHex data
rather than the upstream ASCII85/Flate packing. No PDF conversion subprocess is
involved.

The implementation follows fixed `shibukawa/bdf`
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`, `vector/psbdf` and its export pen
(MIT, `../../licenses/Shibukawa-bdf.txt`). Existing PDF image validation code is
copied into this package, not altered or made a new shared public API.

## Supported paths

- fixed/flow pages, selected view IDs and page indices, repeated pages and `-1`
  blank sheets after a selected page, role omission, explicit page-placement
  callback, grayscale colors, copies/collation/duplex/media/tray requests;
- all nine BDF path verbs, Canvas open/close semantics, cubic conversion of
  quadratics/arcs/rounded rectangles, fill/stroke/even-odd clips, line/dash state,
  bounded recursive Use/UseAt with child state/save-stack isolation;
- opaque linear/radial Level3 smooth shadings with noncoincident stops;
- opaque bounded 8-bit noninterlaced PNG variants already supported by the PDF
  validator and validated RGB/Gray JPEG DCT passthrough; full/cropped placement,
  negative geometry and smoothing. Gray RGB JPEG requires a decoder and is not
  silently emitted as color;
- explicit embedded TrueType/CFF/WOFF2 font programs or caller fallback bytes,
  size/tracking/advance/alignment/baseline. Opaque solid fills use bounded
  Type3 font resources; strokes and non-solid fills retain outline paths.
  `fonts` counts used font programs, not 256-glyph Type3 subfonts.
  This independent-character subset rejects unsupported shaping/RTL, missing
  glyphs, synthesized styles and fonts whose embedding permissions prohibit the
  outline use. It does not replace missing characters with `.notdef` silently.

No host font search, kerning/shaping engine, general image/SVG decoder, raster
flattening or transparency compositor is added. Printer features use guarded
`setpagedevice` requests, but no physical printer behavior has been tested.

## Unsupported semantics are explicit

The default `Reject` policy raises on unsupported drawing; no partial output is
returned. `OmitWithWarnings` is an **explicit lossy diagnostic option**, not a
fidelity guarantee: affected draws or entire composited groups are omitted and
reported. This includes partial alpha, non-source-over blends, shadows, filters,
soft masks, pattern/conic paints, transparent images, unsupported fonts and
unsupported image variants. A soft mask is discovered before its group's first
draw, so the preceding content is not emitted unmasked. Normal groups reset the
appropriate graphics state, and group/mask boundaries cannot pop a parent save.
Unknown nonvisual extension/mark/link metadata does not draw and is ignored.

The full upstream demo contains features requiring raster flattening. Its
opt-in diagnostic output can be rendered, but omitted regions are **not** parity
passes and do not establish full upstream fixture support. The original port
issue remains open while required flattening/coverage work is outstanding.

## Safety / intentional boundaries

Options cap output (default64MiB, maximum128MiB) and expanded instruction work
(default1,048,576, maximum4,194,304). Recursion is at most64, combined group/mask
nesting64, saves256 per object, pages1024, sheet dimensions32768pt. Per-object
input16MiB and instruction bytes1MiB, compiled instruction cache1,048,576,
object cache4096, aggregate image/object/path input cache64MiB. Paths at most
65,536 verbs; external collections65,536 entries. Images use bounded PNG
inflation/CRC/order/metadata validation and strict JPEG metadata validation.
Font/run/outline caches have separate bounds in `text.mbt`.

Nonfinite or >1e12 numeric operands, singular/tiny-determinant transforms,
invalid ranges, malformed references, unbalanced stacks and budget exhaustion
fail rather than producing invalid PostScript or silently truncating content.
These are implementation restrictions, not claims that all finite BDF geometry
is supported. Core decompression limits still apply before package-level part
checks; this is not a universal hostile-input resource sandbox.

Title/media strings encode UTF-8 bytes with PostScript escaping; arbitrary font
names are never executable tokens. Stroke glyph coordinates are transformed into user
space rather than altering the CTM, preserving stroke widths. Solid fills use
font-unit outline coordinates and Type3 cache devices with explicit advances.
Resources are shared across pages, split into banks of at most 256 glyphs, and
count toward the same total output budget. Failed runs do not register partial
Type3 resources.

## Fixed comparison evidence

The independent pinned-Go comparison uses identical synthetic BDF bytes and
Ghostscript 10.02.1 at 72 dpi with text/graphics antialiasing 4. Opaque paths,
gradients and PNG placement/crop have exact RGB and gray pixels. TTF, WOFF2 and
CFF-present solid fills now use Type3 resources. The earlier outline-only fill
differences (256, 495 and 594 pixels) are eliminated in both RGB and gray.
The fixed comparison also covers 300 distinct glyphs reused across two pages
and explicit fallback: 14 successful PS outputs / 15 rendered pages match all
pixels without tolerance changes. Missing glyphs without fallback still fail;
this intentional policy differs from upstream's silent `.notdef` substitution.
This finite synthetic set is not a general typography or full-demo parity claim.

The tiny nonzero matrix fix intentionally preserves a scale that fixed Go rounds
to zero: its synthetic rectangle remains visible here. This is recorded as an
upstream numeric-rounding limitation, not an exact-oracle pass. Grayscale uses
the fixed PostScript luma coefficients .299/.587/.114 for paints and PNG pixels.
See [the independent probe](../../compat/postscript/README.md) and the original
[open issue](../../issues/open/20261109-vector-psbdf.md) for scope and residuals.

### Magnified Type3 placement and output budgets

When the current transform magnifies coordinates, Type3 font matrices, starting
positions and `xshow` displacements retain their full representable precision.
The pinned Go formatter rounds them to six/four decimals, which can collapse
visible spacing after large scaling. Native-scale fixed fixtures retain their
existing formatting; magnified cases intentionally avoid that upstream limit.
The regression `Scale(1000000,1)` / `advance=0.00008` places the second synthetic
A at x=40 and matches the direct-outline control in Ghostscript at 72 dpi.
Type3 definitions exceeding `max_output_bytes` raise the same public
`PostScriptError.Limit("PostScript output bytes")` as page-body overflow.

### Review corrections and deliberate upstream differences

Opaque groups now clip to the transformed group rectangle's axis-aligned bounds
in vector page space. The fixed Go opaque-group path does not apply that clip;
the bounded temporary-surface interpretation follows BDF/Canvas instead. Pixel
rounding of an actual browser offscreen surface is not emulated at every DPI.
Negative source and destination image extents are independently normalized,
matching Canvas growth without mirroring. Fixed Go retains signed matrices for
those cases, so their outputs intentionally differ. Positive-extent fixtures
remain on the exact-oracle comparison path.

Omitted-only text does not increment the reported written-font count. Grayscale
comparison is reproducible with the `--gray` flag on both published runners.
