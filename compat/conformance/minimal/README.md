# Minimized reader-policy controls

This is a **classification/regression probe**, not a relaxed conformance suite.
The original 248 inputs and expectations in `conformance/reference.bin` remain
unchanged. Their score remains **235 matching / 13 different**. This directory
separates composite failures into 42 tiny self-authored inputs; it does not use
private documents. The input content hashes are valid where a baseline intends
to be valid (the empty part uses SHA-256(empty)'s first 16 bytes).

```sh
python3 compat/conformance/minimal/generate.py NEW_INPUT_DIR core/reference_policy_wbtest.mbt
moonfmt -w core/reference_policy_wbtest.mbt
moon build compat/conformance --target js
node compat/conformance/minimal/run.mjs NEW_INPUT_DIR NEW_CANDIDATE_REPORT.json
node compat/conformance/minimal/compare.mjs NEW_CANDIDATE_REPORT.json NEW_COMPARISON.json
node --test compat/conformance/minimal/cli.test.mjs
moon test core --target js
moon test core --target wasm-gc
moon test core --target native
moon test conformance --target js
moon test conformance --target wasm-gc
moon test conformance --target native
```

`generate.py`'s policy sets are explicit current-reader decisions, not expectations
read back from candidate execution. The generated tests check both manifest parsing
and single-file opening independently, distinguishing early parsing from container
range checks. Object controls check exact, trailing and truncated buffers.
`run.mjs` checks each generated input's size/hash before invoking the public
conformance observer. Fixed-Go observations are retained separately; differences
are reported, never converted into matches. The runner is for these trusted, immutable local synthetic files, not a sandbox
for concurrent hostile filesystem changes. No production core implementation is
modified by this investigation.

## Authorities and interpretation

Normative reference: `docs/spec.md` in upstream commit
[`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`](https://github.com/shibukawa/bdf/blob/a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22/docs/spec.md),
SHA-256 `ac7bc5a7cc7ac1f96fe5609a7625ece0363edc3b407426262c0b393b7e70f8ae`.
Source references use that same commit (`manifest.go`, `reader.go`, `hash.go`,
`decode.go`, `conformance/inputs.go`). The original Go behavior is evidence of
interoperability, not an authority overriding an explicit format requirement.
In particular, lowercase hash syntax is in **§4's numeric/range bullets**, not
§4.2 (which is layer roles at this revision).

## Decisions for all original 13 differences

| Original case | Isolating controls | Actual failure / cause | Decision and basis |
|---|---|---|---|
| `json/null-part` | `null-part`, `part-complete` | Manifest parse requires a part object and explicit hash/metadata; Go zero-initializes a null struct element. | **Retain rejection.** A null entry cannot supply §4's required 32-lowercase-hex hash. Do not synthesize a zero-hash part. |
| `json/opset-1` | `parts-omitted`, `opset-one-complete` | The original lacks `parts`; the supported `opset:1` itself is not rejected. | **Retain explicit parts policy.** Go nil-slice defaults are not assumed by this API. §1/§4 explicitly permit omitted/zero opset, but do not equally explicitly require or forbid omission of an empty parts list. This is a documented compatibility restriction, not a spec-mandated rejection. |
| `json/part-name-uppercase` | `part-uppercase` with all metadata; missing-t/len/size separately | Uppercase fails hash syntax; the composite original additionally lacks metadata. | **Retain lowercase rejection**, explicitly required by §4 before hash-derived URLs/paths are used. Separately retain explicit t/len/size API fields; their default policy is not inferred solely from the hash rule. |
| `json/short-run` | valid sheet; short/extra/empty/null run; missing-id/kind; null layer | Original first fails missing parts. After repair, id/kind, layer and run shape are independent failures. | **Retain structured validation.** §4 describes `[count,size]` pairs and bounds count/size; unknown/missing view kind is not guessed. Exact pair arity/default handling is current API policy, not a quoted MUST-reject rule for extra elements. |
| `json/version-not-integer` | `version-1`, `1dot0`, `1e0`, `1dot5`, `0`, `2` | Go JSON int unmarshalling rejects lexical decimal/exponent tokens; MoonBit compares the parsed number with 1. | **Retain numeric 1 acceptance.** §1/§4 require version value 1, without an explicit decimal/exponent lexical ban. 1.5, 0 and 2 remain rejected. No claim that Go accepts the same representation. |
| `json/whitespace` | `parts-omitted`, `whitespace-complete` | Missing parts, not surrounding JSON whitespace. | **Retain explicit parts policy**, same limitation as above; complete manifests with JSON whitespace succeed. |
| `object/trailing-bytes` | exact/trailing/truncated object | Go returns the bounded opstream and ignores the extra byte; MoonBit requires the object buffer to be fully consumed. | **Retain exact-buffer policy.** §5 describes an object ending after opsLen bytes but does not explicitly say all trailing bytes MUST be rejected. Treat the choice as a documented strict decode boundary, not fabricated normative wording. |
| `part/negative-size` | valid identity and raw-DEFLATE empty parts, each with size 0 vs −1 | MoonBit rejects negative expanded size during manifest parse. Go identity bypasses size checking and reads successfully; Go DEFLATE rejects the negative size at read, matching the original case. | **Retain nonnegative size and early failure.** Byte counts cannot be negative; avoid invalid allocation/decompression metadata. Timing is an API policy, not parity. |
| `part/range-negative-length` | valid part vs len -1 | Manifest parse rejects stored byte length; Go read fails later. | **Retain nonnegative length** for safe ranges. |
| `part/range-negative-offset` | valid part vs off -1 | Manifest parse rejects negative offset; Go read fails later. | **Retain nonnegative offset** into the parts region (§3.3). |
| `part/range-offset-overflows` | off 2^31 and 2^63−1 | MoonBit checks signed Int32 representation before file bounds; Go's int64 field can hold a larger number and fails at read. | **Retain the documented Int32 implementation limit.** This is narrower than wire u64/range possibilities, not a wire-format rule. A future large-file API requires separate design, not unchecked conversion. |
| `part/range-past-the-end` | len 1 with zero payload | Manifest parses; open_single rejects the out-of-file range, Go delays to read. | **Retain eager single-file range validation** to return a usable bounded Document. No original expectation is rewritten. |
| `part/unknown-encoding` | t=img with enc=brotli vs identity | Current manifest API supports identity/deflate-raw only and rejects the unsupported encoding at open; Go opens then errors reading. | **Retain this supported-encoding policy** for the current API. §4 encoding vocabulary and unknown type rules are distinct. Do not silently treat unsupported compressed bytes as identity. |

These decisions preserve the current API without weakening a guard or changing
reference expectations. They are not a claim that every compatibility restriction
is demanded by the specification. Any future widening requires separately reviewed
API, allocation and negative-case behavior.

## Additional finding, outside the original 13

`part-unknown-kind` uses a valid unreferenced `t: "future-extension"` with identity
encoding and opens successfully, preserving §4's rule that unknown part type alone
must not prevent opening. `part-unknown-kind-encoding` changes the encoding to
brotli and is rejected by current eager encoding validation. Fixed Go lazily loads
parts, so its open/read stage can differ here.

The intersection of **unreferenced unknown type + unsupported encoding** is an
explicitly unresolved forward-compatibility policy question. The unknown-type
sentence alone does not establish that arbitrary encodings must be accepted or
allocated. No runtime change is made, no spec-compliance success is claimed for
this intersection, and it is not folded into the original thirteen decisions.


## Independently executed oracle

`oracle.json` records all 42 fixed-Go observations and input SHA-256/size/kind.
It was derived from a separate execution of the pinned Go `Observe`, not from
MoonBit results. Copy `oracle-main.go` to `cmd/minimal-oracle/main.go` in a
separate verified upstream checkout and run:

```sh
GOPROXY=off go run ./cmd/minimal-oracle NEW_INPUT_DIR NEW_GO_REPORT.json
```

Verify the checkout against `../upstream-source-sha256.json` first; do not execute
an unverified checkout. The package needs the original Go 1.27 toolchain and
locked dependencies. Source licensing is covered by the existing upstream MIT
notice. The generator and probe driver are self-authored.

The final minimized comparison is **17 matching / 25 different**, not 42 passes.
These are new controls (including valid baselines) and are not substitutes for
the original **235 / 13** score. Comparison ignores only non-normative error
messages, preserves all expected/actual fields, and rejects input hash/size/kind
or case-coverage drift. CLI negative tests reject traversal, missing coverage,
changed hashes and output overwrite. No tests convert a Go mismatch into a pass;
policy regression success is explicitly distinct from conformance agreement.

Evidence rows require a complete typed observation. Successful single-document
observations explicitly include `views` and, for up to eight parts, `reads`.
The runner materializes empty arrays omitted by the public observer. Comparison
normalizes only those explicit empty arrays to the pinned oracle's omission
convention; absent required arrays in candidate evidence are rejected before
scoring. Read outcomes cover every part for the bounded small-part case.
