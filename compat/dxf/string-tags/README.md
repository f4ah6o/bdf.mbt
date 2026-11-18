# DXF string-tag Worker regression

Run from the repository root after installing lockfile dependencies and building
`moon build browser native_converter_worker --target js`:

```
node compat/dxf/string-tags/test.mjs
```

Python 3 generates twenty original synthetic fixtures in ignored scratch. The
comparison uses real upstream/candidate Workers, ten inputs per batch with a
120-second process timeout. It asserts exact extracted codepoints, including
spaces, tabs, CR and NUL, without trim/folding/normalization. It is not a glyph,
layout, font or whole-DXF parity claim. The underlying investigation renderer
retains diagnostic images privately; its documented trusted-input limits apply.

`upstream-text.json` was captured independently from the fixed released
`@bdfkit/convert-all` 0.2.1 WASM (the test verifies its SHA256). Publisher metadata
identifies gitHead `4f9af52dca60be1eb0daade39f7dc41d6a1fe431`; no reproducible
source build is claimed. Each run verifies upstream still returns those strings
before comparing candidate output. No MEGASOFT original or derivative is used.

Cases cover LF/CRLF, inferred UTF-8 and explicit CP932, meaningful spaces/tabs,
normal/lowercase/mixed/malformed/short/extra-digit escapes, isolated and paired
surrogates, literal non-BMP, double backslash, unknown escapes, NUL and embedded
CR. Fixed upstream expands each surrogate separately to U+FFFD rather than
combining pairs, consumes exactly four hex digits, and does not recursively
reparse newly generated backslashes. Legacy `M+` multibyte interchange escapes
and binary-DXF Unicode decoding remain outside this ASCII Unicode-only change.
