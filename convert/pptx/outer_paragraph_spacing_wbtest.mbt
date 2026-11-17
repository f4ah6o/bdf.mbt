///|
fn outer_spacing_paragraph(
  text : String,
  before : Int32,
  after : Int32,
  bullet~ : Bool = false,
  trailing_break~ : Bool = false,
) -> String {
  "<a:p><a:pPr><a:lnSpc><a:spcPts val=\"2000\"/></a:lnSpc><a:spcBef><a:spcPts val=\"" +
  before.to_string() +
  "\"/></a:spcBef><a:spcAft><a:spcPts val=\"" +
  after.to_string() +
  "\"/></a:spcAft>" +
  (if bullet { "<a:buChar char=\"•\"/>" } else { "" }) +
  "</a:pPr>" +
  explicit_break_run(text) +
  (if trailing_break { "<a:br/>" } else { "" }) +
  "</a:p>"
}

///|
test "PPTX outer paragraph spacing does not shift vertical anchors" {
  for anchor in ["t", "ctr", "b"] {
    for kind in ["", "title", "ctrTitle"] {
      let base = trailing_layout_result(
        anchor,
        outer_spacing_paragraph("Visible", 0, 0),
        kind~,
      )
      let spaced = trailing_layout_result(
        anchor,
        outer_spacing_paragraph("Visible", 1000, 2000),
        kind~,
      )
      assert_eq(base.bdf, spaced.bdf)
    }
  }
}

///|
test "PPTX preserves internal paragraph spacing while excluding outer edges" {
  for anchor in ["t", "ctr", "b"] {
    let base = trailing_layout_result(
      anchor,
      outer_spacing_paragraph("First", 0, 2000) +
      outer_spacing_paragraph("Next", 1000, 0),
    )
    let spaced = trailing_layout_result(
      anchor,
      outer_spacing_paragraph("First", 9900, 2000) +
      outer_spacing_paragraph("Next", 1000, 9900),
    )
    assert_eq(base.bdf, spaced.bdf)
    let first = trailing_layout_y(spaced, "First")
    let next = trailing_layout_y(spaced, "Next")
    assert_true((next - first - 50.0).abs() < 0.0001)
  }
}

///|
test "PPTX outer spacing with list and trailing blank line preserves structure" {
  for anchor in ["t", "ctr", "b"] {
    for kind in ["", "title"] {
      let base = trailing_layout_result(
        anchor,
        outer_spacing_paragraph(
          "Visible",
          0,
          0,
          bullet=true,
          trailing_break=true,
        ),
        kind~,
      )
      let spaced = trailing_layout_result(
        anchor,
        outer_spacing_paragraph(
          "Visible",
          1000,
          2000,
          bullet=true,
          trailing_break=true,
        ),
        kind~,
      )
      assert_eq(base.bdf, spaced.bdf)
    }
  }
}

///|
test "PPTX empty text body and zero spacing controls remain valid" {
  for anchor in ["t", "ctr", "b"] {
    let empty = trailing_layout_result(anchor, "")
    assert_eq(empty.warnings, [
      "no fonts found; text is laid out with estimated metrics and not embedded",
    ])
    let first = trailing_layout_result(
      anchor,
      outer_spacing_paragraph("Visible", 0, 0),
    )
    let repeat = trailing_layout_result(
      anchor,
      outer_spacing_paragraph("Visible", 0, 0),
    )
    assert_eq(first.bdf, repeat.bdf)
  }
}
