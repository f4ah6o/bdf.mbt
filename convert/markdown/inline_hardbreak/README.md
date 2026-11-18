# Scoped MoonMarkdown inline parser patch

This package vendors the **inline parser only** from
`oilleelssq-wq/moonmarkdown@0.2.0`, published through Mooncakes.
Upstream repository: https://gitlink.org.cn/oillee/moonmarkdown

Original `inline/parser.mbt` SHA-256:
`07cf6166ca134ff6d26d647d547aef1bd22c336fac9b46f111e76f33e010d510`

The original parser and inline tests are retained. `LICENSE` contains its MIT
license and copyright notice. Types and utility functions still come from the
pinned upstream package; this is not a fork of the whole Markdown implementation.

Before delimiter matching, a source pass identifies link/image destination and
title spans using the same first-closing-bracket and balanced-parenthesis routine
as the pinned inline-link parser. Escaped brackets and code spans are excluded.
Promoted join boundaries inside these metadata spans are restored to the legacy
join (LF -> space, CRLF -> newline) before speculative emphasis scanning. The
remaining candidate newline end offsets are recorded in parser context, and the
closer correction consults those offsets instead of raw trailing-space guesses.
Recursive inline parsing classifies its own exact source slice. Ordinary soft
newlines retain the original delimiter rule, including in mixed paragraphs.
The original opener rule is unchanged; no sentinel or injected escape is used.

The collector separately counts promoted breaks that actually reach paragraph
text runs. Decoded-image alternative text is not rendered and does not count;
unresolved-image fallback text does. Task finalization uses the new mapping
only when this count is nonzero. Metadata-only boundaries therefore retain
legacy task image omission even though the source had trailing spaces.

Only authorized, unprotected paragraphs use this alias. It does not implement
full CommonMark delimiter rules. Original inline tests and mixed-boundary,
metadata-offset, title, label and task-image regressions cover this contract.

Remove this package when a pinned upstream release includes these corrections
and the local original tests, delimiter regressions, full Markdown suite, and
legacy/protected-path comparisons all pass. Do not edit `.mooncakes` in place.
