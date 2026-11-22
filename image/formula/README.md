# Formula vector objects

`layout_object(expression, size, glyph)` and
`layout_object_with_font(expression, size, font)` produce an independently
drawable BDF `obj` (BOBJ) part. Its left baseline is at `(0, 0)`; Y grows down.
Logical `width` is the advance, and `height` / `depth` bound glyph points
above and below the baseline. The encoded BBox encloses glyph and rule points
(with a small outward float32 margin); it can include unpainted areas of
overlapping contours. The object contains inline paths only, with no text,
embedded fonts, images or child objects.

```moonbit
let formula = @formula.layout_object("x^2+y_1", 32.0, supplied_glyph)
let writer = @core.DocumentWriter::new()
let hash = writer.add_part("obj", formula.bytes)
let (x, y, w, h) = @core.decode_object(formula.bytes).bbox
let page = @core.ObjectBuilder::new()
let part = page.add_object(hash, (
  Float::from_double(x), Float::from_double(y),
  Float::from_double(w), Float::from_double(h),
))
// A fixed page clips its outer bounds. Place the baseline inside that page.
page.use_object_at(part, 20.0F, 44.0F)
// Store page.encode() as an "obj" and use it as the body's layer.
```

- Supported input: ASCII letters and digits, binary `+`, `-`, and `=`, leading or
  post-`=` unary `-`, parenthesized groups `(...)`, `\frac{num}{den}`, and one
  `^` and/or `_` per operand in either order. A script takes one glyph or a braced
  expression; nested groups, scripts, and fractions are allowed up to four
  levels. ASCII whitespace is ignored. Everything else (including unknown
  commands and bare top-level `{...}` groups) is an error. Maximum input: 256
  code units, including whitespace.
- `size` is in BDF units, from 1 to 256 inclusive. Supply every requested glyph
  with a positive em advance in `[0.001, 4]` and closed contours (`move`,
  `line`, `quad`, `cubic`, and `close` only). Each path is bounded to 512 verbs,
  coordinates in `[-4, 4]`, and exact operand counts; degenerate zero-area
  contours are rejected while valid self-intersecting contours with nonzero
  filled area are accepted. The callback is invoked at most once for each
  distinct character in a call.
- `font_glyph_provider(font)` and `layout_object_with_font` extract outlines
  (TrueType `glyf` or OpenType `CFF`) and horizontal advances from a parsed
  `@sfnt.Font`, rejecting restricted-embedding or non-subsettable faces
  (`OS/2.fsType`).
- Scripts and fractions use 70% of the parent size per level, with fixed baseline
  offsets and a baseline-relative fraction bar. Advances and ink bounds are
  distinct: the API does not promise that arbitrary supplied glyph outlines
  don't overlap. No typeface is bundled or discovered.
  Converter integration (`convert/markdown`), PDF/image export, search/copy,
  radicals (`\sqrt`), large operators, stretchy delimiters, and OpenType `MATH`
  table metrics remain outside this scope.

The native vector object mirrors the representation of the fixed upstream
`image/formula.Layout.Object`. It is **not** a BDF `img` part. See
[verification](../../compat/formula/README.md) for the cross-reader and viewer
smoke test. The font metrics/spacing of upstream's actual MATH font are
not claimed to match the synthetic metrics in the V1 tests.
