///|
fn pptx_table_mark_cell(attrs : String, text : String) -> String {
  "<a:tc " +
  attrs +
  "><a:txBody><a:bodyPr/><a:p><a:r><a:rPr sz=\"1800\"/><a:t>" +
  text +
  "</a:t></a:r></a:p></a:txBody><a:tcPr/></a:tc>"
}

///|
fn pptx_table_mark_frame(props : String, rows : String) -> String {
  pptx_figure_frame(
    "<p:cNvPr id=\"2\" name=\"Table\"/>",
    "<a:graphicData uri=\"http://schemas.openxmlformats.org/drawingml/2006/table\"><a:tbl><a:tblPr " +
    props +
    "/><a:tblGrid><a:gridCol w=\"914400\"/><a:gridCol w=\"914400\"/></a:tblGrid>" +
    rows +
    "</a:tbl></a:graphicData>",
  )
}

///|
fn pptx_table_mark_result(frames : String) -> PptxResult raise {
  convert(
    pptx_test_deck(pptx_test_slide_prefix + frames + pptx_test_slide_suffix, []),
  )
}

///|
fn pptx_table_mark_sequence(
  result : PptxResult,
) -> Array[(Int32, String)] raise {
  let out : Array[(Int32, String)] = []
  for command in pptx_figure_body_commands(result) {
    if command is @render.Mark(kind, value) &&
      (kind == 9 || kind == 2 || kind == 11) {
      out.push((kind, value))
    }
  }
  out
}

///|
test "PPTX table marks header row precedes header column" {
  let row = "<a:tr h=\"914400\">" +
    pptx_table_mark_cell("", "A") +
    pptx_table_mark_cell("", "B") +
    "</a:tr>"
  let result = pptx_table_mark_result(
    pptx_table_mark_frame("firstRow=\"true\" firstCol=\"1\"", row + row),
  )
  assert_eq(pptx_table_mark_sequence(result), [
    (9, ""),
    (2, "A1 col"),
    (2, "B1 col"),
    (2, "A2 row"),
    (2, "B2"),
    (11, ""),
  ])
}

///|
test "PPTX table marks merged ranges use logical grid not drawing positions" {
  let rows = "<a:tr h=\"914400\">" +
    pptx_table_mark_cell("rowSpan=\"2\"", "A") +
    pptx_table_mark_cell("", "B") +
    "</a:tr>" +
    "<a:tr h=\"914400\">" +
    pptx_table_mark_cell("vMerge=\"1\"", "") +
    pptx_table_mark_cell("", "C") +
    "</a:tr>"
  assert_eq(
    pptx_table_mark_sequence(
      pptx_table_mark_result(pptx_table_mark_frame("", rows)),
    ),
    [(9, ""), (2, "A1:A2"), (2, "B1"), (2, "B2"), (11, "")],
  )
  let row = "<a:tr h=\"914400\">" +
    pptx_table_mark_cell("gridSpan=\"2\"", "A") +
    pptx_table_mark_cell("hMerge=\"1\"", "") +
    "</a:tr>"
  assert_eq(
    pptx_table_mark_sequence(
      pptx_table_mark_result(pptx_table_mark_frame("", row)),
    ),
    [(9, ""), (2, "A1:B1"), (11, "")],
  )
}

///|
test "PPTX table marks omit empty cells and close each table" {
  let empty = "<a:tr h=\"914400\">" +
    pptx_table_mark_cell("", "") +
    pptx_table_mark_cell("", " ") +
    "</a:tr>"
  let row = "<a:tr h=\"914400\">" +
    pptx_table_mark_cell("", "") +
    pptx_table_mark_cell("", "B") +
    "</a:tr>"
  let result = pptx_table_mark_result(
    pptx_table_mark_frame("", empty) +
    pptx_table_mark_frame("", row) +
    pptx_table_mark_frame("", row),
  )
  assert_eq(pptx_table_mark_sequence(result), [
    (9, ""),
    (2, "B1"),
    (11, ""),
    (9, ""),
    (2, "B1"),
    (11, ""),
  ])
}

///|
test "PPTX table marks keep nested paragraphs in one cell" {
  let cell = "<a:tc><a:txBody><a:bodyPr/><a:p><a:r><a:t>First</a:t></a:r></a:p><a:p><a:r><a:t>Second</a:t></a:r></a:p></a:txBody></a:tc>"
  let result = pptx_table_mark_result(
    pptx_table_mark_frame("", "<a:tr h=\"914400\">" + cell + "</a:tr>"),
  )
  assert_eq(pptx_table_mark_sequence(result), [(9, ""), (2, "A1"), (11, "")])
  assert_eq(
    pptx_table_cell_mark(0, 25, 2147483647, 2147483647, 3, 28, true, true),
    "Z1:AB3 col",
  )
}

///|
test "PPTX table marks preserve NBSP text cells" {
  // These are text characters, not empty XML content or ASCII-only spacing.
  for text in ["&#160;"] {
    let row = "<a:tr h=\"914400\">" +
      pptx_table_mark_cell("", text) + "</a:tr>"
    let result = pptx_table_mark_result(pptx_table_mark_frame("", row))
    assert_eq(pptx_table_mark_sequence(result), [(9, ""), (2, "A1"), (11, "")])
  }
}
