# Scoped MoonMarkdown inline parser patch

This package vendors the **inline parser only** from
`oilleelssq-wq/moonmarkdown@0.2.0`, published through Mooncakes.
Upstream repository: https://gitlink.org.cn/oillee/moonmarkdown

Original `inline/parser.mbt` SHA-256:
`07cf6166ca134ff6d26d647d547aef1bd22c336fac9b46f111e76f33e010d510`

The original parser and inline tests are retained. `LICENSE` contains its MIT
license and copyright notice. Types and utility functions still come from the
pinned upstream package; this is not a fork of the whole Markdown implementation.

This local parser is now deliberately narrow. It records original two-space
newline end offsets and changes only the closing-delimiter decision at those
newly promoted boundaries. Ordinary soft newlines retain the pinned behavior.
The previous speculative metadata owner/prepass/rollback implementation was
removed after independent review exposed contextual ambiguity.

The block reader gates promotion before choosing this parser. A paragraph with
inline destination syntax `](` falls back entirely to the pinned parser and
legacy join if it contains any `*`, `_`, or `~`, or if any destination is
multiline/unclosed. This is intentionally a conservative source predicate:
escaped markers and underscores inside URLs also fall back. Plain multiline
link labels with single-line destinations remain supported. Existing backtick,
HTML, math/SVG, and bare-CR protection remains unchanged.

Fallback also applies to unrelated two-space boundaries in that paragraph.
Examples `*[x*](u  \nZ)` and `~~[x](u  \nY~~)` therefore retain the legacy
one-line rendering; these are explicitly unsupported, not repaired hard breaks.
This scope was selected to preserve legacy output after independent review;
no full CommonMark, full metadata, or complete issue resolution is claimed.

Task finalization counts only promoted breaks reaching visible text. All block
emissions share one selection sink, binding task classification and trimming to
the exact first emitted `MdParagraph` that the list extracts. HTML paragraphs
and paragraphs flattened from nested lists use the legacy finalizer. Parse
side effects are staged and only the selected ordinary-paragraph parse commits.

Remove this package when a pinned upstream release includes these corrections
and the local original tests, delimiter regressions, full Markdown suite, and
legacy/protected-path comparisons all pass. Do not edit `.mooncakes` in place.

Nested lists generate paragraphs that may be flattened into a receiving list's
first paragraph using the legacy join from the outset. They do not promote and
then attempt to recover lost task or image provenance. This conservatively
forgoes new two-space breaks in those nested-list continuation paragraphs.
Eligibility is computed once per paragraph; ambiguity scanning is skipped with
no eligible break and uses a single forward pass for nested destinations.
