# Synthetic demo fixture

`demo()` returns a parsed BDF document and `demo_bytes()` its single-file bytes.
Both construct the public upstream demo using MoonBit's existing document,
object, raster, Parquet, font and text-index APIs. No filesystem or network access
is performed. The three views are a three-page slide deck, a two-page flow
document and a 26-column / 200-row sheet with two tiles, shared objects, images,
embedded fonts, a related Parquet table and searchable text indexes.

The implementation follows `shibukawa/bdf` commit
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`, `fixture/fixture.go` (MIT;
see `../licenses/Shibukawa-bdf.txt`). The two DejaVu subset font files are copied
unchanged from that revision. Their redistribution notice is included in
`testdata/fonts/LICENSE.txt`; the DejaVu changes are public domain and the
underlying Bitstream Vera license applies. The subset names contain neither
"Vera" nor "Bitstream". These are public synthetic fixtures, not user documents.

`Measurer::advance` uses no kerning: it rounds the requested size to 26.6 ppem,
scales and rounds each glyph's advance to the same fixed-point units, and sums
those advances. Missing characters use glyph zero, like the upstream measurer. Non-finite sizes,
sizes outside the safe signed 26.6 range and accumulated integer overflow are
rejected explicitly rather than relying on target-specific numeric conversions.

PNG compression is performed by the existing MoonBit raster encoder. Its pixels
match the upstream checker, but its encoded bytes and therefore the image hash
and referencing object hashes can differ. Container compression and serialization
are not promised byte-identical to Go. Repeated MoonBit demo calls are required
to be byte-identical. Tests also retain independently produced upstream hashes
for unchanged font/table/text-index/object parts, not hashes regenerated from the
candidate.
