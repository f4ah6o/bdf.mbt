# SVG value reader (partial)

This package reads a limited subset of SVG/CSS values. It does not render,
rasterize, open files or URLs, fetch network resources, or expand XML entities.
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

Not implemented: SVG/XML parsing, the element tree, IDs, node and depth
limits, text nodes, namespaces, stylesheet rules/selectors, cascade, encoding
handling, warnings and lenient malformed-document handling. No assumption is
made that existing XML readers safely resolve DTDs or external entities. A
future tree reader must explicitly prevent external entity and network access.

`compat/svg/compare_upstream.py` compares the implemented subset with the
actual fixed upstream Go functions using temporary copies of their source and
no network. The HEAD is checked explicitly even under Python optimization; source bytes
come from that immutable Git commit, never the mutable worktree. Git object
replacement and lazy fetching are disabled, with an empty protocol allowlist
preventing remote access even on older Git versions. Ambient Go
workspace/overlay settings are disabled. Go and MoonBit dependencies must be
cached beforehand; `--frozen` prevents MoonBit dependency synchronization. See that script for invocation.

Lowercase compatibility is explicitly Unicode 17.0.0 (Go 1.27 oracle).
The existing UCD 0.5.2 dependency supplies Unicode 16.0.0 plus all 28 added
simple lowercase mappings: U+A7CE/A7D2/A7D4 and U+16EA0..U+16EB8.
The value oracle rejects a different Go Unicode version and exhaustively compares
all scalar lowercase mappings, excluding only ASCII declaration separators.
Full case folding is not used.
