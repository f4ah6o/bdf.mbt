///|
fn pptx_list_test_paragraph(
  level : Int32,
  bullet : String,
  text : String,
) -> String {
  "<a:p><a:pPr lvl=\"" +
  level.to_string() +
  "\">" +
  bullet +
  "</a:pPr><a:r><a:rPr sz=\"1800\"/><a:t>" +
  text +
  "</a:t></a:r></a:p>"
}

///|
fn pptx_list_test_slide(paragraphs : String) -> String {
  pptx_test_slide_prefix +
  pptx_figure_box(
    "<p:cNvPr id=\"2\" name=\"Lists\"/>",
    "<p:txBody><a:bodyPr/><a:lstStyle/>" + paragraphs + "</p:txBody>",
  ) +
  pptx_test_slide_suffix
}

///|
fn pptx_list_test_marks(result : PptxResult) -> Array[(Int32, String)] raise {
  let marks : Array[(Int32, String)] = []
  for command in pptx_figure_body_commands(result) {
    if command is @render.Mark(kind, payload) &&
      (kind == 7 || kind == 8 || kind == 11) {
      marks.push((kind, payload))
    }
  }
  marks
}

///|
test "PPTX list marks nest and close on ordinary paragraphs" {
  let bullet = "<a:buChar char=\"•\"/>"
  let paragraphs = pptx_list_test_paragraph(0, bullet, "A") +
    pptx_list_test_paragraph(1, bullet, "B") +
    pptx_list_test_paragraph(0, bullet, "C") +
    pptx_list_test_paragraph(0, "<a:buNone/>", "D")
  let result = convert(pptx_test_deck(pptx_list_test_slide(paragraphs), []))
  assert_eq(pptx_list_test_marks(result), [
    (7, "bullet"),
    (8, ""),
    (7, "bullet"),
    (8, ""),
    (11, ""),
    (8, ""),
    (11, ""),
  ])
}

///|
test "PPTX list marks keep ordered identity and close at textbox end" {
  let ordered = "<a:buAutoNum type=\"arabicPeriod\" startAt=\"3\"/>"
  let paragraphs = pptx_list_test_paragraph(2, ordered, "A") +
    pptx_list_test_paragraph(2, "<a:buChar char=\"•\"/>", "B")
  let result = convert(pptx_test_deck(pptx_list_test_slide(paragraphs), []))
  // Upstream retains a list at the same level even if the bullet style changes.
  assert_eq(pptx_list_test_marks(result), [
    (7, "ordered"),
    (8, ""),
    (8, ""),
    (11, ""),
  ])
}

///|
test "PPTX list marks empty paragraphs do not close active list" {
  let bullet = "<a:buChar char=\"•\"/>"
  let paragraphs = pptx_list_test_paragraph(0, bullet, "A") +
    pptx_list_test_paragraph(0, "<a:buNone/>", "") +
    pptx_list_test_paragraph(0, bullet, "B")
  let result = convert(pptx_test_deck(pptx_list_test_slide(paragraphs), []))
  assert_eq(pptx_list_test_marks(result), [
    (7, "bullet"),
    (8, ""),
    (8, ""),
    (11, ""),
  ])
}

///|
test "PPTX list marks cover image bullets without replacing the image" {
  let bullet = "<a:buBlip><a:blip r:embed=\"rId2\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"/></a:buBlip>"
  let slide = pptx_list_test_slide(pptx_list_test_paragraph(0, bullet, "A"))
  let image = b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x02\x00\x00\x00"
  let result = convert(
    pptx_figure_pic_deck(slide, ("ppt/media/image1.png", image)),
  )
  assert_eq(pptx_list_test_marks(result), [(7, "bullet"), (8, ""), (11, "")])
  let mut images = 0
  for command in pptx_figure_body_commands(result) {
    if command is @render.Image(_, _, _, _, _) {
      images += 1
    }
  }
  assert_eq(images, 1)
}
