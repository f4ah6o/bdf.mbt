# XLSX preview fixtures

The workbooks here are synthesized by make_fixture.py using the Python standard
library. Run it to regenerate the worksheets, shared chart, oversized worksheet
XML and malformed/ambiguous package variants. The image is a 2×2 synthetic PNG.
The tests also use the existing STIX Two Text OFL fixture and the repository's
basic.xlsx as a progressive comments/VML example. The cross-sheet chart stays on the batch path.

figure-250.bdf is the default synthetic sheet_note_fixture from
export/markdown/sheet_figure_alt_wbtest.mbt at 71f8098. Its signature-only PNG
was replaced with the PNG generated for picture.xlsx and its view was given
one 100×100 cell for the browser viewport. The real site exports and downloads
its Markdown and PNG together. The test compares those ZIP bytes across builds.

Run npm run build:site and npm run test:xlsx-progressive-preview with
BDF_XLSX_REFERENCE_SITE set to the built site from 71f8098. The test checks
its hashes before launching Chromium. Set BDF_XLSX_NOTES_REFERENCE_SITE to the
built #252 site (5731bad) for comment compatibility. notes/make-notes.py
regenerates the synthetic note fixtures from link.xlsx. The six reference PNGs
are 320×100 sheet renders at scale 1 from #252: sheet1 has an A1 marker and
sheet3 a B1 marker, the swapped workbook exchanges only the comment XML and
the empty workbook keeps both VML parts with empty comment lists.
