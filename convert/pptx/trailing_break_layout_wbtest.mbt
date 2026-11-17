///|
fn trailing_layout_result(
  anchor : String,
  body : String,
  kind~ : String = "",
) -> PptxResult raise {
  let placeholder = if kind == "" {
    ""
  } else {
    "<p:ph type=\"" + kind + "\"/>"
  }
  let slide = pptx_test_slide_prefix +
    "<p:sp><p:nvSpPr><p:cNvPr id=\"2\" name=\"Trailing\"/><p:cNvSpPr/><p:nvPr>" +
    placeholder +
    "</p:nvPr></p:nvSpPr><p:spPr><a:xfrm><a:off x=\"0\" y=\"0\"/><a:ext cx=\"6000000\" cy=\"3000000\"/></a:xfrm></p:spPr>" +
    "<p:txBody><a:bodyPr anchor=\"" +
    anchor +
    "\"/>" +
    body +
    "</p:txBody></p:sp>" +
    pptx_test_slide_suffix
  convert(pptx_test_deck(slide, []))
}

///|
fn trailing_layout_paragraph(
  breaks : Int32,
  bullet~ : Bool = false,
  end_size~ : String = "1800",
  fixed~ : Bool = true,
) -> String {
  let spacing = if fixed {
    "<a:lnSpc><a:spcPts val=\"2000\"/></a:lnSpc>"
  } else {
    ""
  }
  let props = "<a:pPr>" +
    spacing +
    (if bullet { "<a:buChar char=\"•\"/>" } else { "" }) +
    "</a:pPr>"
  let out = StringBuilder::new()
  out.write_string("<a:p>" + props + explicit_break_run("Visible"))
  for _ in 0..<breaks {
    out.write_string("<a:br/>")
  }
  out.write_string("<a:endParaRPr sz=\"" + end_size + "\"/></a:p>")
  out.to_string()
}

///|
fn trailing_layout_y(result : PptxResult, text : String) -> Double raise {
  for command in pptx_figure_body_commands(result) {
    if command is @render.FillText(value, _, y, _) && value == text {
      return y
    }
  }
  fail("missing text")
}

///|
test "PPTX trailing empty line participates in vertical anchoring" {
  for anchor in ["t", "ctr", "b"] {
    let base = trailing_layout_y(
      trailing_layout_result(anchor, trailing_layout_paragraph(0)),
      "Visible",
    )
    for n in [1, 2] {
      let y = trailing_layout_y(
        trailing_layout_result(anchor, trailing_layout_paragraph(n)),
        "Visible",
      )
      let expected = match anchor {
        "ctr" => -10.0 * n.to_double()
        "b" => -20.0 * n.to_double()
        _ => 0.0
      }
      assert_true((y - base - expected).abs() < 0.0001)
    }
  }
}

///|
test "PPTX trailing empty line advances following paragraph" {
  let following = "<a:p><a:pPr><a:lnSpc><a:spcPts val=\"2000\"/></a:lnSpc></a:pPr>" +
    explicit_break_run("Next") +
    "</a:p>"
  let base = trailing_layout_y(
    trailing_layout_result("t", trailing_layout_paragraph(0) + following),
    "Next",
  )
  for n in [1, 2] {
    let y = trailing_layout_y(
      trailing_layout_result("t", trailing_layout_paragraph(n) + following),
      "Next",
    )
    assert_true((y - base - 20.0 * n.to_double()).abs() < 0.0001)
  }
}

///|
test "PPTX terminal metrics honor endParaRPr without affecting no-break text" {
  let plain18 = trailing_layout_y(
    trailing_layout_result(
      "ctr",
      trailing_layout_paragraph(0, end_size="1800", fixed=false),
    ),
    "Visible",
  )
  let plain36 = trailing_layout_y(
    trailing_layout_result(
      "ctr",
      trailing_layout_paragraph(0, end_size="3600", fixed=false),
    ),
    "Visible",
  )
  assert_eq(plain18, plain36)
  let end18 = trailing_layout_y(
    trailing_layout_result(
      "ctr",
      trailing_layout_paragraph(1, end_size="1800", fixed=false),
    ),
    "Visible",
  )
  let end36 = trailing_layout_y(
    trailing_layout_result(
      "ctr",
      trailing_layout_paragraph(1, end_size="3600", fixed=false),
    ),
    "Visible",
  )
  assert_true(end36 < end18 && end18 < plain18)
  assert_true((plain18 - end36 - 2.0 * (plain18 - end18)).abs() < 0.0001)
}

///|
test "PPTX trailing title and list marks are not duplicated" {
  for kind in ["", "title", "ctrTitle"] {
    let result = trailing_layout_result(
      "ctr",
      trailing_layout_paragraph(2, bullet=true),
      kind~,
    )
    let marks : Array[(Int32, String)] = []
    for c in pptx_figure_body_commands(result) {
      if c is @render.Mark(k, v) &&
        (k == 0 || k == 6 || k == 7 || k == 8 || k == 11) {
        marks.push((k, v))
      }
    }
    if kind == "" {
      assert_eq(marks, [(7, "bullet"), (8, ""), (0, ""), (0, ""), (11, "")])
    } else {
      assert_eq(marks, [(6, "1"), (6, "1"), (6, "1")])
    }
  }
}

///|
test "PPTX empty and whitespace-only paragraphs without breaks stay unchanged" {
  for body in ["", explicit_break_run("   ")] {
    let a = trailing_layout_result(
      "ctr",
      "<a:p>" + body + "<a:endParaRPr sz=\"1800\"/></a:p>",
    )
    let b = trailing_layout_result(
      "ctr",
      "<a:p>" + body + "<a:endParaRPr sz=\"3600\"/></a:p>",
    )
    assert_eq(a.bdf, b.bdf)
    assert_eq(a.warnings, b.warnings)
  }
}
