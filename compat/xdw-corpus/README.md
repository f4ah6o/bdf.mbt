# Pinned upstream XDW corpus comparison (local only)

This harness compares the **Rust CLI contract**, not genuine DocuWorks pixels.
The genuine capture verifier in `compat/xdw` keeps its three-JSON-argument API.
No arguments or option arguments to that executable dispatch here instead.
Never treat an upstream-parity PASS as evidence of DocuWorks fidelity.

## Prepare and run

Use the pinned MIT source revision in `manifest.json`. Build its CLI only after
review/approval in an isolated checkout, using its unchanged Cargo.lock and
`node compat/xdw-corpus/build-upstream.mjs /approved/pinned/source`.
The helper verifies the clean source commit and Cargo.lock before running
`cargo build --locked --offline -p ezpzxdw-cli` into an isolated target directory,
and writes a sidecar with revision/lock/binary hashes. The runner requires the
matching `.provenance.json` sidecar.
Registry dependencies must already be available; this harness never installs or
executes newly downloaded upstream software implicitly. A missing CLI is an
`upstream-build` error. Record the source revision, Cargo.lock and binary SHA256.

```sh
npm ci --ignore-scripts
export MOON_CORE_OVERRIDE=/path/to/matching/built/core  # only if your SDK needs it
export XDW_UPSTREAM_CLI="$PWD/_scratch/xdw-corpus/rust-target/debug/ezpzxdw"
node compat/xdw/verify.mjs --fetch
node compat/xdw/verify.mjs
node compat/xdw/verify.mjs --all
node --test compat/xdw-corpus/compare.test.mjs
node node_modules/@mizchi/actrun/dist/actrun.js workflow run .github/local/xdw-corpus.yml
```

Default inputs: `_scratch/xdw-corpus/documents`; output:
`_scratch/xdw-corpus/run/report.json`. `--corpus`, `--out`, `--upstream` override
these. Reports and publisher-derived output must stay beneath this checkout's
`_scratch`, never committed. `--fetch` explicitly enables public sample retrieval;
otherwise only local files are read. Redirects must stay on the pinned host and
cannot downgrade HTTPS. HTTP-only source URLs remain clearly visible in the
manifest; only exact pinned content hashes are accepted.

The fixed upstream manifest has 43 entries, including six defaults matching the
existing embedded test names. 32 retrieved sources have verified SHA256 pins;
11 unavailable sources retain null SHA and observed failure status. The user-revised
acceptance selects the acquired 32 with `--all`; the other 11 are separately
`EXCLUDED`, never PASS or mandatory fetch errors. All 32 must execute/report,
but their equality is not required. The six defaults must pass. A later
successful response cannot silently become a new golden: record and review its
hash before adding it to accepted inputs. Every selected document appears in the
report, including unreadable ones. Missing required inputs are errors,
not skips or passes. Original documents and derived output are not distributed;
upstream MIT licensing does not establish publisher-document redistribution.

## Comparison channels

- `pages`: all page/object placement lines from the CLI versus the existing
  MoonBit private document model. The diagnostic summary currently lacks the
  upstream signature-description lines; those appear as honest differences.
- `render`: per-page **fill/stroke/text/image drawing-kind counts**, obtained
  from upstream `render` and actual converted BDF operations. BDF child objects
  are walked with depth/instruction limits. Whitespace-only text commands are
  not counted, matching pinned Rust `char::is_whitespace`/`draw_text`; original
  BDF operation counts remain diagnostics. The CLI render path applies hidden
  filtering and has no include-hidden flag, so hidden-policy differences may
  still cause DIFF here, not a claim of hidden-text parity. This is not geometry, clip, image
  bytes or pixel equivalence. Upstream clip/resource/skipped/hidden counters are
  retained diagnostically, not falsely mapped to different BDF representations.
- `text`: upstream `text --include-hidden` versus actual BDF text commands in
  drawing order, with explicit geometric separators (baseline delta > current
  size * 0.5 or angle > 1 degree: newline; horizontal gap > size * 0.6: space).
  Whitespace-only no-ink records are excluded like upstream; all characters of
  nonblank runs remain verbatim, including leading/trailing spaces. This is an
  explicit acceptance-contract revision, NOT a fix to visible text or indexes.
  Default upstream visible text, stored BDF index text and their first difference
  remain diagnostics. Hidden-character removal was outside the original issue.

`text-layout.mjs` adapts BDF positions/transforms without inventing lost glyph
positions. BDF retains total advance, while upstream estimates its endpoint from
per-character `xs` and last-character width; determinant-based size scaling also
is not generally identical under anisotropy. Thus the adapter is not a claim of
complete `Display::text` numeric identity. Threshold-crossing differences stay
DIFF. Neither whitespace stripping nor reordering is used to force equality.

Every channel has PASS/DIFF and the first differing JSON path, with document ID
and record-kind keys such as `$.render[0].counts.stroke`. Values and raw outputs
remain local. A document passes only when all three channels match. Render
counts alone cannot detect reordered operations or geometrically wrong records.
The non-help upstream `json` command omits image bytes through serde(skip), so
its output is not a complete image-payload oracle either.

