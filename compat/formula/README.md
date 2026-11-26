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
invariants alongside pinned upstream `image/formula.ParseTeX` / `Layout`.
The extended fixture records each glyph's code point in its outline. Readback
checks those identities, verifies that both sum limits share the operator's
horizontal center, and compares individual fraction glyphs and rules at sizes
32 and 64. It also renders the objects directly (including negative Y) with the
upstream rasterizer. The upstream typesetter uses its own font and supplies
independent reference checks for the layout.

Use an existing, provenance-recorded Pages build containing the unchanged
`browser.js` and `render_worker.js`, plus local Playwright Chromium:

```sh
node compat/formula/viewer-test.mjs /path/to/new-scratch/formula.bdf /path/to/pages /path/to/new-scratch/formula-extended.bdf
```

Both V1 pages consume the **same object hash**, placing the baseline at two
different coordinates. On the six extended pages, the Viewer samples individual
components, including the fraction's numerator, rule and denominator, and
checks that all four corners are white. The raw view holds the unmodified
object directly for readback and standalone rasterization.
The placed views use `USE_AT` so negative script coordinates are above the
baseline but inside the fixed page, whose default clipping is still in force.
