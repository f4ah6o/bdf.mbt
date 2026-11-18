# UTF-8 Bytes-input HTML tree parser

`parse_bytes(bytes, max_depth=512, max_token_bytes=0, no_scripting=false)` returns
`Result[Node, ParseError]`. `parse_fragment(bytes, context=None, ...)` returns
`Result[Array[Node], ParseError]`. Both build HTML trees using the insertion modes
of fixed `shibukawa/bdf` `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`, including
active formatting/adoption, table foster parenting, foreign namespaces,
templates, implied elements and document/fragment handling.

This addition does **not** switch `convert/html` to the parser. It does not add
stream I/O, serialization/rendering/reparsing, or borrowed input-buffer lifetime
semantics. It is not a claim of complete WHATWG compliance or arbitrary-input
parity with Go: known skips and intentional differences are listed below.

## Nodes and ownership

`Node` is an **opaque read-only handle**. `kind()`, `data()`, `namespace()`,
`attributes()`, `children()` and `parent()` inspect the result. Attribute and
child arrays are copies; clearing or sorting a returned array cannot alter the
tree. Attributes themselves are immutable values. Equality is node identity,
not recursive structural equality. Distinct identical-looking elements are
not interchangeable in formatting/adoption logic.

There are no public append/remove/reparent operations or exposed links. Users
cannot create cycles or inconsistent parent/sibling links. Internal tree
construction maintains first/last/previous/next links; oracle tests verify
identity uniqueness and every link. `ScopeMarker` is an internal formatting
sentinel kind and never occurs in a returned tree.

`Node::element(name, namespace="", attributes=[])` creates a detached fragment
context and copies the attributes. Its atom is derived automatically from the
fixed atom table, so a caller cannot supply inconsistent name/atom fields.
Alternatively, a node from an earlier parse retains its ancestors, including
form ancestry needed for fragment parsing. Parsing never mutates context or
its ancestors. A non-element context returns `InvalidContext`.

A supplied context yields detached children of an artificial HTML root, not
the context node itself. With `None`, the artificial document's children are
returned, typically including an HTML element. This distinction follows the
pinned upstream. Fragment raw-text initialization only applies to HTML
namespace contexts; template contexts also initialize the template mode stack.

## Input and limits

The tree API requires **well-formed UTF-8**, checked before parsing.
`InvalidUtf8` is an explicit error, not lossy replacement. Upstream Go strings
can retain arbitrary bytes; its corresponding results remain in the oracle
artifacts and are classified as intentional contract differences, not tree
matches. For lossless malformed-byte inspection, the existing `Reader` and
`Value` APIs still accept arbitrary `Bytes`.

`max_depth <= 0` selects 512. The bound counts open-element stack entries,
including implied html/head/body and temporarily pushed void elements; it is
not just source tag nesting or final tree depth. The parser records an
oversized stack, completes that token's processing and returns `TooDeep`.
Token bounds use the [tokenizer's exact `>=` and lookahead behavior](TOKENIZER.md);
a tokenizer size failure becomes `TokenTooLarge`. On any error, no partial
tree is returned. A zero/negative token limit is unbounded. Untrusted input
should set an appropriate positive token limit as well as a depth bound.

Scripting is enabled by default. `no_scripting=true` selects the pinned
noscript tree/reader behavior. Doctype quirks and foreign handling retain
upstream specifics, including case-sensitive initial doctype-name comparison
before Unicode lowercasing. Fixed Go Unicode simple-fold tables avoid replacing
Go comparisons with MoonBit's ASCII-only or shortlex operations.

## Verification and remaining scope

The [independently executed Go tree oracle](../../compat/html/trees/README.md)
uses fixed html5lib and Go fixtures, plus option/boundary/context/Unicode cases.
Six exact inputs in upstream's parse blacklist remain explicitly skipped.
Malformed UTF-8 cases are executed with the explicit `InvalidUtf8` expectation,
while their lossless Go trees/errors remain in the compressed evidence.
No render blacklist is used to suppress parser comparisons.

Expected trees come from Go execution, not this implementation. Tests compare
node data, namespace, ordered children, sorted attribute dumps, doctypes and
template structure, and verify parent/sibling/identity invariants. Additional
public API tests verify copied arrays, persistent context ancestry and opaque
node state. Known skips, UTF-8 policy differences, and excluded streaming I/O
and full Reader/Node converter integration remain documented limitations.
The [parent issue](../../issues/done/20261109-encoding-htmlro.md) is complete
under its recorded acceptance criteria; see its closure rationale for the
distinction between shared-decoder integration and full converter replacement.

Source attribution: [Go Authors BSD](LICENSE),
[Shibukawa BDF MIT](../../licenses/Shibukawa-bdf.txt), and the
[html5lib fixture license](../../compat/html/trees/HTML5LIB-LICENSE).

Scoped validation: 3,405/3,405 tests pass on JS, wasm-gc and native. The Go
oracle records 2,841 cases: six known skips, 90 explicit UTF-8 contract
differences, and the remaining comparable outcomes. It emits 2,835 executable
MoonBit tests; the UTF-8 differences remain assertions, not silent skips.

Full repository check/test/build at code HEAD
`3ef9eaac30a1054b49710708499de6f4db575648` passes JS 7,093/7,093,
wasm-gc 7,008/7,008 and native 7,006/7,006 tests. Adjacent short text tokens
accumulate in an amortized byte buffer rather than repeated immutable-string
copies; a 20,000-token regression covers ignored end tags between text chunks.
