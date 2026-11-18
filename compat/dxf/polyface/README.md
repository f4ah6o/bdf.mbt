# Polyface geometry oracle

After lockfile dependency installation and
`moon build browser native_converter_worker --target js`, run:

```
node compat/dxf/polyface/test.mjs
```

The generator creates 16 small original fixtures in ignored scratch. No original
MEGASOFT document, coordinate or image is incorporated. A real upstream Worker
and candidate Worker convert each case independently. The script verifies the
fixed released WASM SHA256 and has a 180-second overall probe deadline.

`expected.json` records the independent probe's full path verbs/float coordinates
and stroke colors, separately for both implementations. The upstream release is
`@bdfkit/convert-all` 0.2.1, publisher gitHead
`4f9af52dca60be1eb0daade39f7dc41d6a1fe431` (publisher provenance, not a new source
reproducible build). The original candidate probe used runtime `7fcb0187`.

Results are intentionally three distinct categories:

- 13 cases exactly match path geometry and stroke colors (quad/triangle/multiple
  faces/hidden edges/zero/out-of-range/duplicate/negative bounds/ordinary open).
- Ordinary closed/bulge are two existing differences, not parity passes. Their
  non-bit64 runtime path is unchanged. Candidate and upstream snapshots are
  asserted separately so this test cannot silently hide changes to either.
- Index -2147483648 traps the fixed upstream WASM (`unreachable`). The candidate
  completes with finite valid retained edges. This safety check is not counted
  as oracle parity. A fresh Worker isolates that upstream trap from other cases.

Candidate validation is stricter for fractional indices and nonfinite data:
noninteger/nonfinite/out-of-range indices are rejected before conversion/abs;
nonfinite coordinate slots retain their index position but referenced edges are
skipped. No shortcut is drawn across an invalid index. A face emits at most four
edges, with work linear in vertices/faces. This is not a general hostile-input
resource guarantee. Source code and three-target unit tests cover these guards.

Background/ACI palette/font/style remain separate appearance gaps. Polygon meshes,
all camera/OCS projections, full CAD parity and release gates are not covered.
