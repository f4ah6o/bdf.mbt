# Fixed tree data tables

From the repository root:

```sh
python3 compat/html/tree_tables/generate.py /path/to/shibukawa-bdf-a5e4d7a6 /path/to/golang.org/x/net@v0.62.0/html/atom
python3 compat/html/tree_tables/generate_unicode.py
```

The first generator verifies `sources.json` before extracting all 369 atom
spellings, special-element/foreign-adjustment maps and doctype quirks identifiers.
It does not assume unknown tag spellings are atoms. The upstream commit is
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`, x/net is v0.62.0.

The second generator verifies the installed Go 1.25.5 `unicode/tables.go` SHA
in `unicode-tables.sha256` and executes the small checked-in `unicode.go.txt`
with networking/module/toolchain downloads disabled. The output pins Unicode
15.0.0 simple lower-case and simple-fold equivalence classes, matching Go's
`strings.ToLower` and `strings.EqualFold`. MoonBit's ASCII-only `to_lower` and
shortlex `String.compare` are not substitutes for those Go operations.

Generated files are `encoding/htmlro/tree_tables.mbt` and `tree_unicode.mbt`.
The Go Authors BSD attribution is retained in [LICENSE](LICENSE); the upstream
BDF repository also has [MIT attribution](../../../licenses/Shibukawa-bdf.txt).
