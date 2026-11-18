# DXF-local appearance oracle

After lockfile dependency installation and
`moon build browser native_converter_worker --target js`:

```
node compat/dxf/appearance/test.mjs
# Optional explicit, locally installed redistributable font diagnostic:
DXF_FONT_FILE=/path/to/font.ttc node compat/dxf/appearance/test.mjs
```

The generator creates 47 original synthetic inputs under ignored scratch:
TEXT/STYLE height/family/width/anchor/rotation/mirror, representative ACI values,
POINT modes and absolute/relative sizes, and known/unknown TTF suffixes.
No source sample or derived content is redistributed. Each child comparison is
limited to 16 generated inputs and an external 120-second timeout. This is a
local test for known small inputs, not an arbitrary-DXF resource-safety service.

The real upstream and candidate Workers are run independently. All path geometry,
font resources and drawing commands, plus actual canvas glyph calls, must match
exactly. The fixed upstream is `@bdfkit/convert-all` 0.2.1, WASM SHA256
`6ec4ad1693bd5a51c5036a03826b290d0b42ac907e3d04bda525fbb68569ece5`.
Its publisher gitHead is `4f9af52dca60be1eb0daade39f7dc41d6a1fe431`;
this is distribution provenance, not a newly reproduced source build.

The normal run has 47 cases; light mode repeats the 12 ACI cases. Upstream's
registered option is `background=light`, while the candidate's existing entry
point uses `light=true`. The diagnostic adapter sends both, not a product API
change. With `DXF_FONT_FILE`, 18 TEXT cases are repeated using the investigation
harness's family-only AuditJP override; font loading must succeed and PNG bytes
must match. Without it, this diagnostic is explicitly not run, not a PASS.
Requested production font state and the forced-font diagnostic are separate.

At runtime `112bb5120e3474e366c4cd922584b0e58665ca57`, independent checks passed
all 77 comparisons. The controlled font was NotoSansCJK-Regular.ttc with SHA256
`b76b0433203017ca80401b2ee0dd69350349871c4b19d504c34dbdd80541690a`.
The earlier isolated POINT fit and light BYBLOCK default differences were fixed;
unknown font names no longer infer decoration flags from arbitrary suffixes.

The change is DXF-local. Shared font resolution, metrics, canvas and renderer are
unchanged. Full MTEXT formatting, TEXT `%%` controls, real SHX outlines, non-+Z OCS
and paper-space remain outside this patch. Generic fallback-font environment
variation and arbitrary-input finite/memory guarantees are not addressed.
No whole-CAD or all-document pixel parity claim is made.
