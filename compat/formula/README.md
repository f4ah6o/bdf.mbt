# Formula object compatibility check

Use the verified MoonBit toolchain and existing dependencies. The fixture uses
only synthetic polygon outlines; no real fonts or input documents are shipped.
Generate one deterministic BDF in a **new** scratch directory:

```sh
moon test -j 2 image/formula --target js
moon test -j 2 image/formula --target wasm-gc
moon test -j 2 image/formula --target native
moon build -j 2 compat/formula --target js
node --input-type=module - /path/to/new-scratch/formula.bdf /path/to/new-scratch/formula-extended.bdf <<'JS'
import assert from 'node:assert/strict';
import { writeFileSync } from 'node:fs';
import { formula_fixture, formula_extended_fixture } from './_build/js/debug/build/compat/formula/formula.js';
const bytes = formula_fixture();
assert.deepEqual(bytes, formula_fixture());
writeFileSync(process.argv[2], bytes, { flag: 'wx' });
const ext = formula_extended_fixture();
assert.deepEqual(ext, formula_extended_fixture());
writeFileSync(process.argv[3], ext, { flag: 'wx' });
JS
```

From the pinned, SHA-verified upstream checkout
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`, use Go 1.27 and available
dependencies without network:

```sh
GOPROXY=off GOSUMDB=off GOTOOLCHAIN=local go run -p 2 \
  /path/to/bdf.mbt/compat/formula/readback.go /path/to/new-scratch/formula.bdf /path/to/new-scratch/formula-extended.bdf
```

The oracle checks the actual MoonBit-produced BDFs (`formula_fixture` and
`formula_extended_fixture`), independent path-only dependencies, draw order,
baseline and `USE_AT` placements, plus 2× scaling, `\frac`, `\sqrt`, `\sum`,
`\int`, `\left(\frac{x}{y}\right)` delimiter growth, and unary `-`/Greek/relational
invariants alongside pinned upstream `image/formula.ParseTeX` / `Layout`. It also
renders the objects directly (including negative Y) with the upstream
rasterizer, and checks the script orientations, glyph order and twice-size
scaling in native upstream formula output using its own font. No pixel or exact
font-metrics parity is claimed between the synthetic glyphs and upstream's font.

Use an existing, provenance-recorded Pages build containing the unchanged
`browser.js` and `render_worker.js`, plus local Playwright Chromium:

```sh
node compat/formula/viewer-test.mjs /path/to/new-scratch/formula.bdf /path/to/pages /path/to/new-scratch/formula-extended.bdf
```

Both pages in the main view consume the **same object hash**, placing the baseline
at two different coordinates. The Viewer checks non-edge ink and white controls
in the actual page canvases, not just page counts or screenshots. The raw view
holds the unmodified object directly for readback and standalone rasterization.
The placed views use `USE_AT` so negative script coordinates are above the
baseline but inside the fixed page, whose default clipping is still in force.
