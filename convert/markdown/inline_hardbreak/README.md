# Scoped MoonMarkdown inline parser patch

This package vendors the **inline parser only** from
`oilleelssq-wq/moonmarkdown@0.2.0`, published through Mooncakes.
Upstream repository: https://gitlink.org.cn/oillee/moonmarkdown

Original `inline/parser.mbt` SHA-256:
`07cf6166ca134ff6d26d647d547aef1bd22c336fac9b46f111e76f33e010d510`

The original parser and inline tests are retained. `LICENSE` contains its MIT
license and copyright notice. Types and utility functions still come from the
pinned upstream package; this is not a fork of the whole Markdown implementation.

The closer rule differs only immediately after a two-space newline boundary.
Ordinary soft newlines keep the original parser's rule, including inside the
same paragraph. The original opener rule is unchanged. Recursive inline slices
retain the exact two-space/newline bytes; no sentinel or synthetic escape is
inserted. Link/image destinations and titles do not contain rendered inline
breaks, so their promoted join sequences are restored to the legacy one-space
join before URL/title parsing (LF sources become a space; CRLF sources retain
the legacy newline). The paragraph join preserves CRLF provenance for this
purpose. Multiple such boundaries are all restored.

Only authorized, unprotected paragraphs use this alias. It does not implement
full CommonMark delimiter rules or change pre-existing ordinary-soft-break
emphasis behavior. Original inline tests and new mixed-boundary, title and
label regressions cover the boundary-specific contract.

Remove this package when a pinned upstream release includes these corrections
and the local original tests, delimiter regressions, full Markdown suite, and
legacy/protected-path comparisons all pass. Do not edit `.mooncakes` in place.
