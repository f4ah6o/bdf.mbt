# PDF warning fixture

`pdf-warnings.bdf` is a synthetic one-page BDF produced by
`pdf-warnings.mbt.txt`. Its object deliberately sets a shadow and an image
filter so the installed public PDF API can verify both omission warnings.
To regenerate it, copy the source to a temporary MoonBit foreign-library
package that imports `f4ah6o/bdf/core`, build the package for JS, and write
the bytes returned by its exported `fixture` function. The fixture contains
no third-party source document.
