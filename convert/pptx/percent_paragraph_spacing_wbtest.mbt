///|
fn percent_spacing_run(text : String, size : String) -> String {
  "<a:r><a:rPr sz=\"" + size + "\"/><a:t>" + text + "</a:t></a:r>"
}

///|
fn percent_spacing_p(body : String, before : Bool, after : Bool) -> String {
  "<a:p><a:pPr>" +
  (if before { "<a:spcBef><a:spcPct val=\"100000\"/></a:spcBef>" } else { "" }) +
  (if after { "<a:spcAft><a:spcPct val=\"100000\"/></a:spcAft>" } else { "" }) +
  "</a:pPr>" +
  body +
  "</a:p>"
}

///|
fn percent_spacing_after(body : String) -> Double raise {
  let next = percent_spacing_p(
    percent_spacing_run("Next", "1800"),
    false,
    false,
  )
  let a = trailing_layout_y(
    trailing_layout_result("t", percent_spacing_p(body, false, true) + next),
    "Next",
  )
  let b = trailing_layout_y(
    trailing_layout_result("t", percent_spacing_p(body, false, false) + next),
    "Next",
  )
  a - b
}

///|
test "PPTX after percentage uses last line metrics not paragraph maximum" {
  let one = percent_spacing_after(percent_spacing_run("Small", "1800"))
  let mixed = percent_spacing_after(
    percent_spacing_run("Big", "3600") +
    "<a:br/>" +
    percent_spacing_run("Small", "1800"),
  )
  assert_true((one - mixed).abs() < 0.0001)
}

///|
test "PPTX before percentage uses first line metrics not paragraph maximum" {
  let prev = percent_spacing_p(
    percent_spacing_run("Prev", "1800"),
    false,
    false,
  )
  let small = percent_spacing_run("Small", "1800")
  let mixed = small + "<a:br/>" + percent_spacing_run("Big", "3600")
  let a = trailing_layout_y(
      trailing_layout_result("t", prev + percent_spacing_p(mixed, true, false)),
      "Small",
    ) -
    trailing_layout_y(
      trailing_layout_result("t", prev + percent_spacing_p(mixed, false, false)),
      "Small",
    )
  let b = trailing_layout_y(
      trailing_layout_result("t", prev + percent_spacing_p(small, true, false)),
      "Small",
    ) -
    trailing_layout_y(
      trailing_layout_result("t", prev + percent_spacing_p(small, false, false)),
      "Small",
    )
  assert_true((a - b).abs() < 0.0001)
}

///|
test "PPTX uniform line percentage control" {
  let a = percent_spacing_after(percent_spacing_run("First", "1800"))
  let b = percent_spacing_after(
    percent_spacing_run("First", "1800") +
    "<a:br/>" +
    percent_spacing_run("Last", "1800"),
  )
  assert_true((a - b).abs() < 0.0001)
}

///|
test "PPTX percentage keeps largest boundary line metrics" {
  let large = percent_spacing_after(percent_spacing_run("Large", "3600"))
  let mixed = percent_spacing_after(
    percent_spacing_run("Small", "1800") +
    "<a:br/>" +
    percent_spacing_run("Large", "3600"),
  )
  assert_true((large - mixed).abs() < 0.0001)
}

///|
test "PPTX percentage spacing matches fixed point geometry across anchors and titles" {
  let mix = percent_spacing_run("Big", "3600") +
    "<a:br/>" +
    percent_spacing_run("Small", "1800")
  let percent = percent_spacing_p(mix, false, true)
  let points = "<a:p><a:pPr><a:spcAft><a:spcPts val=\"2070\"/></a:spcAft></a:pPr>" +
    mix +
    "</a:p>"
  let next = percent_spacing_p(
    percent_spacing_run("Next", "1800"),
    false,
    false,
  )
  for anchor in ["t", "ctr", "b"] {
    for kind in ["", "title", "ctrTitle"] {
      let a = trailing_layout_result(anchor, percent + next, kind~)
      let b = trailing_layout_result(anchor, points + next, kind~)
      assert_eq(a.bdf, b.bdf)
    }
  }
}

///|
test "PPTX list percentage spacing follows last line and retains list structure" {
  let body = percent_spacing_run("Big", "3600") +
    "<a:br/>" +
    percent_spacing_run("Small", "1800")
  let bullet = "<a:buChar char=\"•\"/>"
  let a = "<a:p><a:pPr>" +
    bullet +
    "<a:spcAft><a:spcPct val=\"100000\"/></a:spcAft></a:pPr>" +
    body +
    "</a:p>"
  let b = "<a:p><a:pPr>" +
    bullet +
    "<a:spcAft><a:spcPts val=\"2070\"/></a:spcAft></a:pPr>" +
    body +
    "</a:p>"
  let next = percent_spacing_p(
    percent_spacing_run("Next", "1800"),
    false,
    false,
  )
  assert_eq(
    trailing_layout_result("t", a + next).bdf,
    trailing_layout_result("t", b + next).bdf,
  )
}
