# P0 conversion entrypoint contract

Scope: the existing bytes API and PDF bridge, not a new host abstraction.
Worker code, BDF wire format and exported bridge arity are unchanged.

| Entry | Supported inputs and defaults | Interpretation and invalid values |
| --- | --- | --- |
| PDF direct | named String password=`""`, box=`crop`, kind=`fixed`, title=`""`; Bool no_text_index/no_share_prefix=false; source=`pdf` | Existing PDF parser validation; no pages parameter |
| PDF Worker | password from params, falling back to options.password when empty; params.box/kind/title; params.no_text_index/no_share_prefix | Only string `true` sets booleans. Empty strings use the existing PDF converter interpretation. options.pages is a separate Worker selection step |
| PDF convert/all | String-valued params.password/box/kind/title/no_text_index/no_share_prefix with direct defaults above | Known keys now reach direct API unchanged (booleans use exact `true`). Invalid known values receive existing direct errors with `pdf: ` prefix. Previously all these keys were ignored. params.pages/source and unknown keys remain ignored, not forwarded |
| DOCX direct | named String title=`""`, views=`both`, pages=`""` | Empty views means both; views outside both/pages/scroll raises DocxInvalid; pages uses existing parse_pages |
| DOCX Worker | params.title/views; options.pages | Existing direct interpretation; pages is not a params key here |
| DOCX convert/all | String-valued params.title/views/pages with direct defaults above | Known keys now reach direct API. Errors keep `docx: ` prefix; unknown keys remain ignored. Previously these keys were ignored |
| PDF bridge | bdf_wasm_pdf(base64Input, password), two String arguments | No new options arguments; base64 failure unchanged; existing conversion errors mapped as below |
| Generic bridge | bdf_wasm_convert(base64Input, name, format), three String arguments | No params added to ABI; existing behavior unchanged |

PDF bridge success keeps `ok: true`, numeric `pages`, and base64 String `bdf`.
It adds String `summary` and String-array `warnings` directly from PdfResult,
matching the generic bridge fields. No `protected` field is invented. Consumers
must read JSON by keys, not depend on serialization order. The regression tests
compare parsed JSON and verify the previous three fields retain their values.

Failure keeps `ok: false` and String `error`. Only exact known password-required
and incorrect-password messages map to fixed safe diagnostics. Every other PDF
exception keeps the previous generic failure message. No substring matching or
raw exception forwarding is used. Base64 diagnostics are unchanged. This policy
does not change the generic bridge's separate error behavior.

## Evidence and limits

`convert/all/p0_contract_wbtest.mbt` compares encrypted synthetic PDF and generated
DOCX through direct and aggregate APIs, checks wrong/missing passwords, DOCX
views/pages, unknown keys and exact boolean interpretation.
`bridge/wasm/p0_contract_wbtest.mbt` checks success JSON compatibility and errors
containing synthetic secret-like strings. The encrypted PDF fixture is reused
from the repository's existing PDF encryption tests, not a private document.

Tests run on JS and wasm-gc; command results belong to the fixed-HEAD task
report. `node compat/bridge/p0-contract-test.mjs` calls the actual JS and wasm-gc
exports, checks their two-argument PDF ABI with legacy/new consumers and a
nonempty-warning synthetic PDF, and compares generic bridge and browser Worker
results. Build `bridge/wasm` for both targets and retained JS packages first;
install the lockfile Playwright Chromium. Missing artifacts fail, not skip.
Worker code is unchanged. This focused E2E is not runtime-wide parity or a full
release-gate result; the focused boundary matrix below does not imply exhaustive input coverage. PDF page selection is intentionally still a Worker concern;
this change does not silently invent a direct PDF pages option.

## Boundary evidence

The host probe distinguishes PDF crop (120×80) from media (200×200), empty/range/
out-of-range Worker pages, invalid ranges/box, and ignored params.pages. Worker
password comes from nonempty params.password before options.password; empty
params falls back to options. These existing semantics are explicitly tested.
DOCX tests compare direct/all for views empty/both/pages/scroll and pages empty,
1,1-2,2-,-2,99,1,99,1,1, plus invalid0/reversed/non-numeric ranges. Browser Worker
checks both/pages/scroll with empty/1-2/99: pages selects0–3 pages while scroll
view page count remains unaffected by selection. Worker params.pages remains ignored. Full-suite
and release checks are separate; unsupported options are not added by tests.
