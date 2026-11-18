# HTML value decoding foundation

This package implements standalone values and character-reference decoding from
fixed `shibukawa/bdf` `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`.
The standalone Value API does not recognize tags or choose parsing states.
The [Bytes-input pull tokenizer](TOKENIZER.md) supplies contexts while reading
tokens. The [UTF-8 tree parser](TREE.md) adds document/fragment construction;
article extraction and converter integration remain separate. Callers
constructing standalone values still choose their context explicitly.

`Value::new(raw_bytes, context)` retains immutable `Bytes`. `raw()` returns those
bytes unchanged. Unlike the upstream borrowed reader slice, this value has no
reader-advance lifetime and makes no zero-allocation tokenizer claim.

| Context | Source CRLF/CR → LF | Decode references | Literal NUL → U+FFFD |
| --- | --- | --- | --- |
| Literal | no | no | no |
| Text | yes | yes | no |
| Attribute | yes | yes, attribute ambiguity rule | yes |
| RawText | yes | no | yes |
| Rcdata | yes | yes | yes |
| Comment | yes | yes | yes |
| Doctype | yes | yes | no |

`Comment` and `Doctype` intentionally follow **this pinned upstream's**
`Reader.Text()` flags, which decode references in those values. These names
must not be read as a claim of general WHATWG comment/doctype tokenization.
`Rcdata` is the title/textarea-style value behavior. CDATA from this upstream
reader also has the Rcdata flags; the [tokenizer](TOKENIZER.md) enables CDATA
scanning explicitly with `allow_cdata(true)` (off by default).
`Literal` corresponds to a zero-flag standalone value, not an HTML raw-text
parsing state.

`needs_decoding()` conservatively detects CR, replaceable NUL or an ampersand in
an enabled reference context. It is true even for unchanged `&bogus;`.
`decode()` returns bytes and `append_to(Array[Byte])` appends decoded bytes to
existing output. Unrelated malformed UTF-8 is preserved by these byte APIs.
`to_string()` uses lossy UTF-8 decoding without stripping a BOM; use `decode()`
if byte preservation matters. `equal(String)` compares decoded bytes with the
string's UTF-8 bytes, so invalid byte `ff` does not equal U+FFFD.

Decoding is single-pass over the original bytes: a source CRLF becomes LF, but
`&#13;` produces a CR that is not normalized again, and `&amp;lt;` produces
`&lt;`, not `<`. The 2231 named-reference table uses longest matching; numeric
references use HTML's Windows-1252 remapping and replace invalid scalars.
Unknown named references are preserved. Named scans are bounded to 32 ASCII
characters; numeric accumulation saturates while consuming all source digits.

`unescape_string(text, attribute=false)` decodes **references only**, preserving
literal CR/LF and NUL. `convert/html` uses this entry point, not `Value(Text)`,
to preserve its previous conversion behavior. No new dependency is added.

## Verification and provenance

- [Value fixture generator](../../compat/html/values/README.md) compares 203
  cases with the pinned Go Value implementation, including raw invalid UTF-8,
  NUL/CRLF combinations and generated references. It is a standalone value
  comparison, not a Reader/tokenizer/parser compatibility suite.
- All 2231 named references and legacy attribute boundaries are tested here.
  Existing numeric and title/body/alt integration regressions remain in
  `convert/html`; seven complete BDF hashes are fixed from baseline `b43db35e`.
- [Named table generator](../../compat/html/entities/generate.py) now writes to
  `encoding/htmlro/named_entities.mbt`; the fixed source hash and table are unchanged.
- Upstream package attribution is retained in [LICENSE](LICENSE) (Go Authors BSD).
  The existing named table attribution in [compat](../../compat/html/entities/LICENSE)
  is retained too; the upstream repository also carries [MIT](../../licenses/Shibukawa-bdf.txt).

Value-foundation validation before the tokenizer addition, at code HEAD `bd162c338287b30cf62def0c5f5ae5e0b49f95c3`: scoped
tests pass 34/34 on JS, wasm-gc and native; full-repository check/test/build
pass on all three targets (3722/3722, 3637/3637 and 3635/3635 tests respectively).
