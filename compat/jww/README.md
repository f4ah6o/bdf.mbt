# Jw_cad compatibility fixtures

The fixtures are the upstream `converter/jww/testdata` files at shibukawa/bdf
`4f9af52dca60be1eb0daade39f7dc41d6a1fe431` (MIT license, see
`licenses/Shibukawa-bdf.txt`).

- `shapes.jww`: lines, arcs, circles, ellipses, points, text, dimensions,
  solids and blocks in layer groups, from a current Jw_cad version.
- `old.jww`: a version 2 file.

`convert/jww/jww_wbtest.mbt` converts the fixtures in the MoonBit tests.
`compat/converter/phase5-test.mjs` compares page geometry, layers and text
with the upstream converter.

`text-index.jww` is a synthetic version-300 drawing. Its header is copied
from the MIT-licensed `old.jww` above; the figure records contain only the
synthetic labels `VISIBLE`, `HIDDEN`, whitespace, `^@synthetic.bmp`, and
`ZEROHEIGHT`. Layer 1 is hidden and the last label has zero height. Its
SHA-256 is `508eb21303ff6a2e897f607075e0bcf219a379a3d5275a65c3c0023c23028fe1`.
Regenerate with `node compat/jww/generate-text-index-fixture.mjs --write`;
run without `--write` to verify the bytes. The phase-5 test also generates
four in-memory controls that make each otherwise excluded record observable.
