///|
fn title_paragraph_result(
  kind : String,
  paragraphs : String,
) -> PptxResult raise {
  let placeholder = if kind == "" {
    ""
  } else {
    "<p:ph type=\"" + kind + "\"/>"
  }
  let slide = pptx_test_slide_prefix +
    "<p:sp><p:nvSpPr><p:cNvPr id=\"2\" name=\"Probe\"/><p:cNvSpPr/><p:nvPr>" +
    placeholder +
    "</p:nvPr></p:nvSpPr><p:spPr><a:xfrm><a:off x=\"0\" y=\"0\"/><a:ext cx=\"6000000\" cy=\"3000000\"/></a:xfrm></p:spPr>" +
    "<p:txBody><a:bodyPr/>" +
    paragraphs +
    "</p:txBody></p:sp>" +
    pptx_test_slide_suffix
  convert(pptx_test_deck(slide, []))
}

///|
fn title_paragraph_marks(
  kind : String,
  paragraphs : String,
) -> Array[(Int32, String)] raise {
  let commands = pptx_figure_body_commands(
    title_paragraph_result(kind, paragraphs),
  )
  let marks : Array[(Int32, String)] = []
  for command in commands {
    match command {
      @render.Mark(kind, payload) =>
        if kind == 6 || kind == 7 || kind == 8 {
          marks.push((kind, payload))
        }
      _ => ()
    }
  }
  marks
}

///|
fn title_paragraph_pair(bullet : String) -> String {
  pptx_list_test_paragraph(0, bullet, "First title") +
  pptx_list_test_paragraph(0, bullet, "Second title")
}

///|
test "PPTX title and centered title mark every paragraph" {
  for kind in ["title", "ctrTitle"] {
    assert_eq(title_paragraph_marks(kind, title_paragraph_pair("")), [
      (6, "1"),
      (6, "1"),
    ])
  }
}

///|
test "PPTX ordinary textbox does not acquire heading marks" {
  assert_eq(title_paragraph_marks("", title_paragraph_pair("")), [])
}

///|
test "PPTX title heading takes precedence over bullets and numbering" {
  for kind in ["title", "ctrTitle"] {
    for
      bullet in [
        "<a:buChar char=\"•\"/>", "<a:buAutoNum type=\"arabicPeriod\"/>",
      ] {
      assert_eq(title_paragraph_marks(kind, title_paragraph_pair(bullet)), [
        (6, "1"),
        (6, "1"),
      ])
    }
  }
}

///|
test "PPTX empty title paragraph retains heading boundary" {
  let paragraphs = pptx_list_test_paragraph(0, "", "First") +
    "<a:p/>" +
    pptx_list_test_paragraph(0, "", "Last")
  for kind in ["title", "ctrTitle"] {
    assert_eq(title_paragraph_marks(kind, paragraphs), [
      (6, "1"),
      (6, "1"),
      (6, "1"),
    ])
  }
  assert_eq(title_paragraph_marks("", paragraphs), [])
}
