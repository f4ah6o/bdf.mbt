///|
fn pdf_table_v1_cell(
  mcid : Int32,
  text : String,
  x : Int32,
  y : Int32,
) -> String {
  "/Span <</MCID \{mcid}>> BDC BT /F1 12 Tf \{x} \{y} Td (\{text}) Tj ET EMC "
}

///|
const PDF_TABLE_V1_CANONICAL : String = "/TH <</MCID 4>> BDC 0.8 g 18 165 154 20 re f EMC 0 g " +
  "/Table <</MCID 5>> BDC 18 130 154 55 re S EMC " +
  "/Span <</MCID 0>> BDC BT /F1 12 Tf 20 175 Td (Name) Tj ET EMC " +
  "/Span <</MCID 1>> BDC BT /F1 12 Tf 100 175 Td (Value) Tj ET EMC " +
  "/Span <</MCID 2>> BDC BT /F1 12 Tf 20 150 Td (alpha) Tj ET EMC " +
  "/Span <</MCID 3>> BDC BT /F1 12 Tf 100 150 Td (10.25) Tj ET EMC " +
  "BT /F1 12 Tf 20 115 Td (After table) Tj ET"

///|
fn pdf_table_v1_fixture(
  content~ : String = PDF_TABLE_V1_CANONICAL,
  tagged~ : Bool = true,
  header_scope~ : String = "Column",
  right_headers~ : String = "B",
  right_colspan~ : Int32 = 1,
  last_leaf~ : String = "3",
  extra~ : String = "",
) -> Bytes {
  pdf_test_pdf([
    if tagged {
      b"<</Type /Catalog /Pages 2 0 R /StructTreeRoot 5 0 R>>"
    } else {
      b"<</Type /Catalog /Pages 2 0 R>>"
    },
    b"<</Type /Pages /Count 1 /Kids [3 0 R] /MediaBox [0 0 200 200]>>",
    b"<</Type /Page /Parent 2 0 R /StructParents 0 /Contents 4 0 R /Resources <</XObject <</Art 17 0 R>> /Font <</F1 18 0 R>>>>>>",
    pdf_test_stream("", @utf8.encode(content)),
    @utf8.encode(
      "<</Type /StructTreeRoot /K 6 0 R /ParentTree <</Nums [0 [13 0 R 14 0 R 15 0 R 16 0 R 9 0 R 6 0 R]]>> \{extra}>>",
    ),
    b"<</Type /StructElem /S /Table /P 5 0 R /Pg 3 0 R /K [7 0 R 8 0 R 5]>>",
    b"<</Type /StructElem /S /TR /P 6 0 R /K [9 0 R 10 0 R]>>",
    b"<</Type /StructElem /S /TR /P 6 0 R /K [11 0 R 12 0 R]>>",
    @utf8.encode(
      "<</Type /StructElem /S /TH /P 7 0 R /K [13 0 R 4] /ID (A) /A [<</O /Table /Scope /\{header_scope}>> <</O /Table /RowSpan 1>> <</O /Table /ColSpan 1>>]>>",
    ),
    b"<</Type /StructElem /S /TH /P 7 0 R /K 14 0 R /ID (B) /A <</O /Table /Scope /Column>>>>",
    b"<</Type /StructElem /S /TD /P 8 0 R /K 15 0 R /A <</O /Table /Headers [(A)]>>>>",
    @utf8.encode(
      "<</Type /StructElem /S /TD /P 8 0 R /K 16 0 R /A <</O /Table /Headers [(\{right_headers})] /ColSpan \{right_colspan}>>>>",
    ),
    b"<</Type /StructElem /S /NonStruct /P 9 0 R /K 0>>",
    b"<</Type /StructElem /S /NonStruct /P 10 0 R /K 1>>",
    b"<</Type /StructElem /S /NonStruct /P 11 0 R /K 2>>",
    @utf8.encode(
      "<</Type /StructElem /S /NonStruct /P 12 0 R /K \{last_leaf}>>",
    ),
    pdf_test_stream(
      "/Type /XObject /Subtype /Form /BBox [0 0 20 20]", b"0 0 1 rg 0 0 20 20 re f",
    ),
    b"<</Type /Font /Subtype /Type1 /BaseFont /Helvetica>>",
  ])
}

///|
test "PDF claimed simple table preserves existing index and yields a Markdown table" {
  let input = pdf_table_v1_fixture()
  let plain = pdf_table_v1_fixture(tagged=false)
  for kind in ["fixed", "flow"] {
    let result = convert(input, kind~)
    let before = convert(plain, kind~)
    let doc = @core.open_single(result.bdf)
    let old = @core.open_single(before.bdf)
    assert_eq(result.warnings, before.warnings)
    let index = doc.manifest.views[0].text_index.unwrap()
    assert_eq(old.manifest.views[0].text_index, Some(index))
    assert_eq(doc.part(index), old.part(index))
    assert_eq(
      convert(input, no_text_index=true, kind~).bdf,
      convert(plain, no_text_index=true, kind~).bdf,
    )
    let md = @mdexport.write_bytes(result.bdf, {
      ..@mdexport.MarkdownOptions::new(),
      views: ["pages"],
    })
    assert_true(
      md.markdown.contains("| Name | Value |\n|---|---|\n| alpha | 10.25 |"),
      msg=md.markdown,
    )
    assert_true(md.markdown.contains("After table"))
  }
  assert_eq(tagged_heading_marks(input), [
    (9, ""),
    (2, "A1 col"),
    (2, "B1 col"),
    (2, "A2"),
    (2, "B2"),
    (11, ""),
  ])
}

