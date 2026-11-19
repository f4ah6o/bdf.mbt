# Shared chart-only conformance probe

This probe generates the synthetic cases listed in `cases.json`. It covers
bar, line, pie, area, 3D area and doughnut in PPTX and embedded XLSX, plus
area and doughnut on XLSX chart sheets and mixed area/doughnut plots in
both formats. Scatter cases exercise numeric and text X, missing-cache
worksheet references, fixed Go aliases, mixed axes, and unsupported-plot
warnings. Linear and radial gradient fixtures check bar geometry, legend paints and
point overrides, stop order, hard edges, opacity and single stops in all three
chart routes. Title fixtures cover wrapped runs, styling, explicit breaks,
multiple paragraphs, insets, Han wrapping, mixed Han/ASCII font runs and
rotation. Axis-title and pie leader-flag fixtures cover PPTX,
embedded XLSX and chart sheets. The probe compares chart object paths,
bounds, paint, fonts, strings, every decoded instruction and table
metadata/content hashes and chart warnings with bdf-go
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`. It does not turn a chart-only PASS
into full-document or full-feature visual parity. No public sample originals,
fonts, or user documents are included. The adapted upstream code is MIT licensed;
see `UPSTREAM-LICENSE`.

## Offline reproduction

Use a caller-owned fresh directory and an already acquired archive whose digest
matches `upstream.json`. The preparation step checks every regular archive file,
rejects missing/modified/extra files and symlinks, then adds only the two local
wrappers. Do not modify the source after verification. No network, installation,
or global SDK configuration is performed by the scripts.

```sh
mkdir scratch-chart
# Extract the pinned archive into scratch-chart/source by your normal trusted
# archive workflow. ROOT below is its bdf-<commit> directory.
python3 compat/shared_chart/prepare.py "$ARCHIVE" "$ROOT"
# Go 1.27.0 and the locked dependencies must already be available locally.
(cd "$ROOT" && GOPROXY=off GOWORK=off GOTOOLCHAIN=local "$GO127" build -buildvcs=false -mod=readonly -o "$OUT/chart-convert" ./cmd/chart-audit-convert)
(cd "$ROOT" && GOPROXY=off GOWORK=off GOTOOLCHAIN=local "$GO127" build -buildvcs=false -mod=readonly -o "$OUT/chart-decode" ./cmd/chart-audit-decode)
python3 compat/shared_chart/generate.py "$OUT/inputs"
moon build compat/shared_chart --target js
cp _build/js/debug/build/compat/shared_chart/shared_chart.js "$OUT/candidate.mjs"
node compat/shared_chart/run.mjs "$OUT/candidate.mjs" "$OUT/inputs" "$OUT/candidate"
mkdir "$OUT/oracle" "$OUT/decoded"
while IFS= read -r name; do
  timeout 40 "$OUT/chart-convert" "$OUT/inputs/$name" "$OUT/oracle/$name"
  timeout 40 "$OUT/chart-decode" "$OUT/candidate/$name.bdf" "$OUT/decoded/$name"
done < <(python3 -c 'import json; print(*(case["name"] for case in json.load(open("compat/shared_chart/cases.json"))), sep="\n")')
python3 compat/shared_chart/compare.py "$OUT/oracle" "$OUT/decoded" "$OUT/candidate/run.json"
```

`OUT`, `ROOT`, `ARCHIVE`, and `GO127` must be absolute paths. New output
directories/files are exclusive and existing destinations are rejected.
Keep `run.json` (bridge and input/output digests), the source pin, the decoded
dumps, and stdout from the comparison with the exact candidate Git commit.
The Go wrappers use `NoSystemFonts=true` and `SystemFonts=true`, without adding
host font directories. Font selection/embedding beyond that setup is not tested.

These are trusted synthetic-input audit tools, not sandboxed general-purpose
converters. The Node wrapper has 16 MiB input/32 MiB final-output checks; the Go
wrapper checks a regular input of at most 32 MiB. They do not enforce aggregate
heap or decompression limits. Apply an external memory/CPU/wall-time limit when
running them. Do not use arbitrary hostile archives or documents.

## Comparison boundaries and regressions

The probe requires exactly one marked chart object. Each fixture specifies its
table count (one by default, zero for unsupported-only plots and two for
the scatter reference case with a backing worksheet table). A differing font,
instruction, chart warning or unexpected image part reports a DIFF and nonzero
exit. The run manifest retains all candidate warnings. The chart comparison
excludes the existing PPTX fallback-font advisory, which belongs to the
full-document check. Full-page raster checks are separate independent evidence.
The fixed Go renderer omits axis titles and pie leader-line strokes. The
supported-axis and pie fixtures require the underlying plot, data labels and
chart table to match. The existing format-specific paths still cover features
such as data tables, custom point labels, explicit positions, separators, styled
leader lines and explosions, and titles outside the supported layout. Normal-URI
regressions exercise those paths. Embedded XLSX retains SVG when the shared
title layout cannot fit.

## Scatter X numeric boundary

Build the JS bridge on the tested candidate and on the pre-scatter product
base `3f29696c467fe4fa9fc30285c517af47ad14dcd8`, then copy those modules
to `CANDIDATE` and `LEGACY` as separate `.mjs` files. Use the generated
directory from the main probe as `OUT/inputs`.

```sh
python3 compat/shared_chart/generate_scatter_bounds.py "$OUT/inputs" "$OUT/bounds"
node compat/shared_chart/scatter_bounds.mjs "$CANDIDATE" "$LEGACY" "$OUT/bounds" "$OUT/bounds-output"
```

All three routes exercise exactly 1e12, one above it and a Unix millisecond
value. The first stays shared and the other two reproduce the prior converter
bytes for each route. This fallback check is separate from strict chart parity.
Run the fixed Go oracle on the same inputs to inspect reference drawing and
table differences.
