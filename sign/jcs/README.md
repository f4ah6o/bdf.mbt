# JSON Canonicalization Scheme

`f4ah6o/bdf/sign/jcs` emits canonical UTF-8 JSON bytes per
[RFC 8785](https://www.rfc-editor.org/rfc/rfc8785.html).

| API | Input |
| --- | --- |
| `@jcs.canonical(input)` | UTF-8 JSON bytes. Use this entry point for JSON received from another system. |
| `@jcs.canonical_value(value)` | A programmatically constructed MoonBit `Json` value. |

Both functions preserve array order and Unicode spelling, sort every object's
keys by unsigned UTF-16 code units, and serialize numbers from their binary64
values. If an application needs to preserve a higher-precision decimal or
integer exactly, represent it as a JSON string. A MoonBit number node's
optional source spelling (`repr`) is ignored.

Input and output are each limited to 8 MiB, and at most 512 arrays or objects
may be nested. The byte entry point rejects malformed UTF-8, a leading BOM,
trailing tokens, duplicate names (including equivalent escapes), and malformed
surrogate escapes. Both functions reject nonfinite numbers and invalid
I-JSON characters, including Unicode noncharacters. An object already parsed
with a last-wins policy has lost the duplicate names, so pass its original
bytes to the byte entry point when duplicate detection is required.

The RFC 8785 examples shared with the pinned Go implementation produce the
same bytes. The Go decoder accepts some inputs this package rejects, including
duplicate object names and invalid Unicode. The two implementations can also
differ on long numeric tokens. The decimal formed by `0.`, 100,000 zeros,
and `1e100001` canonicalizes to `1` here, matching V8. The pinned Go
implementation emits `0` for that input.
[Upstream JCS](https://github.com/shibukawa/bdf/blob/a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22/sign/jcs.go)
