# SVG value reader (partial)

This package reads a limited SVG tree and subset of SVG/CSS values. It does
not render, rasterize, open files or URLs, fetch network resources, or expand
custom XML entities.
It is not a complete port of `shibukawa/bdf/image/svg`.

Implemented: number prefixes and lists, CSS-pixel lengths, affine transform
lists, CSS named/hex/rgb/hsl colors and simple declaration pairs. Behavior is
based on upstream `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`, under the
MIT license in `licenses/Shibukawa-bdf.txt`. APIs preserve the upstream
subset, including its permissive parsing of functional color arguments and
its early termination of transform lists. Functional color arguments do not
support Go's nonstandard hexadecimal floating-point syntax (for example,
`rgb(0x1p+7,0,0)`); they fall back to zero for such components. Unprefixed
`NaN` may produce a non-finite component, as it does upstream; callers should
check components before using them in rendering. This is not full CSS syntax:
declarations split on semicolons and the first colon, including within quotes.

The tree reader accepts bounded UTF-8 XML, uses local names for elements and
attributes, omits namespace declarations, prefers an unprefixed `href`, and
indexes the first nonempty ID. It preserves text and CDATA nodes under `text`,
`tspan`, `textPath`, and `a`; style text is not retained or applied. Namespace
URIs on the root are not restricted, matching upstream's local-name check.

The hard input limit is 8 MiB. Inputs with more than 1,024 `=` bytes are
rejected before XML parsing to bound the dependency's quadratic attribute
checks. Inputs with more than 4,096 `&` bytes are rejected before XML parsing
to bound pending entity-reference events. These conservative counts include
text, comments, and attribute values. Namespace declaration URIs additionally
have a 4,096 UTF-16-unit cap, checked using the raw XML reader before namespace
resolution. The preflight stops at the same depth/element and retained-text node reachability
boundaries (including the one boundary event the main reader consumes); it
does not scan arbitrary deeper descendants first. Together with the attribute count cap this bounds duplicated
expanded-name keys. Otherwise valid documents can be
rejected. Depth and node defaults and hard caps are 256
and 1,048,576; positive options may lower them. Exceeding either stops parsing
with a warning, including when a text node would exceed the node limit. This
text-limit behavior differs from upstream, which skips that text and continues.
Namespace-URI preflight is a conservative safety check, not a second namespace
resolver. Its failures take precedence over partial-tree recovery: it may
reject an oversized namespace later in input even when an earlier namespace
error (for example an undeclared prefix) would stop the namespace-aware reader.
Depth and retained-node stops are still honored. This intentionally rejects
some otherwise recoverable malformed inputs rather than duplicating the XML
namespace resolver in this package.
Malformed XML after an SVG root otherwise returns the partial tree with a warning; before
a root it returns an error. UTF-8 errors and all inputs containing the literal
`<!DOCTYPE` are rejected before the XML parser, including that literal inside
comments or CDATA. This conservative rule prevents DTD and external entity
processing. `href` values are retained as inert strings; they are never fetched.

Not implemented: stylesheet rules/selectors and cascade, HTML named entities,
HTML void-element recovery, non-UTF-8 encodings and upstream's lenient parsing
and DTD entity support. The XML dependency validates namespaces and duplicate
expanded attributes more strictly than upstream. The limits bound this reader's
input and output but are not a claim of full SVG or CSS conformance.

`compat/svg/compare_upstream.py` compares the implemented subset with the
actual fixed upstream Go functions using temporary copies of their source and
no network. The HEAD is checked explicitly even under Python optimization; source bytes
come from that immutable Git commit, never the mutable worktree. Git object
replacement and lazy fetching are disabled, with an empty protocol allowlist
preventing remote access even on older Git versions. Ambient Go
workspace/overlay settings are disabled. Go and MoonBit dependencies must be
cached beforehand; `--frozen` prevents MoonBit dependency synchronization. See that script for invocation.

`compat/svg/compare_tree_upstream.py` compares tree names, attributes, child
order, parent indices, first IDs, text and warning counts against the fixed Go
reader. It needs the upstream checkout and its Go modules already cached, and
uses immutable raw Git tree/blob bytes (not attribute-sensitive archives) with ambient workspace/overlay settings
disabled, and disables Go network access and MoonBit dependency synchronization. Its limited test corpus does not claim lenient XML
or stylesheet parity.
Lowercase compatibility is explicitly Unicode 17.0.0 (Go 1.27 oracle).
The existing UCD 0.5.2 dependency supplies Unicode 16.0.0 plus all 28 added
simple lowercase mappings: U+A7CE/A7D2/A7D4 and U+16EA0..U+16EB8.
The value oracle rejects a different Go Unicode version and exhaustively compares
all scalar lowercase mappings, excluding only ASCII declaration separators.
Full case folding is not used.
