# Conformance reference and observations

`build_reference()` returns the immutable 248-case synthetic suite from
`shibukawa/bdf` commit `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`.
`Suite::artifacts()` exposes its original `suite.json` bytes and 248 inputs;
`write_to(callback)` writes inputs first and the manifest last. `read_from(callback)`
validates the manifest before requesting inputs and propagates callback failures.
These APIs are pure except for the explicit caller callbacks and work on JS,
wasm-gc and native. They do not pretend to offer cross-platform filesystem I/O.

`observe(kind, bytes)` uses this implementation's actual core reader and object
instruction validation. A malformed known kind returns an error expectation;
an unknown kind raises. `Suite::compare()` returns both the reference expectation
and actual observation. Human-readable error messages are non-normative; every
other field, including error stage and successfully walked instruction count,
participates in comparison. A reference mismatch is **not** rewritten as success.

This is deliberately not named `Build` with implied complete Go compatibility.
The pinned reference contains 174 objects, 4 path collections and 70 single-file
inputs (34 open/decode successes, 214 errors). Current readers match 235 cases and
differ on 13. See [the classified differences](../compat/conformance/differences.md).
These include one lexical `1.0` acceptance difference, omitted-field defaults,
trailing bytes and earlier part-validation failures, not 13 equivalent passes.
No shared core validation has been relaxed to produce this suite.

`Suite::with_case(case, bytes)` adds a caller-supplied case only if its explicit
expected result matches the current reader. Existing IDs/paths cannot be replaced.
This is an explicit alternative to Go's directory scanning, not an automatic
claim that all supplied documents are valid. It changes generator provenance to
`bdf-moonbit/reference-plus-caller`; the pinned cases remain unchanged.

## Boundaries

Manifest size is at most 4 MiB, cases at most 4096, each input at most 16 MiB and
total input bytes at most 64 MiB. Paths are flat `inputs/<ASCII-name>.bin`; absolute,
traversal, drive, backslash and duplicate paths/IDs are rejected. Callbacks must
apply physical filesystem protections and pre-read limits themselves. The public
Node adapter does this explicitly, refuses overwrite/symlinks and checks every
written artifact's hash after rereading through the MoonBit API. It is for a
caller-owned directory without concurrent hostile mutation, not a filesystem
sandbox or atomic transaction. A failed write can leave a partial new directory.
Input-byte bounds do not assert a universal decompression memory/time bound.

See [reproduction and filesystem commands](../compat/conformance/README.md).
The embedded `reference.bin` is a deterministic packaging of independent Go
outputs, covered by the upstream MIT notice in
[`licenses/Shibukawa-bdf.txt`](../licenses/Shibukawa-bdf.txt). Generated MoonBit
embedding code is ignored and reconstructed by the package pre-build step.
