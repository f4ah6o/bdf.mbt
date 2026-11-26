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

///|
test "XLSX open line ends preserve independent width and length settings" {
  let line = xlsx_draw_parse(
    "<ln><headEnd type=\"arrow\" w=\"sm\" len=\"lg\"/><tailEnd type=\"arrow\"/></ln>",
  )
  guard xlsx_draw_open_arrow(line, "headEnd") is Some(head) else {
    fail("expected open head")
  }
  assert_true(head.width is Small)
  assert_true(head.length is Large)
  guard xlsx_draw_open_arrow(line, "tailEnd") is Some(tail) else {
    fail("expected open tail")
  }
  assert_true(tail.width is Medium)
  assert_true(tail.length is Medium)
  let line = xlsx_draw_parse("<ln><tailEnd/></ln>")
  assert_true(xlsx_draw_open_arrow(line, "headEnd") is None)
  assert_true(xlsx_draw_open_arrow(line, "tailEnd") is None)
  assert_eq(xlsx_drawing_stroke_width(1L), 0.25)
  assert_eq(xlsx_drawing_stroke_width(9525L), 0.75)
}

///|
test "XLSX draws checkbox states only for shapes linked to legacy checkbox controls" {
  let geometries = xlsx_checkbox_geometries(
    #|<xml xmlns:v="urn:schemas-microsoft-com:vml" xmlns:x="urn:schemas-microsoft-com:office:excel">
    #|  <v:shape id="unchecked"><x:ClientData ObjectType="Checkbox"/></v:shape>
    #|  <v:shape id="checked"><x:ClientData ObjectType="Checkbox"><x:Checked>1</x:Checked></x:ClientData></v:shape>
    #|  <v:shape id="mixed"><x:ClientData ObjectType="Checkbox"><x:Checked>2</x:Checked></x:ClientData></v:shape>
    #|  <v:shape id="note"><x:ClientData ObjectType="Note"/></v:shape>
    #|</xml>
  )
  for (id, expected) in [
    ("unchecked", Some("formCheckbox")),
    ("checked", Some("formCheckboxChecked")),
    ("mixed", Some("formCheckboxMixed")),
    ("note", None),
    ("missing", None),
  ] {
    let shape = xlsx_draw_parse(
      "<sp><nvSpPr><cNvPr><extLst><ext><compatExt spid='" + id +
      "'/></ext></extLst></cNvPr></nvSpPr></sp>",
    )
    assert_eq(xlsx_checkbox_geometry(shape, geometries), expected)
  }
}