The private pages bridge is reproducible: `build-candidate.mjs` copies only
non-test `convert/xdw/*.mbt` source into ignored `generated/`, adds the committed
diagnostic template and builds that package. Source SHA256 values and candidate
commit are recorded with the report. Binder/document names are compared after
decoding Rust Debug or JSON string escapes, so quotes, backslashes and control
characters do not create serialization-only differences. The real `xdw_convert` implementation is
used unchanged; no private API is added to the product package. Generated code
and compiler output are disposable only after retaining evidence.

## Bounds and failures

Inputs are regular, root-contained files <=32 MiB with exact size, signature and
SHA256. Each upstream command is a separate process with a 90-second timeout,
60 CPU-second limit, 2 GiB address-space cap and 32 MiB output cap. Candidate
Node processes use a 512 MiB V8 heap cap and 8 GiB virtual-address cap (Node needs
reserved virtual space), the same time/output limits, <=128 MiB BDF output,
<=2000 pages, <=64 child depth, <=100000 object visits and <=1000000 drawing
records per page. Product XDW parser expansion limits remain active. These are
not a single document-wide memory accounting mechanism.

Exit 0 = all selected documents PASS; 1 = one or more DIFF without errors;
2 = configuration, fetch, build, oracle, candidate or parse error. Build/source
retrieval failures never count as successful comparisons. `--no-build` is only
for a retained, reviewed candidate build; current sources and the built JS hash
are checked against its build record, refusing stale artifacts. The record also
includes all local MoonBit sources/manifests (including untracked source files),
core/dependency source trees, SDK binary identities, Node and npm runtime bytes,
and the candidate adapter. HEAD changes, even docs-only commits, require a
rebuild. This is a strict freshness check, not reproducible-build attestation.

## Initial measured outcome (2026-11-17)

The six defaults execute all three channels: **4 PASS / 2 DIFF / 0 ERROR**.
Okinawa's text index uses spaces where upstream uses line breaks. Koto also has
that text difference and 162 candidate stroke operations absent from the
upstream count. Expectations were not weakened to turn these into passes.

All 43 entries: **8 PASS / 24 DIFF / 11 fetch ERROR**. All 32 locally retrieved
files were compared; eleven unavailable sources are explicit failures. These
counts describe the comparison subset above, not all renderer properties.
At that historical revision the six-PASS criterion was unmet and the local
job failed. These figures do not describe the revised acceptance below.

Verification is fixed to code `3b68d1f5` (review-corrected). Re-execution produced
the same 4/2/0 and 8/24/11 outcomes and expected exit codes 1 and 2. Scoped
`convert/xdw` tests pass 69/69 on JS, wasm-gc and native. Contract/genuine-gate
checks pass 83 tests with one existing Windows-only skip on Linux; the new
corpus contracts pass 12/12. Local workflow lint passes. The local workflow was
also executed: contract step succeeds and corpus step fails on the two real
differences, as intended. Independent code review approved the corrected code.
No upstream samples, derived document content, product release or deployment
is published by these commands or this change.

## Revised acceptance and verified corrections (2026-11-17)

Unavailable 11 inputs are excluded as directed by the user. Two default documents
remained, with multiple causes: generic BDF index separators differ from the
upstream layout extractor; whitespace-only records differ in representation;
and bitmap-less BITBLT/STRETCHBLT incorrectly emitted strokes. The latter is
fixed in the product with ROP-specific fill-only handling (unknown ROPs warn).
Separately discovered stock pen cosmetic/null flags are corrected for stock
WHITE/BLACK/NULL/DC pens; this bug was not the cause of Koto's extra strokes.
Synthetic regressions exercise both blit opcodes, supported ROPs, null brushes,
white-AND no-op, unsupported ROP and all four stock pens.

Fixed code `ade5dbcd`: default6 **6 PASS / 0 DIFF / 0 ERROR**; required32
**18 PASS / 14 DIFF / 0 ERROR**, plus **11 EXCLUDED**. pages: 0 differences;
render: 14; text: 8. All 32 executed; no source failed or silently passed.
Full-repository check/test/build pass on JS (7197 tests), wasm-gc (7112) and
native (7110), including the stock/blit/hatch regressions. The 14 harness
contracts and existing genuine gate tests (73 PASS, one existing Windows-only
skip on Linux) pass. The actual local job completes both steps successfully.
Independent review APPROVE includes preservation of hatch approximation warnings.

The local corpus issue is done under this expressly revised scope, not because
all documents or rendering properties match. The 14 differences, 11 exclusions,
visible-index diagnostics and endpoint/transform limitations remain recorded.
The product corrections follow fixed upstream `emf.rs`; its MIT notice remains
in `licenses/EZPZFile-xdw.txt`. No publisher sample or derived document is added.
The earlier published draft PR is not equivalent to these unpushed local commits.
