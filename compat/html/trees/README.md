# Independent HTML tree construction oracle

Expected trees are produced by executing `encoding/htmlro` from
`shibukawa/bdf` commit `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`, not
by the MoonBit implementation. `sources.json` pins each Go source, upstream
test input, license, and dependency source by SHA-256. The upstream
`parse_test.go` test reader, dump formatter, and tree-consistency checker
are compiled unchanged alongside the original parser/tokenizer.

## Reproduce

```sh
python3 compat/html/trees/generate.py /path/to/pinned/bdf \
  /path/to/go/pkg/mod/golang.org/x/net@v0.62.0
```

The dependency path defaults to `$HOME/go/pkg/mod/golang.org/x/net@v0.62.0`.
The generator verifies every source hash, copies only those sources into a
temporary GOPATH, and invokes `go test -run '^TestTreeOracle$' -count=1`.
Module downloads and toolchain downloads are disabled. The local Go toolchain
used for generation was Go 1.25.5. No source patching or network access is
required. The Go temporary directory is removed after the run.

Outputs are `fixtures.json.gz` (deterministic gzip, mtime zero), `manifest.json`,
and `encoding/htmlro/tree_fixtures_wbtest.mbt`. Run twice and compare SHA-256
for reproducibility. `helper.mbt.txt` contains the test adapter, not expected
tree values. Long space runs in expected dumps are encoded losslessly to keep
deep-tree fixtures compact.

## Coverage and interpretation

- 2,841 Go cases: all 1,789 upstream html5lib/Go `.dat` cases plus 1,052 targeted
  cases covering document/fragment parsing, both scripting modes, foreign
  namespaces, templates, nil/unknown fragment context, malformed HTML, BOM,
  NUL, invalid UTF-8, text gathering, raw/script content, Unicode foreign
  end-tag folding, and Unicode doctype names/public/system identifiers.
- Exactly six upstream parse blacklist inputs are recorded as skips with
  their IDs and bytes. No additional input is skipped. These cover two
  foreign/template cases and four `selectedcontent` insertion cases.
  The separate upstream *render* blacklist is not a parse skip list.
- The 1,783 unskipped upstream suite cases also match the original html5lib
  expected dump. Targeted expected trees come only from Go execution.
- Depth tests include negative/default options, small limits, the default
  512-element boundary, 500–600 nested elements, and an increased limit.
  Token-size tests include negative/default options, exact boundaries,
  partial token errors, and document and fragment entry points.
- 153 Go cases return parser errors. The full Go error text is retained.
- The generated MoonBit suite contains 2,835 tests. For invalid UTF-8 input,
  the MoonBit public contract deliberately returns `InvalidUtf8`, whereas
  Go strings can preserve arbitrary bytes. These cases remain executable
  tests and are explicitly listed in `invalid_utf8_contract_differences`.
  Their Go results remain intact in the compressed evidence; they are not
  claimed as tree equivalence or silently removed.
- Tree dump comparisons include node kind/data, namespaces, sorted attributes,
  doctype identifiers, template content indentation, and child ordering.
  White-box checks additionally verify identity uniqueness, parent links,
  first/last children, previous/next siblings, detached fragment roots,
  and unchanged context children/attributes. Attribute sorting uses UTF-8
  byte lexicographic order, matching Go string ordering (not MoonBit shortlex).

This suite does not test a source-I/O streaming API, rendering/reparsing,
consumer converter integration, or arbitrary user-mutated context nodes.
The public MoonBit parser accepts immutable UTF-8 bytes and read-only Nodes;
upstream's externally inconsistent atom/data context is not an exposed state.

## Licensing

`LICENSE` preserves the Go Authors BSD license for upstream parser/test code
and the `golang.org/x/net/html` dependency. `HTML5LIB-LICENSE` preserves the
upstream html5lib test attribution/license verbatim. Their hashes and the
hash of the copied testdata README are recorded in `sources.json`.
