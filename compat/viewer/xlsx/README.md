# XLSX preview fixtures

The workbooks here are synthesized by make_fixture.py using the Python standard
library. Run it to regenerate the worksheets, shared chart, oversized worksheet
XML and malformed/ambiguous package variants. The image is a 2×2 synthetic PNG.
The tests also use the existing STIX Two Text OFL fixture and the repository's
basic.xlsx as the comments/VML fallback control.

figure-250.bdf is the default synthetic sheet_note_fixture from
export/markdown/sheet_figure_alt_wbtest.mbt at 71f8098. Its signature-only PNG
was replaced with the PNG generated for picture.xlsx and its view was given
one 100×100 cell for the browser viewport. The real site exports and downloads
its Markdown and PNG together. The test compares those ZIP bytes across builds.

Run npm run build:site and npm run test:xlsx-progressive-preview with
BDF_XLSX_REFERENCE_SITE set to the built site from 71f8098. The test checks
the hashes of its converter, Viewer module and site script before launching
Chromium.
