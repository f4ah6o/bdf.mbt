# UPC-E / MSI independent module oracle

`oracle.json` was produced by bwip-js 4.7.0 / embedded BWIPP, not by the candidate implementation. Package gitHead `9fcad9f9f5218b543651f28cd57cd185938544f4`, source-module SHA256 `81606ecc0f2ce69112495700ac902f0ef26b19167cd4fded6250feac7c9b3fac`. The official npm tarball SHA512/SHA1 was independently checked. Licenses are retained alongside the synthetic vectors; oracle runtime/package/tarball are not committed.

400 UPC-E cases cover both number systems, all last-digit expansion branches and every check digit. 18 MSI cases use `includecheck:false`. Rows exclude quiet zones. The 6-digit UPC-E shorthand is adapted by prepending NS0 before calling BWIPP, which accepts 7/8 digits. Strict shared input rejects whitespace and empty input; BWIPP treats trailing UPC-E spaces as an addon delimiter and accepts an empty MSI framing-only row. These differences are recorded in `invalid`, not hidden.

```sh
npm install --prefix _scratch/bwip-oracle --ignore-scripts --no-audit --no-fund bwip-js@4.7.0
node compat/barcode/upce-msi/generate.cjs
python3 compat/barcode/upce-msi/generate-tests.py
moon test image/barcode form/pdfme --target js
moon test image/barcode form/pdfme --target wasm-gc
moon test image/barcode form/pdfme --target native
```

`BWIP_JS_DIR` may point to an existing exact package directory. Generation checks package version and the pinned executable module hash before use. Review `git diff` after regeneration; never update expected module rows from the implementation under test.

Quiet-zone policy is tested separately from BWIPP raw rows: shared UPC-E uses GS1 minimum left9/right7 ([GS1 guidance](https://gs1.se/en/guides/how-to-guides/size-guide/)), while this BWIPP renderer sets left/right border9 without an addon. We compare only the 51 encoded modules, not BWIPP border defaults. MSI uses a ten-module quiet policy.
