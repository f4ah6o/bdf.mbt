# Split migration measurements

These measurements are evidence for the isolated migration, not portable CI
performance guarantees. The baseline is Git commit
`ab0b102ced2ef6e43bdb00590daff83d0f316986`. The measurements were made on
2026-11-13 using the pinned Go 1.27.0 Linux ARM64 binary under the approved
Ubuntu QEMU 8.2.2 on an x86-64 host.

## Data size

The baseline's 804 fixture JSON files and 512 shared `.pk`/`.idx` files total
205,578,324 bytes of file content. The replacement's `inputs.data` (247,414),
`notes.data` (26,169), and four lock/inventory manifests (409,555) total
683,138 bytes, 99.67% less for this scope. The values exclude the separately
provisioned Go toolchain, upstream checkout, oracle binary, emulator, source
scripts, npm dependencies and temporary generated output; they are not Git
pack or filesystem-block sizes.

## Integrity and coverage

With the old files absent from the worktree, a fresh run's migration audit
read the fixed Git baseline and compared all 804 selected fixtures exactly:
804 equal, 0 missing or unequal, 316,370 comparison units, including 264
retained notes cases. All six generated sideproducts matched their locked
contents and explicit correspondence checks. The separately retained oversized
border input is covered by its rejection regression. The old files remain
recoverable from the baseline Git commit.

The full compatibility suite completed with 144,298 render IDs distributed
across four shards (36,066 / 36,100 / 36,079 / 36,053), with exact ordered ID
and ownership manifests. Its original 27 XLSX/OOXML verifiers ran along with
fixture-store, emission and shard checks. The separate shard PBT completed 16
checks. Table and picture visual smoke tests on a retained generated run passed
at 0.00% pixel difference for their sampled viewports; they are not an
exhaustive visual comparison.

One independent fresh run had 92 of 264 raw note BDFs differ byte-for-byte
from the static expectations. That count is not a semantic classification of
those differences. All 264 original notes values were selected unconditionally
and compared unchanged; generated raw notes were still checked for input,
options, BDF structure and part integrity.
The final code's second fresh run had 89 raw note differences; its independent
Git audit again found 804/804 selected values equal and 316,370 comparison
units. Both runs contained the same 810 raw output names, and only the three
raw notes files differed between the runs. The second run's case IDs and raw
hashes are retained in [evidence-20261113.json](evidence-20261113.json).

## Timing

An offline cold Go build took 21.55 seconds and a subsequent build with the Go
cache took 4.63 seconds; both produced the locked binary hash. These builds
were measured during other work and are not controlled benchmarks. With the
cold-built binary, a full post-removal `npm run test:xlsx-compat` took 1,214.03
seconds wall time: 880.146 seconds for fresh generation and 333.328 seconds for
validation and the suite. No generated expectations were cached. The baseline
full compatibility run recorded 334.41 seconds without fresh generation.
The second run, using the cached build but fresh generated expectations,
completed in 1,273.42 seconds: 839.622 seconds generating and 433.129 seconds
validating and testing. It overlapped another QEMU generation and a Git audit,
so its timing is not directly comparable with the first run.
The independent fresh `npm run test:xlsx-visual` run passed the table visual
checks at 0.00% difference and took 1,049.02 seconds: 1,015.719 seconds
generating and 33.122 seconds validating and testing. Its generation overlapped
the second compatibility run. The earlier picture visual smoke used a retained
generated run and took 97.95 seconds for table and picture checks together;
the complete aggregate local visual workflow had not yet been run at that stage.

## Integrated main visual gate

After the historical `f1b053fb` visual failure, the existing clipboard event
test fix from PR #36 was incorporated through a merge with main. On clean
verification commit `df218f258aa745bdb1c609c3b25783818d2aa954` (parents
`f1b053fb2dceca775ac151c91b62086dd74cca78` and
`d13b9578c86982cb6ea0d955f678c16e2edc84e9`), the complete local visual gate
passed in 49m15s. This was a selected visual gate, so the local runner's
overall result was `PARTIAL-PASS`, exit 0, rather than a full local-gates pass.
The prior `f1b053fb` gate failure remains a failure.

Three separate fresh oracle runs reported 80, 89 and 80 raw note BDF
differences out of 264, respectively; these remain unclassified and do not
change the original retained notes expectations. The compatibility suite ran
144,298 render IDs in four shards: 36,066 / 36,100 / 36,079 / 36,053.
The clipboard-containing visual comparison also passed separately in 339.68s.
The local evidence directory was `/tmp/xlsx-main-visual-gate`, including the
runner manifest and individual actrun step logs; these temporary files are not
part of the repository.

After that run, main advanced to `36eaa79b8c805ab47ee80df6f6ff530791e5da15`.
Its merge `f918163e51913ed8de79061f9c08c5a8567836b5` adds only issue-state
documents, roadmap documents, and the local roadmap validator and its tests
relative to the verified commit. It changes no XLSX oracle, verifier, visual
test, browser code, visual workflow, local gate runner or package script.
On the merge, the roadmap tests passed 3/3, the roadmap validator checked 45
issues, the local runner tests passed 50/50 with the pinned build and emulator,
and the XLSX oracle negative-path test passed. The visual gate was not rerun
for this documentation and roadmap-validator-only difference.

## Remaining local gates and conditional probe

