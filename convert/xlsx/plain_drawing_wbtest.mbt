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
test "XLSX shape text preserves authored insets and run fonts" {
  let body = xlsx_draw_parse(
    (
      #|<txBody><bodyPr lIns="25400" tIns="12700" rIns="0" anchor="b" wrap="none" vertOverflow="clip"/>
      #|<p><pPr algn="r"><defRPr sz="1100"><latin typeface="Arial"/></defRPr></pPr>
      #|<r><rPr lang="ja-JP"><ea typeface="MS Mincho"/></rPr><t>Test 日本語</t></r></p></txBody>
    ),
  )
  let (frame, clip_vertical) = xlsx_draw_shape_text(body, []).unwrap()
  assert_eq(frame.insets, (2.0, 1.0, 0.0, 3.6))
  assert_eq(frame.anchor, "b")
  assert_false(frame.wrap)
  assert_true(clip_vertical)
  assert_eq(frame.paragraphs[0].align, "r")
  let run = frame.paragraphs[0].runs[0]
  assert_eq(
    (run.style.size, run.latin, run.east_asian, run.language),
    (11.0, "Arial", "MS Mincho", "ja-JP"),
  )
}

///|
test "XLSX shape text resolves DrawingML theme fonts by script" {
  let theme = xlsx_draw_parse(
    (
      #|<fontScheme><majorFont><latin typeface="Arial"/></majorFont>
      #|<minorFont><latin typeface="Calibri"/><font script="Jpan" typeface="MS Mincho"/>
      #|<font script="Hant" typeface="MingLiU"/></minorFont></fontScheme>
    ),
  )
  let body = xlsx_draw_parse(
    (
      #|<txBody><p><r><rPr lang="zh-Hant"><latin typeface="+mj-lt"/></rPr><t>測試</t></r>
      #|<r><rPr lang="en-US" altLang="ja-JP"/><t>日本語</t></r></p></txBody>
    ),
  )
  let (frame, clip_vertical) = xlsx_draw_shape_text(body, [], theme=Some(theme)).unwrap()
  assert_false(clip_vertical)
  let runs = frame.paragraphs[0].runs
  assert_eq((runs[0].latin, runs[0].east_asian), ("Arial", "MingLiU"))
  assert_eq((runs[1].latin, runs[1].east_asian), ("Calibri", "MS Mincho"))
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
