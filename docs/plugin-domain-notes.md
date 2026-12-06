# Plugin Domain Notes (Judgment-Only)

Rules enforceable by code/tests live in `plugin/src/contract.js`, `plugin/src/adapter-options.js`, and `plugin/test/api-surface-lint.test.mjs`. Keep only these judgment calls in mind:

1. **Untrusted input threat model**: Plugins run with Worker authority (not sandboxed). Never evaluate scripts, parse HTML as markup, fetch URLs, or touch DOM APIs. Reject unsafe constructs explicitly with `ConvertError(msg, "invalid-input")` or `"too-large"` instead of silently dropping them.
2. **Visual & layout fidelity**: Draw edges/connectors *before* nodes so node shapes sit cleanly on top. Compute bounding boxes with CJK-aware text width estimates (`advance`) so Japanese/Unicode labels do not clip or overlap.
3. **Determinism & isolation**: Never use wall-clock time, randomness, or mutable module-level state in `detect` or `convert`. Identical input must produce byte-identical BDF output.
4. **Error discipline**: Throw `ConvertError` with `.code` set (`"invalid-input"`, `"too-large"`, `"invalid-options"`). Do not swallow parser errors or return empty/broken BDF bytes.