On clean PR head `b3ff51d14c1bfccca619779c932a529b3d8ee928`, the six local
gates other than visual passed in 469.49s: self-test, workflow-lint, ci/test,
ci/demo, parity and site. The `ci/test` target counts were 3,347 for JS and
3,265 each for wasm-gc and native, all passing. This was a selected subset and
the runner recorded `PARTIAL-PASS`, exit 0. The visual gate was not rerun;
the separately recorded `df218f25` visual pass covers the unchanged visual
execution paths at `b3ff51d1`. Local evidence is in
`/tmp/xlsx-resume-local-ci-b3`; it is not part of the repository.

An independent review found that the conditional diagnostic still enumerated
the removed checkout fixtures. The diagnostic now uses the locked inventory and
can be invoked through the fresh oracle wrapper. The previous Git baseline and
the locked inventory contain the same 59 eligible fixture names. A fresh
wrapper run processed the first case of all 59 fixtures: 57 compared with zero
reported differences, two unsupported and none skipped. The new inventory and
unknown-name regression check also passed separately against that run's
receipt. The pre-existing visual pass predates this additional check; it was
not represented as having run it. The diagnostic's existing comparisons,
ordering and tolerance behavior were not changed.

## 2026-11-15 macOS / Linux ARM64 recheck

At local main `a10bcf30`, the pinned Go 1.27.0 toolchain on macOS ARM64
cross-compiled the Linux ARM64 oracle. Its SHA-256 was exactly
`6425c89b0af6753bfc03735695f655e7d4d11c7fcaab33b325049fe2b6fc7035`.
A Linux ARM64 Docker container (`node:26-bookworm-slim`, Node 26.13.1,
image digest `sha256:5df79989ed685e09f0a98019db4cebfb22fb9df1a53c0161664a011f7ff6b0f1`)
generated the expectations natively; no emulator or changed lock was used.
The independent `audit-migration.mjs` on the host compared the retained fresh
run `56f24a18-5a3e-4901-a91a-0ba3fd8ec1f0` against the fixed Git baseline:
804/804 fixtures equal, 316,370 comparison units, 264 notes cases and six
sideproducts. The run reported 76/264 raw notes BDF differences, which remain
unclassified; the verifier selected the original retained notes expectations.

Using this same retained run rather than generating a second one, the macOS
Chromium `visual-barrier-test.mjs` passed, and `visual-compare.mjs` reported
0.00% at every viewport for both the converted and MoonBit renderers. This is
a targeted XLSX visual comparison, not a rerun of the aggregate visual gate.
The oracle identity, inventory, missing-file and corruption checks and the 11
pre-execution identity rejection checks also passed on the host.

The fresh `npm run test:xlsx-compat` run completed successfully: generation
took 46.687 seconds and verification took 301.118 seconds, including 144,298
render IDs across four shards (36,066 / 36,100 / 36,079 / 36,053). During the
run the container's cumulative cgroup `memory.peak` reached at least
5,916,819,456 bytes. That whole-container figure includes concurrent workers
and cache; it is not directly comparable to the historical single-process
maximum RSS in [the original storage measurements](../../../docs/xlsx-fixture-storage.md).
These timings were not controlled benchmarks.

## 2026-11-16 reproducible oracle replacement

The previously recorded `6425c89b…` executable is no longer available. An
attempt to provision it from the documented fixed inputs instead produced
`ff8cdade0ecc6413c48bd226d1057352b02eb658f3805d6a18abacae82a02686`.
The cause of the earlier binary difference remains unknown; the prior results
above and `evidence-20261113.json` have not been rewritten.

The replacement was independently reproduced with Go 1.27.0 on Linux AMD64
and macOS ARM64, both targeting Linux ARM64/v8.0 with CGO disabled. The Linux
run also used a new empty compiler cache and distinct temporary/output paths;
the macOS run downloaded the official Go toolchain and dependencies into a
fresh setup. All three builds produced the same 23,176,796-byte executable and
Go build ID. The pinned upstream, 726 adapter source hashes, 16 runtime seed
hashes and every other build identity field matched the existing lock.
The adapter sources and build script are identical between the DOCX candidate
`5b69f08` used for these builds and the `d97016c` base of this update.
[rebuild-20261116.json](rebuild-20261116.json) records the exact identifiers and
provenance limits. The executable contains 724 pinned generation tests; the
source-file and test counts are not interchangeable.

This replacement changes only the exact executable pin, not the historical
fixture contract. The fixed Git baseline, strict typed value hashes, bundled
inputs and retained notes, sideproducts, verifier/render inventories and
approved QEMU executable hash remain unchanged. Historical proposal and
asset-creation tools still refer to their original binary; they are not the
current provisioning path. Use `tools/build-oracle.py` as documented in the
README and never bypass an identity rejection by editing a generated receipt.

The replacement then passed a fresh historical audit against Git baseline
`ab0b102ced2ef6e43bdb00590daff83d0f316986`: 804/804 fixtures equal,
316,370 comparison units, 264 retained notes and six sideproducts, zero
failures. Negative identity/bundle/inventory/corruption checks passed, as did
50/50 local-runner tests with the actual binary and approved QEMU configured.

The complete selected `visual` gate passed in 34m34s (exit 0), including
144,298 render cases over eight runtime shards and the separate historical
four-shard ownership assertion. This was `d97016c` plus the exact pin/guard
update, not the DOCX candidate or latest main. The runner correctly reports
`PARTIAL-PASS` because only `visual` was selected; this is not an all-gates or
release result. Each suite generated a fresh run rather than reusing the audit
output. Raw note differences were 81/264 for the audit and 90/264, 81/264 and
87/264 for the picture, table-visual and compatibility runs respectively.
They remain unclassified, with the original retained notes selected unchanged.
[evidence-20261116.json](evidence-20261116.json) records the independent audit,
run IDs and receipt digests. No historical fixture expectation was updated.
