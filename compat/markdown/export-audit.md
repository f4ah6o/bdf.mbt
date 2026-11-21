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

## Related DATA regression

The related-table check reuses the JS audit probe and the pinned Go Markdown
oracle above. It extracts the nine verified public BDFs under `testdata/parquet/`
from the same upstream archive. The harness verifies their hashes from
`export-audit-upstream.json`, as well as the matching standalone Parquet fixtures
and their generator `test/parquet/gen.py` from `related-data-upstream.json`.
The preparation helper checks that each embedded Parquet part is byte-identical
to the corresponding standalone input. It writes related FIGURE/DATA wrappers
and the 99/100/101-row controls into a temporary directory. No binary fixtures,
generated comparison results or new CI job are required.

Use Python 3.10+, Node, and the pinned Go 1.27 toolchain with offline dependencies.
Use a freshly extracted and verified upstream tree as described in
[Reproduction](#reproduction). From the product root, run:

```sh
moon build compat/markdown/export-audit --target js
python3 compat/markdown/related-data-test.py /path/to/verified/upstream \
  --go /path/to/go1.27/bin/go
```

Use `--candidate /path/to/export-audit.mjs` to reuse an audit build with the
identical product runtime, or to compare a local candidate. The regular run
checks 54 public conditions, 27 related conditions, nine boundary conditions
and twenty-six mutation controls. Three further controls rerun the complete
validation, including mutation preparation, with CR, CRLF, and mixed line
endings in the previews. It compares headers and row counts against the
source table manifest, and representative logical values against the pinned
input values. Every CSV cell is checked against the source generator or the
full Parquet decoder projection, accounting for the explicit UTC and number
format differences in `basic`, `legacy`, and `types`. The verifier checks all
preview cells against the verified table values. It selects the top-level
table using the pinned Go module's Goldmark GFM parser. The parser and text
check use the same Markdown with CRLF and bare CR normalized to LF. The
verifier checks the parsed column count and source line of each header and
body row, then compares the corresponding consecutive source lines. The structural
controls include blank lines, a separate paragraph, code fences, indentation,
a block quote, raw HTML, and a different same-sized table next to the preview. The preview may
retain its accurate binary abbreviation when CSV supplies the full field.
The 101-row
case requires the first 100
rows in Markdown and all 101 in the attachment. CSV must agree byte for byte
between `inline` (when it attaches) and `files`. A drawn table in the original
public BDF is checked separately from its related DATA attachment.

The Go Markdown reader is the reference for compatibility differences. It
produces CSV for six public inputs where nested and VARIANT values may
be blank or logical values may be rendered differently. It declines Brotli (`codecs`), DELTA_BINARY_PACKED (`encodings`), or Zstandard
(`types`) in three others. The Go **full Parquet converter** is a separate
reference. It reads the same parts, and its CSV agrees byte for byte for
`codecs`, `encodings`, `duckdb`, `geo`, `nested`, and `variant`. The
remaining checks use source-backed values, including DECIMAL scale, nested
values, timestamps, and UUID, interval and geometry projections. Formatted
CSV equality alone cannot prove that a binary value or CRS is recoverable.

In the third data row of `types`, `bin` holds 40 bytes (`00` through `27`
in hex). The full Go reference and the former CSV export show the first
32 bytes and the length. Related DATA CSV emits the complete lowercase hex
with a `0x` prefix for eligible unannotated binary values. The preview can
retain the abbreviated display. The audit still recognizes the exact old
prefix and length when comparing earlier builds. Blank cells, wrong prefixes
and wrong lengths fail the normal check. Use `--strict-binary` to require
all 40 bytes in the attachment.

The original BDF table part still contains the full value. To recover it
with the pinned upstream Go CLI, run
`bdf table -format parquet types.bdf data types.parquet` and read
`types.parquet` with a Parquet reader. Upstream Go callers can use
`Reader.Table("data")` to obtain the part bytes directly. This section records
the open Markdown acceptance work without changing the product export.

## 2026-11-21 closure audit

Re-ran the six profiles on the 134 hash-verified upstream fixtures with Go
1.27.0 and MoonBit 0.1.20261119. The reference is pinned upstream `a5e4d7a6`.
The candidate is `8b9e6ea9` plus the front-matter scalar fix.

| Scope | Cases | Exact | Different | Both error |
|---|---:|---:|---:|---:|
| Full inventory | 804 | 306 | 474 | 24 |
| Maintained formats | 732 | 306 | 402 | 24 |
| Historical formats | 72 | 0 | 72 | 0 |

Neither side had a one-sided error. Both exporters returned errors for the
four encrypted fixtures across all six profiles (`demo-encrypted.bdf` and
`segments/basic-{1,4,7}.bdf`). Of the different cases, 468 changed Markdown
text, 29 changed attachment lists or bytes, and 3 changed warnings. These
categories overlap. The DOCX, Markdown, and PPTX default examples still differ
in the Markdown text even where the attachments and counters match.

The same cases were compared to the MoonBit build of the immediate base
`8b9e6ea9` with the same comparison rules. The fix changes only front-matter
quoting for 11 fixtures across all six profiles. The Markdown body, attachment
names and bytes, counters, and warnings match the base in all 804 cases.
Pay particular attention to `markdown/basic.bdf` and `audio/tagged-mp3.bdf`,
whose `created` and `date` values respectively now decode as strings in YAML.

The [port issue](../../issues/done/20261109-text-markdownbdf.md) includes the
follow-ups for view selection and running text, text structure and links, and
tables, images and attachments. The pinned audit still reports exact-output
differences for this work.
