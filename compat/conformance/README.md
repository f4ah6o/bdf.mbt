# Reproducing the reference and filesystem adapter

The runtime reference is synthetic, public, independently produced by Go
`conformance.Build("")` at commit
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22` of
[shibukawa/bdf](https://github.com/shibukawa/bdf). Build checks each case's originally
written verdict/read/walk requirements before returning it. We do not obtain
expected results from the candidate observer. Optional upstream `testdata`
documents are not bundled; callers can explicitly add their own expected cases.

- `reference-sha256.json`: all 249 original suite/input artifact hashes.
- `upstream-source-sha256.json`: independently verified upstream source files,
  including original go.mod/go.sum. MIT notice: `../../licenses/Shibukawa-bdf.txt`.
- `reference-main.go`: a minimal upstream runner; copy it to
  `cmd/conformance-reference/main.go` **in a separate pinned upstream checkout**.
  After verifying that checkout and resolving its locked official dependencies,
  run `GOPROXY=off go run ./cmd/conformance-reference NEW_SUITE_DIR`.
  The original module requires Go 1.27; no repository/global SDK changes are needed.
- `python3 compat/conformance/pack-reference.py NEW_SUITE_DIR OUTPUT.bin`
  checks every pinned artifact hash and packages the original bytes, refusing
  drift. `OUTPUT.bin` must equal `conformance/reference.bin` (SHA-256
  `a449efabe7818895f2cdea0cfb77e78d2844d329df95cae21a6e85fb2c4d0ddc`).
  The original suite.json SHA is
  `df64a8c3f666bae240d56be9adcec533509c16697e6eec628ef11e29c73dc819`.

From the product root, using the current MoonBit SDK:

```sh
moon build compat/conformance --target js
node --test compat/conformance/filesystem.test.mjs
node compat/conformance/run.mjs NEW_OUTPUT_DIRECTORY
```

The Node adapter invokes `Suite::write_to`, saves 248 inputs and `suite.json`,
then invokes `read_from`/`compare` on those actual files and verifies all hashes.
`observations.json` separately records 235 matches and 13 differences; these are
not folded into a falsely green conformance score. `demo.bdf` is built by
`fixture.demo_bytes()` and includes slides, a flow document and a sheet.

Existing output paths are refused. Parent directories must already exist and
contain no symlinks. The reader rejects symlinks/nonfiles and checks sizes before
bounded reads. Caller-owned directories without hostile concurrent mutation are
required; partial output is retained on failure, not silently deleted/overwritten.
The binary reference and fonts are public licensed data, not private samples.

MoonBit focused tests cover artifact roundtrip, all 248 normative observations,
callback errors, path/ID collisions, traversal, unknown kinds and explicit
caller-expectation mismatch. Node tests cover actual disk roundtrip, overwrite,
physical symlink/size/type guards and callback exceptions. Test success means
those assertions passed, not that all 248 readers agree.
