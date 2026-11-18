# Scoped MoonMarkdown inline parser patch

This package vendors the **inline parser only** from
`oilleelssq-wq/moonmarkdown@0.2.0`, published through Mooncakes.
Upstream repository: https://gitlink.org.cn/oillee/moonmarkdown

Original `inline/parser.mbt` SHA-256:
`07cf6166ca134ff6d26d647d547aef1bd22c336fac9b46f111e76f33e010d510`

The original parser and inline tests are retained. `LICENSE` contains its MIT
license and copyright notice. Types and utility functions still come from the
pinned upstream package; this is not a fork of the whole Markdown implementation.

Before delimiter matching, a source pass records each candidate metadata
boundary's original offset and link/image opener offset. It uses the pinned
parser's first-closing-bracket and balanced-parenthesis rules, skipping escaped
brackets and code spans. **Source bytes remain immutable**, including boundaries
that only look like metadata but eventually become visible text.

Speculative delimiter matching consults this context to retain legacy metadata
join semantics (LF -> space, CRLF -> newline). Recursive parser slices inherit
only ownership whose opener is within that same slice, even when a speculative
closing delimiter truncates the destination. A failed construct does not change
ownership. When a successful construct consumes an opener but leaves its
boundary outside, ownership is revoked in the remaining context, restoring
that visible boundary's eligibility. Destination/title text is normalized only
when consumed; visible text applies the selected context's join semantics.
This avoids normalizing orphan destination-shaped text and avoids turning
metadata-only boundaries into rendered breaks.

Ordinary soft newlines retain the original delimiter rule, including in mixed
paragraphs. The original opener rule is unchanged; no sentinel, injected escape,
or recursive whole-item retry is used.

The collector separately counts promoted breaks that actually reach paragraph
text runs. Decoded-image alternative text is not rendered and does not count;
unresolved-image fallback text does. Task finalization uses the new mapping
only when this count is nonzero. Metadata-only boundaries therefore retain
legacy task image omission even though the source had trailing spaces.
List task selection and trimming are bound to the first emitted `MdParagraph`,
including HTML-generated paragraphs, which always use the legacy finalizer.

Only authorized, unprotected paragraphs use this alias. It does not implement
full CommonMark delimiter rules. Original inline tests and mixed-boundary,
metadata-offset, title, label and task-image regressions cover this contract.

Remove this package when a pinned upstream release includes these corrections
and the local original tests, delimiter regressions, full Markdown suite, and
legacy/protected-path comparisons all pass. Do not edit `.mooncakes` in place.
