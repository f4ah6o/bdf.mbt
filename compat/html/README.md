# HTML compatibility fixtures

`article.html` is the upstream `converter/html/testdata` fixture at
shibukawa/bdf `4f9af52dca60be1eb0daade39f7dc41d6a1fe431`
(MIT license, see `licenses/Shibukawa-bdf.txt`).

`convert/html/fixtures_generated_wbtest.mbt` embeds it for the MoonBit tests.
This port keeps the reader-mode text, headings, lists, code, quotes and table
text. Full Readability/HTML5 parity, remote images, MHTML and embedded fonts remain
documented gaps. `convert/html.convert` now provides conservative article
selection with auto/article/none modes; `reader_document` retains full input.


`math.html` is from shibukawa/bdf
`a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`,
`converter/html/testdata/math.html` (MIT, same license file).
`convert/html/article_fixture_wbtest.mbt` embeds its gzip/base64 representation.
The test verifies article selection and preservation of MathML and surrounding
prose, not equality of the formula layout with upstream.
