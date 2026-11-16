# P0 contract probes

Run `node compat/bridge/p0-contract-test.mjs` after building bridge/wasm for JS
and wasm-gc and the retained JS packages. Uses repository Playwright Chromium.

`encrypted-r2.pdf` is decoded byte-for-byte from `pdf_r2_encrypted` in
`convert/pdf/encrypted_wbtest.mbt`. It is the existing synthetic PDF fixture,
with the intentionally public test password `secret`, not a user document or
credential. The warning PDF is generated in the probe itself.

The probe covers crop/media geometry, PDF Worker page selection and invalid
values, password params precedence/fallback, DOCX views and page ranges, and
Worker options.pages versus ignored params.pages. The MoonBit P0 tests compare
direct/all DOCX bytes for empty, bounded/open ranges, duplicates and out-of-range
selections. These tests do not extend the available conversion options.
