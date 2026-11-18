# PostScript independent comparison

These scripts use public upstream fonts and wholly synthetic documents. They
never print, access production documents, or download/install dependencies.
The fixed source commit and archive/source hashes are in `upstream.json`.
Do not substitute a different upstream checkout or silently update expectations.

## Reproduce

Use a disposable extraction of the pinned upstream archive, Go 1.27 and its
locked, already available dependencies. Keep its original `go.mod`/`go.sum`.
Run `python3 compat/postscript/prepare.py PINNED_ARCHIVE FRESH_EXTRACTED_SOURCE` to verify the
archive SHA256, every original regular file byte, and absence of extra files
(including added Go code), then copy the three wrappers into new
`cmd/ps-audit-*` directories. Use a complete fresh extraction, not a previously instrumented checkout.
Symlinks, missing/changed files and extra files are rejected before copying.
The check covers readers, fontchain, flattening and every other archived file,
not just the PostScript package. It assumes no concurrent filesystem mutation.
Existing wrapper directories and generator output directories are rejected. Build with `GOPROXY=off go build` from the extraction root. Run the
fixture generator from that same root with a new output directory argument;
font paths intentionally refer to the pinned source, not system fonts.

The fonts are MPLUS1p TTF (`converter/pptx/testdata/fonts`), STIX Two Math CFF
(`internal/sfnt/testdata`), and STIX Two Text WOFF2 (`converter/font/testdata`).
Each source directory contains its OFL.txt and attribution/subsetting README.
No font binary or generated document is redistributed here. Preserve those
notices if independently redistributing generated fixtures containing fonts.

Build the candidate bridge with `moon build compat/postscript --target js`.
For each generated BDF, run:

```sh
node compat/postscript/run.mjs INPUT.bdf NEW_CANDIDATE.ps
/path/to/ps-audit-export INPUT.bdf NEW_UPSTREAM.ps
python3 compat/postscript/render.py NEW_CANDIDATE.ps NEW_CANDIDATE_RENDER_DIR
python3 compat/postscript/render.py NEW_UPSTREAM.ps NEW_UPSTREAM_RENDER_DIR
```

For a separately named grayscale comparison, pass `--gray` to **both** exporters:

```sh
node compat/postscript/run.mjs INPUT.bdf NEW_CANDIDATE_GRAY.ps --gray
/path/to/ps-audit-export INPUT.bdf NEW_UPSTREAM_GRAY.ps --gray
```

Render those outputs with the same `render.py` commands above; the PNG device
stays RGB, allowing an exact comparison of the grayscale-rendered pixels.

The Node bridge defaults to strict rejection. `omit` is an explicit diagnostic
option only, never a parity pass. The Go wrapper disables system fonts and fixes
RasterDPI=72. The renderer requires local Ghostscript and Pillow. It invokes only
`gs -dSAFER` with fixed PNG device, 72 dpi and AA=4, wall/CPU/memory/file limits.
Use it **only for the known trusted synthetic PS**. Its 20-page cap is not a
successful completeness test: compare expected page counts and dimensions.
It is not a general hostile-PostScript sandbox, nor a physical-printer test.

## Comparison layers

- opaque paths, linear/radial gradients and PNG full/cropped images: compare all
  RGB pixels, dimensions and page count without tolerance;
- embedded font text: preserve the original fill/stroke result and report pixel
  differences, rather than weakening an image threshold;
- `text-cff.bdf` intentionally contains missing glyphs. Fixed Go emits `.notdef`;
  the candidate rejects it. This is a documented policy difference, not parity;
- `text-cff-present.bdf` contains only supported `x` glyphs and is the CFF positive;
- the optional outlines generator changes fill runs to stroke runs. Replacing
  only standalone PS `S` commands by `f` in **both** resulting PS files isolates
  outline/layout geometry from Type3 font caching. This is a diagnostic control,
  not a replacement for the original oracle or a general fill-fidelity claim.

Keep original PS, PNG, input hashes and observed differences. Never rewrite the
fixed Go expected result to match the candidate. The upstream full demo needs
raster flattening, so successful lossy rendering does not complete that scope.
