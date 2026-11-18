# Direct PPTX pattern and image fills

This correction is limited to direct `p:sp/p:spPr` fills. It uses existing BDF Pattern and clipped Image operations; it does not change the shared Canvas renderer, PDF exporter or public APIs.

## Reported input

Both public `samples/features.pptx` downloads and the repository sample are 59,819 bytes with SHA-256 `e813bdd7cf7e896b5c4176dc5dfb53965d06197e66d3e9bfcd142826ef9cdc88`.
Slide 5 is “Fills and lines”. The two regions are different OOXML features:

| Shape | Definition | BDF-point bounds | Expected content |
| --- | --- | --- | --- |
| roundRect, id 3 | `pattFill`, **no `prst` attribute** | 36, 122.4, 187.2, 115.2 | `4472C4` foreground, white background; upstream missing-preset default `pct5` |
| ellipse, id 4 | `blipFill`, embedded image, stretch | 252, 122.4, 187.2, 115.2 | 32×32 PNG, 8-pixel checker cells; colors (40,80,160) and (255,200,0), 512 pixels each |

The checker is not a second DrawingML pattern preset. The default dot tile is 8×8 pixels, foreground at (0,0) and (4,4), background elsewhere, with a 0.75-point pixel transform. Foreground/background alpha is retained in the PNG tile.

## Scope and fallback

Supported shapes are rect, roundRect and ellipse. Supported patterns are explicit `pct5` and omitted `prst`. Supported image fills are internally related PNG/JPEG resources with unmodified stretch. Shape rotation uses a saved local transform. Image clipping and pattern paint are scoped by Save/Restore.

Other direct presets/geometries, flipped shapes, image tiles, nonzero source/destination crop, image effects, `rotWithShape="0"/"false"`, missing/external relationships and unsupported image formats are omitted with a warning. Explicit pattern colors must resolve through the supported sRGB/scheme resolver; unsupported explicit color forms (including preset colors) warn and omit the pattern rather than defaulting to black/white. Defaults apply only to absent color elements. Equivalent numeric zero crop spellings are accepted; malformed or nonzero crops remain omitted. Original unknown/custom geometry is excluded before the ordinary rectangle fallback. There is no silent solid-color substitute. Inherited/theme-defined pattern or image fills are not added by this correction. This is not all-pattern, all-PPTX or PDF-pattern parity.

## Reproduction

```sh
moon test convert/pptx --target js
moon test convert/pptx --target wasm-gc
moon test convert/pptx --target native
moon build browser native_converter_worker --target js
node compat/converter/phase15-pptx-test.mjs
node --test compat/pptx/pattern/oracle.test.mjs
timeout 120 node compat/pptx/pattern/compare.mjs
node compat/pptx/pattern/verify.mjs
python3 compat/pptx/pattern/generate.py
python3 compat/pptx/pattern/generate-controls.py
PPTX_PATTERN_INPUTS="$(cat _scratch/pptx-pattern-variants/final-inputs.json)" \
  PPTX_PATTERN_OUTPUT=_scratch/pptx-pattern-public-variants \
  timeout 180 node compat/pptx/pattern/compare.mjs
node compat/pptx/pattern/verify-variants.mjs
```

The standalone whitebox regressions in `convert/pptx/shape_fill_wbtest.mbt` create synthetic XML/PNG inputs and assert tile pixels/alpha, pattern matrix, image identity, ellipse clip and draw rectangle, state isolation, and warned unsupported/missing modes. The existing phase-15 Worker comparison covers unchanged geometry, theme fills, placeholder inheritance, text and layers. Browser visual acceptance is recorded separately from these structural tests.

## Versioned investigation (2026-11-18)

The public Viewers were independently opened at 100% zoom in Chromium 156.0.8078.4, viewport 1400×1200, deviceScaleFactor 1, and scrolled to slide 5. Both served the input hash above. The missing dots/checker were reproduced in the deployed bdf.mbt Viewer; the deployed upstream Viewer displayed both. An initial restricted-network attempt failed, then the authorized network retry succeeded.

Distribution fingerprints (SHA-256, not inferred source commits):

| Distribution asset | SHA-256 |
| --- | --- |
| bdf.mbt `native_converter_worker.js` | `bbb35ed2c394c946af6bbcdc0fda5c079a6b77a3df6d426920f01f1412d91540` |
| bdf.mbt `browser.js` | `7a8927ed2d47152936826e19d10257d91197c29408dcee1a3a4188da20810285` |
| upstream `viewer/main.js` | `3583b7f5e4a7b9faee1002d9cf0d60f0f96166891c57dd50552986c74ddc653b` |
| upstream `lib/bdf-office.wasm` | `74f38c5c96e303dd690ff43febec2e78919cd416c935ae8f1737181d2bb96151` |

