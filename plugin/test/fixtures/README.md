# PDF warning fixture

`pdf-warnings.bdf` is a synthetic one-page BDF produced by
`pdf-warnings.mbt.txt`. Its object deliberately sets a shadow and an image
filter so the installed public PDF API can verify both omission warnings.
To regenerate it, copy the source to a temporary MoonBit foreign-library
package that imports `f4ah6o/bdf/core`, build the package for JS, and write
the bytes returned by its exported `fixture` function. The fixture contains
no third-party source document.

The installed omission tests additionally inspect the existing synthetic visual
and continuous SVG fixtures. The visual fixture contains a supported PNG
(`cccac0177bc463ab58c01cc18c0c6379`) and an unsupported SVG
(`3e54e55ee23326d05d7b593ed8a22b01`), plus a mask. Only the SVG hash is reported as
an omitted image; the PNG must not acquire an omission warning. The continuous
fixture uses SVG `23b971c64cc6d0d1cfcd4fe5f11c4f48` through both Image and ImageSub;
the cache reports its failure once, not two generic image/cropped-image warnings.
The exact existing diagnostic reason still says “only JPEG images are supported”
although PNG is now supported through a separate decoder. This test records that
current wording, not a claim about all supported formats or a runtime wording fix.
The complete warning list is asserted, with negative tests for missing, duplicate,
wrong-image and obsolete generic warnings. These helpers are test-only and never
ship in the library tarball.
