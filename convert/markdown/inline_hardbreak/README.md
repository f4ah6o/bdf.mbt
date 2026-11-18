# Scoped MoonMarkdown inline parser patch

This package vendors the **inline parser only** from
`oilleelssq-wq/moonmarkdown@0.2.0`, published through Mooncakes.
Upstream repository: https://gitlink.org.cn/oillee/moonmarkdown

Original `inline/parser.mbt` SHA-256:
`07cf6166ca134ff6d26d647d547aef1bd22c336fac9b46f111e76f33e010d510`

The original parser and inline tests are retained. `LICENSE` contains its MIT
license and copyright notice. Types and utility functions still come from the
pinned upstream package; this is not a fork of the whole Markdown implementation.

Exactly two conditions differ in `try_emphasis`:
- opener whitespace rejection includes CR (LF was already rejected);
- closer whitespace rejection includes LF and CR (space/tab were already rejected).

These are delimiter-flanking whitespace corrections, not injected escapes or
synthetic spaces. Only the newly authorized two-space LF/CRLF paragraph path
uses this alias. Legacy comparisons and protected paragraphs continue using the
unmodified upstream inline package. This does not claim full CommonMark parity.

Remove this package when a pinned upstream release includes these corrections
and the local original tests, delimiter regressions, full Markdown suite, and
legacy/protected-path comparisons all pass. Do not edit `.mooncakes` in place.
