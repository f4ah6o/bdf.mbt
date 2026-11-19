# BDF-to-Markdown exact-output audit

This harness compares `export/markdown`, **not** the Markdown-to-BDF converter.
It does not assert parity merely because both implementations return success.

## Reproduction

1. Obtain the official `shibukawa/bdf` archive at
   `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22` (MIT;
   `licenses/Shibukawa-bdf.txt`). Verify archive SHA-256
   `796a660a8941b3c31ad90c289033e7c8279922c38a72816f0b6a51a6da93ea60`.
2. Extract into a new, empty private working directory. Never reuse or modify an
   existing source tree: known source hashes are checked, but extra Go files are
   not currently rejected by the verifier. With Go 1.27.0 and previously
   verified dependencies, run from that upstream directory:
   `GOTOOLCHAIN=local GOPROXY=off GOSUMDB=off /path/to/go1.27/bin/go build -o /path/to/oracle /path/to/bdf.mbt/compat/markdown/export-audit-oracle.go`.
   The wrapper only reads BDF files and exports Markdown and attachments in JSON.
3. In this repository run `moon build compat/markdown/export-audit --target js`,
   then `node compat/markdown/export-audit-test.mjs`.
4. Run `node compat/markdown/export-audit.mjs --run UPSTREAM_ROOT ORACLE_BIN NEW_OUTPUT_DIR`.
   Output must not exist. Source and fixture SHA-256 inventories are verified
   before execution; missing or extra BDF fixtures are rejected.

The six explicit profiles are default, keep-running, internal-links,
images-none, tables-files and tables-none. Both sides receive equivalent
options: the Go image callback returns `images/NAME`, matching the candidate's
zip image naming; the Go file callback preserves CSV names. This is an output
configuration, not post-hoc path normalization. The default audit includes
image/file callbacks, unlike a nil-callback Go `Options{}` request.

Each case retains the exact Markdown, attachment names/base64 bytes, warning
sequence and views/images/tables counters. Attachment lists alone are sorted
by name because their callback order is not the public file identity; duplicate
names are rejected. There is **no** Markdown whitespace, table separator,
font-style, image-alt, warning or attachment-content normalization.

Each subprocess has a 15-second timeout and 32 MiB stdout cap. Process,
reader/export failures are recorded separately from successful output and never
count as parity. `both-error` does not diagnose encryption: the 24 encrypted
input failures below were classified by inspecting their fixtures, not by an
independent encrypted-input status (the candidate reports generic Unsupported). The summary is an audit, not a passing test: inspect
`counts` and individual `differences`; exit success means the audit completed.
The 134-fixture inventory includes historical out-of-porting-scope EPUB,
Gerber, KiCad and music examples. Their results must be reported separately
when discussing maintained-scope coverage, not silently removed.

Explicit views, empty skip-role lists, images-embed, invalid options and
callback failures are outside these six profiles. Their API contracts are not
claimed tested or compatible.

## Initial finding (runtime main 67ea8d38)

134 fixtures × 6 profiles = 804 cases: 77 exact, 703 different, 24 both-error.
The 24 errors are four encrypted inputs in every profile. Default has 14 exact,
116 different, four both-error. These totals are **not** a claim that the
remaining cases differ semantically: strict byte comparison also catches
harmless separators and whitespace.

Confirmed substantive gaps include:

- `docx/basic.bdf` and `markdown/basic.bdf`: font-derived bold/italic/code,
  superscript/subscript, nested lists/quotes/code structure and mixed-image
  placement differ.
- `pptx/features.bdf`: four upstream chart-data tables are absent (`tables=4`
  versus `0`); this is a table-resource export gap, not a chart rendering test.
- `xlsx/basic.bdf`: Big sheet rows 137 and 272 disappear at tile boundaries.
  This is data loss, independent of font-formatting/separator differences.
- Three Parquet fixtures in tables-files mode report unsupported codec/encoding
  warnings upstream that the candidate does not report because it does not
  process the corresponding table resources.

The original local issue remains open. Existing package tests passed 41/41 on
JS, wasm-gc and native, but did not catch the corpus findings. No runtime change
is included in this initial audit. Raw evidence is retained separately; a first
partial run with a wrong image callback prefix is invalid and not counted.

Maintained-scope stratification: excluding the 12 historical EPUB/Gerber/KiCad/
music fixtures leaves 122 inputs × 6 profiles = 732 cases: 71 exact,
637 different and 24 both-error. Historical cases are 6 exact and 66 different.
All 804 saved outputs were revalidated with the final strict output-shape and
comparison checks, including every expected fixture/profile identity once.

## Tile-boundary correction

A subsequent bounded fix lets a later nonempty cell replace an incomplete empty
placeholder left by an earlier clipped tile. Complete values (including empty
strings) and the first nonempty value keep their precedence. No render/core or
converter behavior changes. Regression tests fail twice before the correction
and pass 44/44 on each of JS, wasm-gc and native afterward.

Re-running all 804 cases changes only four fixtures across six profiles: 36
blank table rows regain their contents. All other Markdown lines, attachment
bytes/names, warnings and counters are unchanged. The raw exact/different/error
totals remain 77/703/24 because other differences persist. Thirty restored rows
match upstream lines exactly; six demo-profile rows still lack upstream bold
markers. This is not a new parity pass and the original issue stays open.
