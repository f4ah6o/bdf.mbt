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

- Supported input: ASCII letters and digits, `,`, `.`, binary `+`, `-`, `=`, `<`,
  `>`, leading or relational unary `-`, delimited groups `(...)` / `[...]` and
  `\left`..`\right` (`(`, `)`, `[`, `]`, `|`), `\frac{num}{den}`,
  `\sqrt[idx]{rad}` / `\sqrt{rad}`, `\sum` / `\prod` / `\int`, Greek/relational
  commands (`\alpha`..`\omega`, `\Delta`, `\Sigma`, `\Omega`, `\infty`,
  `\partial`, `\cdot`, `\times`, `\pm`, `\le`, `\ge`, `\neq`, `\approx`, `\to`),
  and one `^` and/or `_` per operand in either order. A script takes one
  glyph, non-binary symbol command, or a braced expression; nested groups,
  scripts, radicals, and fractions are allowed up to four levels. ASCII
  whitespace is ignored. Everything else (including unknown commands and bare
  top-level `{...}` groups) is an error. Maximum input: 256 code units,
  including whitespace.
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
  offsets and a baseline-relative fraction bar; `\left`..`\right` and oversized
  groups vertically stretch supplied delimiters, `\sqrt` draws a vector radical
  polygon + optional index, and `\sum` / `\prod` center limits above/below the
  operator while `\int` keeps side scripts. Advances and ink bounds are
  distinct: the API does not promise that arbitrary supplied glyph outlines
  don't overlap. No typeface is bundled or discovered.
  `convert/markdown` optionally accepts `formula_font` or `formula_glyph` to
  embed fenced ```` ```math ```` blocks (`MdMath`) as deduplicated path-only
  BOBJ `obj` parts while falling back to linear text when no font/glyph provider
  is supplied or a glyph is missing (inline `$...$` and `$$...$$` paragraphs
  remain linear text). PDF/image export, search/copy inside custom outlines, and
  OpenType `MATH` table metrics remain outside this scope.

The native vector object mirrors the representation of the fixed upstream
`image/formula.Layout.Object`. It is **not** a BDF `img` part. See
[verification](../../compat/formula/README.md) for the cross-reader and viewer
smoke test. The font metrics/spacing of upstream's actual MATH font are
not claimed to match the synthetic metrics in the V1 tests.
