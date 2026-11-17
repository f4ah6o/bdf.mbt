# Fixed-upstream immutable-bytes tokenizer oracle

```sh
python3 compat/html/tokens/generate.py /path/to/shibukawa-bdf-a5e4d7a6
```

Run from the repository root. The generator verifies the SHA-256 of every
upstream input against `manifest.json`/`generate.py`, then copies only
`reader.go`, `scan.go`, `value.go`, `entity.go`, `table.go`, the token input table
`tokentests_test.go`, and its license into a temporary Go package. It executes
the original `NewBytesReader`, `Next`, `Name`, `NameIs`, `Text`, `NextAttr`,
`Attr`, `AllowCDATA`, `NextIsNotRawText`, and `ResetBytes`. `reader_test.go` is
hash-checked for the adapted fragment/name/offset inputs but not compiled,
because it imports a separate x/net oracle that this standalone run does not
need. Go 1.25.5 was used; module downloads, proxy access and sumdb are disabled.

The oracle **does not import, execute or inspect the MoonBit tokenizer to
create expected output**. `oracle_test.go.txt` is the small Go harness, not a
copy of the scanner. Its direct `r.buf[r.raw.start:r.raw.end]` access records
raw token boundaries (the upstream Reader has no public Raw accessor).

Outputs:

- `encoding/htmlro/token_fixtures_wbtest.mbt`: 529 independent regression tests.
- `fixtures.json.gz`: the original, pretty-printed Go JSON observations, gzip
  with a fixed zero timestamp to avoid storing another 3.7 MB of repeated text.
  Inspect with `gzip -dc compat/html/tokens/fixtures.json.gz`.
- `manifest.json`: fixed source revision/hashes, counts and uncompressed JSON
  and generated MoonBit SHA-256 hashes.

The 529 cases cover 910 document phases and **4,248 Next calls**:

- Every pinned upstream `tokenTests` input with CDATA both disabled and enabled.
- Fragment cases from upstream across script/style/title/textarea/plaintext,
  xmp/iframe/noembed/noframes/noscript/div and uppercase SCRIPT, plus an
  overlong name and a BOM-prefixed name.
- Malformed markup/comments/doctypes, NUL and invalid UTF-8, BOM, CRLF,
  references, first duplicate attributes, name folding and empty attributes.
- Script escaped/double-escaped states, mixed-case appropriate end tags,
  nested script strings, self-closing raw tags, and `NextIsNotRawText`.
- Limits from -1 through each representative input's byte length + 2, including
  exact bounds for text/tags/comments/doctype/CDATA/script and Unicode bytes.
  Longer text probes cover 63/64/65 and 255/256/257 byte boundaries.
- Reset after normal parsing and limits: fragment/limit options persist,
  attributes/position/errors clear, and CDATA is *not* re-enabled after reset.
- Three consecutive terminal calls: the pinned implementation repeats EOF
  despite its introductory “once” documentation, and size errors are sticky.

Each initial/current snapshot records kind, error, byte offset, raw token,
folded name, text raw/decoded bytes and NeedsDecoding, ordered attributes with
raw/decoded values, fixed NameIs queries and non-consuming Attr lookups.
Tests also check exhaustion and Attr lookup after iterating all attributes.
`Next` results and visible `kind()` must agree. All arbitrary bytes use hex,
so JSON/string UTF-8 repair cannot silently change expected bytes.

## Scope and interpretation

These are the immutable **byte input** semantics of pinned upstream
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`. They do not establish stream-I/O,
compaction/alias lifetimes, reader source errors, HTML tree construction, or
converter integration. The generator retains unusual pinned behavior instead
of replacing it with generic HTML expectations: a limit is triggered at
`>= MaxBufferBytes`, and a partial text/comment may be returned before the
sticky size error. No claims of full HTML5 or arbitrary-input parity are made.

Regeneration was run twice and produced identical compressed fixture, manifest
and MoonBit bytes. The initial JavaScript run passed all 529 oracle tests
(536 package tests including the then-current Value tests). Final package and
aggregate test counts are reported by the implementation task, because other
independent tests may be added to the package.

## Licenses

The token input table and adapted reader test inputs retain the Go Authors
BSD attribution in [LICENSE](LICENSE). The fixed package source has the same
[BSD license](../../../encoding/htmlro/LICENSE); the BDF repository additionally
carries [Shibukawa BDF MIT](../../../licenses/Shibukawa-bdf.txt).
Entity tables retain their [existing attribution](../entities/LICENSE).
No upstream implementation source is copied into this fixture directory.
