# Bytes-input pull tokenizer

`Reader::new(bytes, max_token_bytes=0, fragment="")` is a pull tokenizer based on
`shibukawa/bdf` `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`'s `reader.go` and
`scan.go`. It retains immutable bytes and has no stream I/O, growable input buffer,
borrowed-slice lifetime, tree construction, DOM, or article extraction API.
The existing HTML converter has **not** been switched to this tokenizer.

Call `next()` to obtain `Ok(StartTag|EndTag|SelfClosingTag|Text|Comment|Doctype|Eof)`
or `Err(TokenTooLarge)`. Before the first token and after an error, `kind()` is
`NoToken`. `offset()` is the byte offset of the current raw token; `raw()` returns
its exact source bytes, including markup. `name()` folds ASCII capitals and
replaces NUL with U+FFFD. `text()` returns the existing contextual `Value` API.
These returned values remain valid after advancing or resetting the reader.

Start/self-closing tag attributes can be enumerated with `next_attr()` or looked
up without advancing that cursor with `attr(lower_case_name)`. Duplicate keys
are compared by ASCII case only, and the first raw key/value wins. A literal NUL
key and a UTF-8 U+FFFD key are distinct even if `next_attr()` displays them alike.
`name_is()` and `attr()` compare raw bytes with ASCII folding, not NUL-cleaned
names; the lookup argument must already be lower-case. End tags do not expose
attributes. A slash in an unquoted value is not automatically self-closing.

Raw elements include script, style, iframe, noembed, noframes, noscript,
plaintext, textarea, title and xmp. Script escaped/double-escaped states are
preserved. `next_is_not_raw_text()` cancels the next raw-text interpretation,
for a future tree parser to use. `allow_cdata(true)` enables CDATA recognition;
it is false by default and reset returns it to false. As with the pinned
upstream, CDATA/comment/doctype value flags can decode references, despite the
names suggesting different general WHATWG behavior. See [Value contexts](README.md).

`fragment` is ASCII case-insensitive. Title/textarea select RCDATA; other raw
element names select plaintext for the entire fragment, including apparent
closing tags. Names over 16 bytes and other names select ordinary markup.
`reset(bytes)` restores initial state while keeping the fragment and token-size
limit. Stream buffer size, tree depth, and scripting/tree-construction options
are deliberately not exposed.

## Exact fixed-upstream boundary behavior

- EOF is returned repeatedly as `Ok(Eof)`, matching the implementation and its
  tests, not its misleading comment saying “once”. Incomplete tag tokens may be
  discarded; malformed declarations can instead yield comments/text.
- A positive `max_token_bytes` trips **at** `consumed >= limit`, not after it.
  Lookahead counts too, so a token with a shorter final raw span can still hit
  the limit. Zero and negative values are unbounded, as upstream.
- Some scanner paths first return a partial Text/Comment/Doctype token and
  report the stored error on a later call. Once reported, the error persists
  until reset. Consumers must continue advancing through the final status;
  receiving a token is not proof that the entire input is valid or complete.
- Offsets/counts use MoonBit `Int` byte indices rather than a streaming 64-bit
  discarded-buffer offset. Input is limited by the runtime's `Bytes` length.
- Name/attribute deduplication follows upstream and can be quadratic in the
  number of attributes. Use a positive token bound for untrusted input.

The original Go Authors BSD attribution is in [LICENSE](LICENSE); upstream
repository MIT attribution is in [licenses/Shibukawa-bdf.txt](../../licenses/Shibukawa-bdf.txt).
This is a tokenizer foundation, not a claim of full HTML parser compatibility.

## Validation

The [pinned original Go Reader oracle](../../compat/html/tokens/README.md)
compares 529 cases, 910 phases and 4248 calls to Next, including all upstream
`tokentests_test.go` inputs with both CDATA modes and synthetic limit/reset/
fragment/malformed-byte cases. The expected snapshots come from executed Go
code, not from this port. Scoped tokenizer/Value/converter tests pass 565/565
on JS, wasm-gc and native. Tree-parser compatibility is not tested or claimed.

Full-repository check/test/build at fixed code HEAD
`81e2c25ba955c911e5b153c1b18195de50bd29c9` passes all three targets:
JS 4253/4253, wasm-gc 4168/4168, native 4166/4166 tests.
