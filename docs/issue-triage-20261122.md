# Issue Triage Disposition — 2026-11-22

Reviewed against `main` (`6c83b751`, including PR #282 merged) on 2026-11-22. Previous triage: [2026-11-13 triage disposition](issue-triage-20261113.md).

## Inventory Summary

- **Before Wave 0 (67 issues)**: `done` = 47, `close` = 1 (`issues/close/20261109-xdw-remaining-gaps.md`), `open` = 19.
- **After Wave 0 (69 issues)**: `done` = 47, `close` = 3, `open` = 19 (17 surviving + 2 newly split).

## Wave 0 Dispositions

### Closed / Archived (`issues/close/`)

1. **[20261110-docx-page-count-sample](../issues/close/20261110-docx-page-count-sample.md)** (`open` -> `close`)
   - Moved from `issues/open/` to `issues/close/` (`Status: close`, `Updated: 2026-11-22`).
   - Reason: external DOCX sample and selector remain unavailable locally; synthetic selector proof is recorded in the closed issue, and concrete path references in [compatibility-feedback.md](compatibility-feedback.md), [upstream-porting-plan.md](upstream-porting-plan.md), and [20261112-docx-mark-rpr](../issues/done/20261112-docx-mark-rpr.md) were updated.
2. **[20261109-image-svg-formula](../issues/close/20261109-image-svg-formula.md)** (`open` -> `close`)
   - Moved from `issues/open/` to `issues/close/` (`Status: close`, `Updated: 2026-11-22`).
   - Reason: superseded by splitting the two distinct upstream packages into dedicated open issues below.

### Split Issues (`issues/open/`)

1. **[20261122-image-svg-parity](../issues/done/20261122-image-svg-parity.md)** (`open` at triage, now `done`): tracks remaining SVG value, element-tree, and embedded CSS reader parity plus the `convert/image` / `export/pdf` rendering boundary for `image/svg` (937 upstream lines; upstream `image/svg` is a reader, not a rasterizer).
2. **[20261122-image-formula-layout](../issues/done/20261122-image-formula-layout.md)** (`open` at triage, now `done`): tracks extended native vector BDF `obj` math layout (fractions, radicals, large operators, delimiters, unary ops), real font metrics / glyph outline wiring, and converter integration (e.g., `convert/markdown`) for `image/formula` (503 upstream lines).

### Stale Header / Progress Synchronization (`issues/open/`)

- Updated progress notes, PR links, and checked/unchecked acceptance criteria (preserving unmet acceptance criteria) in:
  - [20261109-parity-mark-emission](../issues/open/20261109-parity-mark-emission.md) (PR #280 / #281)
  - [20261109-parity-pdf-structure](../issues/open/20261109-parity-pdf-structure.md) (PR #237 / #241 / #281)
  - [20261121-markdown-export-tables-images](../issues/open/20261121-markdown-export-tables-images.md) (PR #263 + 2026-11-22 3-target verification)
  - [20261118-site-benchmark-bdfmbt](../issues/open/20261118-site-benchmark-bdfmbt.md) (checked off 10 implemented acceptance criteria; kept 2 incomplete acceptance criteria unchecked)
- Synchronized `Updated` header dates on:
  - [20261109-parity-fontset-metrics](../issues/open/20261109-parity-fontset-metrics.md) (`2026-11-17`)
  - [20261109-parity-xlsx-print-view](../issues/open/20261109-parity-xlsx-print-view.md) (`2026-11-18`)
  - [20261109-parity-remaining](../issues/open/20261109-parity-remaining.md) (`2026-11-17`)
  - [20261109-sign](../issues/done/20261109-sign.md) (`2026-11-22`; `open` at triage, now `done`)
  - [20261109-vector-pdfbdf](../issues/open/20261109-vector-pdfbdf.md) (`2026-11-22`)
  - [20261112-xlsx-font-metrics](../issues/open/20261112-xlsx-font-metrics.md) (`2026-11-21`)
  - [20261120-docx-progressive-preview](../issues/open/20261120-docx-progressive-preview.md) (`2026-11-21`)

## Wave 1 Verification & Remaining External Prerequisites

### Completed in Wave 1

- **Performance comparison evidence (`20261113-upstream-performance-comparison`)**:
  - Updated [compat/browser-benchmark/2026-11-22-r7824ab54.md](../compat/browser-benchmark/2026-11-22-r7824ab54.md) with the `## Feature and dependency correspondence` section.
  - Updated [20261113-upstream-performance-comparison](../issues/open/20261113-upstream-performance-comparison.md) (`Updated: 2026-11-22`), checking off acceptance criteria #1, #2, #4, #5, and #6 while keeping #3 (`Large` host-gate rerun) unchecked so the issue remains `open`.
- **Barcode & rowenc verification + PR #282 review (`20261109-image-barcode-rowenc`)**:
  - Completed a read-only review of PR #282 (`feat/20261122-pdfme-msi-standard-opt-in`, `daa30b32`, now merged in `6c83b751`): confirmed no functional or safety defects in the `"msi-standard"` opt-in path (`form/pdfme/msi_standard.mbt`), quiet-zone and finiteness/bounds guards, legacy `msi` preservation, or `CHANGES.md` / `docs/port-status.md` updates.
  - Recorded review findings and 3-target pass results in [20261109-image-barcode-rowenc](../issues/open/20261109-image-barcode-rowenc.md).

### Wave 1 Verification under MoonBit 0.1.20261119 (`6c83b751`)

Verified under `moon 0.1.20261119` (`moonc v0.10.22+124d61d05`) on `6c83b751`:

- `image/barcode` + `image/rowenc` + `form/pdfme` (including `msi_standard_wbtest.mbt`): **513/513 PASS** on `js`, `wasm-gc`, and `native`.
- `export/markdown`: **227/227 PASS** on `js`, `wasm-gc`, and `native`; `moon build compat/markdown/export-audit --target js && node compat/markdown/export-audit-test.mjs` **PASS**.
- `convert/xlsx` + `convert/sheet`: **170/170 PASS** on `js`, `wasm-gc`, and `native`.
- Full retained-scope check (`node compat/retained-test.mjs --mode check`): **PASS** on `js` (145 retained packages), `wasm-gc` (108 retained packages), and `native` (105 retained packages), with 0 errors.

Remaining prerequisites to close Wave 1 issues are external oracle/host environments or policy decisions rather than compiler blockage:

- **`20261121-markdown-export-tables-images`**: requires a pinned upstream `shibukawa/bdf` (`a5e4d7a6`) checkout and offline Go 1.27 toolchain to run `compat/markdown/export-audit.mjs` and `related-data-test.py`.
- **`20261112-xlsx-font-metrics`**: requires the pinned Linux/ARM64 XLSX Go 1.27 oracle (`BDF_XLSX_ORACLE_BUILD` + approved `qemu-aarch64` on macOS) for `verify-render.mjs` (`simple-picture.json` 4 cases) and same-font upstream layout comparison.
- **`20261113-upstream-performance-comparison`**: requires a quiet Linux host rerun for the `Large` benchmark tier.
- **`20261109-image-barcode-rowenc`**: requires a compatibility policy decision on legacy PDFMe bugs (Code 93 K=20, UPC-E NS0, MSI 8/9, ITF ratios, NW-7 guard: split into a separate policy issue vs breaking unification).

## Wave Ordering & Baseline Notes

All 19 remaining `open` issues map to four waves:

- **Wave 1 (4 — Active)**: `20261121-markdown-export-tables-images`, `20261113-upstream-performance-comparison`, `20261109-image-barcode-rowenc`, `20261112-xlsx-font-metrics` (benchmark correspondence/audit, PR #282 review + merge sync, 3-target tests `513/513`, `227/227`, `170/170`, `export-audit-test.mjs`, and 3-target retained `moon check` verified on `6c83b751`; remaining closure work depends on external Go/oracle/Linux host gates and legacy PDFMe policy).
- **Wave 2 (4 — Package Parity & Site Benchmarks)**: `20261122-image-svg-parity`, `20261122-image-formula-layout`, `20261109-sign`, `20261118-site-benchmark-bdfmbt`.
- **Wave 3 (7 — Unified Parity Baseline & Format Parity)**: Re-measure the unified parity baseline on `main` before starting Wave 3 — [parity.md](parity.md) still reflects the 2026-11-09 `12 pass / 40 diff` snapshot, while [20261109-parity-chart-renderer](../issues/open/20261109-parity-chart-renderer.md) records `9 pass / 43 diff` at `72527460`. Then execute `20261109-parity-markdown-reader`, `20261109-parity-fontset-metrics`, `20261109-parity-mark-emission`, `20261109-parity-pdf-structure`, `20261109-parity-xlsx-print-view`, `20261109-parity-chart-renderer`, and `20261109-parity-remaining`.
- **Wave 4 (4 — Vector Export Extensions & Progressive Preview)**: `20261109-vector-pdfbdf`, `20261109-vector-psbdf`, `20261120-docx-progressive-preview`, and `20261120-xlsx-progressive-preview`.
