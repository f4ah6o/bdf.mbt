///|
fn explicit_break_run(text : String) -> String {
  "<a:r><a:rPr sz=\"1800\"/><a:t>" + text + "</a:t></a:r>"
}

///|
fn explicit_break_marks(
  kind : String,
  body : String,
  bullet~ : Bool = false,
) -> Array[(Int32, String)] raise {
  let props = if bullet {
    "<a:pPr><a:buChar char=\"•\"/></a:pPr>"
  } else {
    ""
  }
  let result = title_paragraph_result(kind, "<a:p>" + props + body + "</a:p>")
  let out : Array[(Int32, String)] = []
  for command in pptx_figure_body_commands(result) {
    if command is @render.Mark(kind, value) &&
      (
        kind == 0 ||
        kind == 1 ||
        kind == 5 ||
        kind == 6 ||
        kind == 7 ||
        kind == 8 ||
        kind == 11
      ) {
      out.push((kind, value))
    }
  }
  out
}

///|
test "PPTX explicit break restarts heading or paragraph" {
  let body = explicit_break_run("Before") +
    "<a:br/>" +
    explicit_break_run("After")
  for kind in ["title", "ctrTitle"] {
    assert_eq(explicit_break_marks(kind, body), [(6, "1"), (6, "1")])
  }
  assert_eq(explicit_break_marks("", body), [(0, "")])
}

///|
test "PPTX explicit breaks preserve leading trailing and empty boundaries" {
  for
    body in [
      "<a:br/>" + explicit_break_run("After"),
      explicit_break_run("Before") + "<a:br/>",
      "<a:br/>",
    ] {
    for kind in ["title", "ctrTitle"] {
      assert_eq(explicit_break_marks(kind, body), [(6, "1"), (6, "1")])
    }
    assert_eq(explicit_break_marks("", body), [(0, "")])
  }
  for
    body in [
      explicit_break_run("Before") +
      "<a:br/><a:br/>" +
      explicit_break_run("After"),
      "<a:br/><a:br/>",
    ] {
    assert_eq(explicit_break_marks("title", body), [
      (6, "1"),
      (6, "1"),
      (6, "1"),
    ])
    assert_eq(explicit_break_marks("", body), [(0, ""), (0, "")])
  }
}

///|
test "PPTX explicit break continues list item without reopening list" {
  let body = explicit_break_run("Before") +
    "<a:br/>" +
    explicit_break_run("After")
  assert_eq(explicit_break_marks("", body, bullet=true), [
    (7, "bullet"),
    (8, ""),
    (1, ""),
    (0, ""),
    (11, ""),
  ])
  assert_eq(explicit_break_marks("title", body, bullet=true), [
    (6, "1"),
    (1, ""),
    (6, "1"),
  ])
}

///|
test "PPTX automatic wraps retain line marks in title" {
  let body = explicit_break_run(
    "word word word word word word word word word word word word word word word word word word word word word word word word word word word word word word word word word word word word word word word word",
  )
  let marks = explicit_break_marks("title", body)
  assert_true(marks.length() > 1)
  assert_eq(marks[0], (6, "1"))
  for i in 1..<marks.length() {
    assert_eq(marks[i], (1, ""))
  }
}

///|
test "PPTX trailing break stays within list before close" {
  let body = explicit_break_run("Before") + "<a:br/>"
  assert_eq(explicit_break_marks("", body, bullet=true), [
    (7, "bullet"),
    (8, ""),
    (1, ""),
    (0, ""),
    (11, ""),
  ])
  assert_eq(explicit_break_marks("ctrTitle", body, bullet=true), [
    (6, "1"),
    (1, ""),
    (6, "1"),
  ])
}
