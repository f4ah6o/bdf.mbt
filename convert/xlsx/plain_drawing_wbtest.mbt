///|
test "worksheet compatibility alternatives skip controls only" {
  fn check(contents : String, expected : Bool) -> Unit raise {
    let xml = "<mc:AlternateContent xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\" xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">" +
      contents +
      "</mc:AlternateContent>"
    let reader = @xml.NamespaceReader::from_string(xml)
    ignore(reader.read_event())
    assert_eq(xlsx_skip_control_alternatives(reader), expected)
  }
  check(
    "<mc:Choice Requires=\"x14\"><controls><control/></controls></mc:Choice><mc:Fallback/>",
    true,
  )
  check("<mc:Choice><controls/></mc:Choice><mc:Fallback><drawing/></mc:Fallback>", false)
  check("<mc:Choice><controls xmlns=\"urn:unrelated\"/></mc:Choice>", false)
}

///|
test "XLSX shape text wraps to the shape width" {
  let body = xlsx_draw_parse(
    "<txBody><p><r><rPr sz=\"1200\"/><t>word word word word word word word word word</t></r></p></txBody>",
  )
  let lines = xlsx_draw_shape_text(Some(body), 60.0, [])
  assert_eq(lines.length() > 1, true)
  let mut text = ""
  for line in lines {
    for run in line.runs {
      text += run.text
      text += " "
    }
  }
  assert_eq(text.contains("word"), true)
}
