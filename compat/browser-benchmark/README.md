# Browser Wasm release comparison: initial synthetic profile

This experiment compares the upstream npm TinyGo release to a pinned MoonBit
release Wasm build on one Linux Chromium host. It measures **batch
conversion**, not Viewer load, deployment delivery, streaming preview, Mac,
native code, energy, or the runners used for the site's published benchmark.

## Reproduce

From the repository root, with the locked npm packages already available
including both registry archives in the configured default npm cache, a
verified MoonBit toolchain, and Playwright Chromium:

```sh
moon version --all > /tmp/moon-version.txt
moon build --frozen -j 2 bridge/wasm --target wasm-gc --release
timeout --kill-after=5s 130s node compat/browser-benchmark/run.mjs /tmp/new-raw.json \
  /path/to/verified-pages-renderer /tmp/moon-version.txt \
  d16532bde454179200ee753d7ed05c5a7932c803
node compat/browser-benchmark/report.mjs /tmp/new-raw.json > /tmp/new-report.json
node --test compat/browser-benchmark/report.test.mjs
```

Use an outer process timeout even on slower hosts (adjust its bound if needed).
A stuck Worker RPC cannot leave a valid-looking partial raw file.

The verified Pages inputs are `browser.js` and `render_worker.js` only, used
**after** timing the conversion. Report compares RGB sentinel counts on the
two physical pages or slides without claiming whole-pixel equality. A wrong or corrupt fixture is a separate
negative check, rather than a fast sample. DOCX
scroll geometry/index are read back, but not its canvas pixels. Same-input
semantic pass means per-view page dimensions, page-indexed text, expected
warnings, and the specific annotated pixels; output BDF bytes need not
match across engines. Exact deterministic BDF bytes must match across
repetitions of each engine. Each measured arm fails closed on rejected,
missing, or semantically incorrect output. The Office specimens have no
embedded or fetched fonts and carry the same expected estimated-metrics
warning.

PDF contains red/blue vector rectangles, DOCX two very short paragraphs
with exact line spacing and a physical page break, PPTX two title-only
slides. These are generated locally; there is no medium, large, and
image-heavy workload coverage. Public basic DOCX and PPTX samples showed
scroll and/or index differences in discovery and are not in these data.

## Boundaries and provenance

- The upstream npm release uses the official loader, dedicated Worker and
  all-format TinyGo module. Both npm archives are checked against their
  lockfile SHA-512 and installed Wasm/JS files against each archive. The
  Home comparison does **not** bind the npm bytes to an upstream source
  commit or a TinyGo/clang version.
- Moon uses the indicated exact product-runtime source, the repository
  Wasm-GC loader and this directory's small dedicated Worker adapter.
  The adapter deliberately includes the ABI's base64 encode/decode;
  upstream uses its release Worker and byte transport. Timings include
  each strategy's normal message and encoding overhead. There is no
  runtime-internal timing or fully feature-matched Wasm size claim:
  matching these selected cases does not make the registries identical.
- A fresh Chromium instance/context per timing arm, service workers
  blocked, served by one loopback HTTP server. Brotli level 6 and
  Cache-Control no-store, no production CDN/TLS. Body sizes are recorded
  per converter asset as actually served with HTTP 200, never a partial
  response, and reconciled against the
  Wasm/JS/glue inventory. These are response **bodies**, excluding HTTP
  headers and the already loaded common shell. The input is already in
  JS and is not fetched by either arm; no other viewer or font resource
  enters the timed interval. The compressed module comparison also
  records raw bytes and gzip level 9, but is not the full initial load.
- Cold = conversion client load/compile/initialization through its first
  BDF result (not Chromium boot/HTML navigation). Five independently cold
  arms per engine, alternating order. Five reported warm conversions
  per arm use the same initialized engine, after one excluded warm-up.
  Data show counts, median, and min/max. Warm runs grouped within an arm
  are not independent browser starts. Stopwatch ends at result arrival;
  readback, wider validation, and rendering happen outside the interval.
- Memory is a separate run: Chromium-family PSS from Linux
  `smaps_rollup`, including browser/renderer/zygote/GPU/utility, not
  browser-engine heap, Javascript heap, or Wasm linear memory. One fresh
  arm per engine and per input plus a dummy Worker control. Baseline is
  after setup and settling; an observed peak is sampled during 60 repeated
  conversions with identical cadence/yields; retained is 250 ms after
  finish, before forced GC. The 30 ms target sampling cadence and
  observed timestamps do not guarantee that short transient peaks were
  captured. An unstable/incompatible process-family scope is N/A.
  The report recomputes validity from exactly one empty, upstream and
  Moon arm, positive finite PSS at baseline and retained boundaries and
  each timed trace reading, at least two trace samples per arm, and the
  same Chromium role counts at every reading across all arms. A missing
  boundary, read error, malformed data or duplicate arm yields N/A only
  for memory; it does not discard valid timing. A recorded eligibility
  flag cannot replace the actual readings. The sampled phase is a
  repeated-load observation, not single conversion peak, and is not
  pooled with stopwatch runs.

The original upstream comparison issue remains open: exact upstream
source/toolchain provenance and representative medium/large/image-heavy
inputs are not established here. This report should not be used to
recommend a runtime or infer production performance.

## Initial results, 2026-11-21 UTC

[Raw JSON](2026-11-21-linux-x64.raw.json) (SHA-256:
`0beb286bad5e5f41dc2f17fa75a31385b0944acb06171750e9e3a34c8fa492ff`).
A rerun of the report program regenerates the full result (ranges, per-arm
warm medians, identical-scope check, observed peak and retained). Measured on
Linux x86-64, Intel Core i9-12900H, Chromium 156.0.8078.4, Node 26.13.1.

| Asset bytes | Upstream release 0.2.1 | MoonBit runtime d16532bd |
| --- | ---: | ---: |
| Wasm raw | 15,652,735 | 7,424,758 |
| Wasm gzip (9) | 6,235,394 | 3,420,667 |
| Wasm Brotli (6) | 5,442,665 | 2,938,620 |
| Required converter response bodies in a cold arm (Brotli) | 5,449,044 | 2,939,756 |

| Synthetic input | Upstream cold median (min–max), ms | MoonBit cold median (min–max), ms | Upstream warm median (min–max), ms | MoonBit warm median (min–max), ms |
| --- | ---: | ---: | ---: | ---: |
| PDF, 2 pages | 276.6 (272.1–282.9) | 114.2 (111.7–116.3) | 64.9 (1.7–75.9) | 0.9 (0.5–3.5) |
| DOCX, 2 pages | 279.2 (272.6–285.5) | 116.3 (113.6–117.3) | 65.1 (1.9–77.6) | 2.1 (1.8–4.5) |
| PPTX, 2 slides | 281.7 (274.9–294.7) | 114.3 (113.3–125.4) | 3.7 (2.0–75.9) | 2.1 (1.2–4.5) |

The upstream warm samples alternate between short and long round trips within
a single initialized worker, visibly so for PDF and DOCX. The median alone
would hide this spread. The probe does not attribute the spikes to any
particular runtime mechanism. It did not perform multiple independent memory
runs for each arm, so memory is only the stated observed scope, not general
footprint or a recommendation.