The separate controlled oracle uses installed `@bdfkit/convert-all` 0.2.1, WASM SHA-256 `6ec4ad1693bd5a51c5036a03826b290d0b42ac907e3d04bda525fbb68569ece5`, and the same Canvas renderer for both generated BDFs. It is **not** the deployed upstream binary. Baseline `776f1a76` has no Pattern paint or images in slide 5's body object; the oracle has both. Thus the reported loss occurs in conversion, independently of the deployed renderer/version differences.

The scoped source correction is fixed at `94819e959102e75f684a90f2c31b038688926464`. MoonBit 0.1.20261117 / moonc 0.10.21+06da1ed44: all three scoped targets pass 216 tests each; phase-15 Worker regression also passes. These are scoped results, not a full repository/release claim. Independent visual acceptance confirms the original two regions and the controlled cases below.

The public `compare.mjs`/`verify.mjs` pair independently executes the pinned npm converter and candidate Worker, writes BDF/PNG/JSON under ignored scratch, and asserts the public sample hash, Pattern/clip/image operations, exact decoded upstream image pixels and fixed dot/checker color counts. `generate.py` creates nine deterministic XML variations under scratch (explicit/default colors, swapped/theme/alpha colors, unsupported preset, missing/tiled image, offset, no-fill). Pass a batch through `PPTX_PATTERN_INPUTS` and a distinct `PPTX_PATTERN_OUTPUT`; `verify.mjs` intentionally only accepts the unchanged original sample, not every variation.

The harness is for known trusted local samples only. Use the external timeout shown above. Its 16-input, 16-MiB-after-read and 4096-pixel page checks do not constitute a hostile-input sandbox or complete memory/output limits. No screenshots supplied by the user, downloaded decks, or generated BDF/PNG files are committed.

## Independent visual results

At the fixed candidate, dot interior (x=45,y=130,w=165,h=35; 5,775 pixels) and checker interior (290,145,110,65; 7,150 pixels) are exactly equal to the npm oracle. Tile decoded RGBA and checker image pixels are also equal, not merely similar solid colors. Existing solid and gradient control regions are byte-identical between the baseline and candidate (10,804 and 111,875 pixels respectively). Their pre-existing differences from upstream are retained, not counted as passes.

Explicit `pct5`, swapped colors and theme colors agree in both target interiors. The half-alpha tile RGBA agrees exactly. The original half-alpha composite differs because the two converters' existing background gradient and shape effects differ: replacing the background with white alone retains the difference, while white plus removal of effect definitions/references produces exact 5,775/7,150-pixel equality. Likewise, shifted checker output has a 22-pixel shadow-overlap difference; removing effects reduces it to zero. These controlled tests validate fill composition independently, **not** general gradient/shadow or whole-slide parity. Unsupported preset, tiled image, missing image and non-rotating fill cases report omission; no-fill has no Pattern/image resources.

`generate-controls.py` creates the white-background/effect-removal controls and `rotWithShape` variants without committing generated decks. Execute the resulting `final-inputs.json` with the public comparison harness under a timeout. Raw Pattern matrices need not match: upstream local coordinates plus a translation and candidate global coordinates are equivalent; rendering comparisons test their composed meaning.

The original issue is an investigation with a scoped follow-through correction, not a commitment to every pattern/preset/image mode. Future comprehensive support belongs to the existing remaining-PPTX parity work. This change does not claim to fix existing shadows, gradients, text-index differences, unsupported inherited fills, or PDF tiling.

## Integration verification

The candidate was merged normally with main `1c0cd32a655fd6798b572de544c14bc7eea9341a` at `38a74b93541d1f7982f8f52985f8f4552fa820b1`. Every file under `convert/pptx` remains byte-identical to the independently reviewed `94819e95`; only CHANGES/roadmap needed manual conflict/duplicate reconciliation. The merged candidate again passes 216 scoped tests per target, phase-15 Worker regression, and the public sample's image and interior-pixel checks. This does not equate unrelated bundled code with the old bundle: integrated browser/worker SHA values changed, and actual integrated execution was repeated.

The integrated 15-input public probe replay exits 0; `verify-variants.mjs` passes the exact no-shadow controls and explicit omission guards. Original alpha/offset cases with effects remain diagnostic differences, not parity passes.

Before starting its server/browser, `compare.mjs` requires the fixed oracle WASM SHA-256 above. Missing or mismatched files abort; the successful hash is recorded in `run.json`. The negative test uses temporary synthetic files, not mutations of the installed oracle.

Embedded image fills now require bounded complete PNG/JPEG framing (64 MiB
input cap, dimensions, bounded chunks/segments, payload and terminal marker),
so signature-only and truncated examples warn and omit before registration.
This is not full PNG inflation/CRC or JPEG entropy validation. Corrupt compressed
payloads with otherwise intact framing can still fail a downstream browser
decoder; that limitation remains explicit. No decompression/allocation based on
image dimensions is performed here. 16-bit/interlaced PNG and progressive JPEG
are not excluded by these framing checks.