///|
test "PDF bounded tagged table rejects ambiguous roles links and spans without drawing differences" {
  let plain = convert(pdf_table_v1_fixture(tagged=false))
  for
    data in [
      pdf_table_v1_fixture(header_scope="Row"),
      pdf_table_v1_fixture(right_headers="A"),
      pdf_table_v1_fixture(right_colspan=2),
      pdf_table_v1_fixture(last_leaf="2"),
      pdf_table_v1_fixture(last_leaf="[3 3]"),
      pdf_table_v1_fixture(extra="/RoleMap <</TH /TH>>"),
    ] {
    let result = convert(data)
    assert_eq(result.warnings, plain.warnings)
    assert_eq(result.bdf, plain.bdf)
  }
}

///|
test "PDF does not confuse decorative scopes with missing spoken content" {
  let start = "/TH <</MCID 4>> BDC 18 165 154 20 re S EMC /Table <</MCID 5>> BDC 18 130 154 55 re S EMC "
  let a = pdf_table_v1_cell(0, "Name", 20, 175)
  let b = pdf_table_v1_cell(1, "Value", 100, 175)
  let c = pdf_table_v1_cell(2, "alpha", 20, 150)
  let d = pdf_table_v1_cell(3, "10.25", 100, 150)
  let other = "BT /F1 12 Tf 20 115 Td (Outside) Tj ET "
  for
    content in [
      start + a + b + d + c,
      start + a + b + c,
      start + a + b + c + c + d,
      start + a + other + b + c + d,
      start + a + b + c + pdf_table_v1_cell(3, "", 100, 150),
      start +
      a +
      b +
      c +
      "/Span <</MCID 3>> BDC /Art Do BT /F1 12 Tf 100 150 Td (10.25) Tj ET EMC",
      "/TH <</MCID 4>> BDC BT /F1 12 Tf 20 180 Td (Spoken) Tj ET EMC " +
      "/Table <</MCID 5>> BDC EMC " +
      a +
      b +
      c +
      d,
      a + b + c + d,
      start + "/Span <</ActualText (Both)>> BDC " + a + b + "EMC " + c + d,
      start +
      a +
      b +
      c +
      "/Span <</MCID 3>> BDC BT /F1 12 Tf 3 Tr 100 150 Td (hidden) Tj ET EMC",
    ] {
    let result = convert(pdf_table_v1_fixture(content~))
    let plain = convert(pdf_table_v1_fixture(content~, tagged=false))
    assert_eq(result.bdf, plain.bdf)
    assert_eq(result.warnings, plain.warnings)
  }
}

///|
test "PDF table visual observer stops before unbounded bookkeeping" {
  let plan = PdfTablePlan::{ targets: {}, decoration: {}, cells: [], }
  let scan = PdfTableScan::new(plan)
  scan.steps = 131071
  scan.step(b"q")
  assert_false(scan.boundaries.invalid)
  scan.step(b"Q")
  assert_true(scan.boundaries.invalid)
  assert_eq(scan.finish(0).length(), 0)
}

///|
test "PDF tagged table requires all text inside the effective page and known clip" {
  let before = PDF_TABLE_V1_CANONICAL.split("/Span <</MCID 3>> BDC").next().unwrap().to_string()
  let d = pdf_table_v1_cell(3, "10.25", 100, 150)
  let tail = "BT /F1 12 Tf 20 115 Td (After table) Tj ET"
  let inside = before + "q 90 130 85 50 re W* n " + d + "Q " + tail
  assert_eq(tagged_heading_marks(pdf_table_v1_fixture(content=inside)).length(), 6)
  let restored = "q 0 0 5 5 re W n Q " + PDF_TABLE_V1_CANONICAL
  assert_eq(tagged_heading_marks(pdf_table_v1_fixture(content=restored)).length(), 6)
  for rejected in [
      pdf_table_v1_cell(3, "10.25", 100, 250),
      "q 0 0 40 40 re W n " + d + "Q ",
      "q 0 140 110 40 re W n " + d + "Q ",
      "q 0 0 m 200 0 l 200 200 l 0 200 l h W n " + d + "Q ",
      "q 1 0.1 0 1 0 0 cm " + d + "Q ",
  ] {
    let content = before + rejected + tail
    let tagged = convert(pdf_table_v1_fixture(content~))
    let plain = convert(pdf_table_v1_fixture(content~, tagged=false))
    assert_eq(tagged.warnings, plain.warnings)
    assert_eq(tagged.bdf, plain.bdf)
  }
}
