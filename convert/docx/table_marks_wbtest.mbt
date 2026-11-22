///|
fn docx_table_marks_text(text : String, props~ : String = "") -> String {
  "<w:p>" + props + "<w:r><w:t>" + text + "</w:t></w:r></w:p>"
}

///|
fn docx_table_marks_cell(inside : String, props~ : String = "") -> String {
  "<w:tc><w:tcPr>" + props + "</w:tcPr>" + inside + "</w:tc>"
}

///|
fn docx_table_marks_row(inside : String, props~ : String = "") -> String {
  "<w:tr><w:trPr>" + props + "</w:trPr>" + inside + "</w:tr>"
}

///|
fn docx_table_marks_table(inside : String) -> String {
  "<w:tbl><w:tblGrid><w:gridCol w:w=\"2700\"/><w:gridCol w:w=\"3700\"/></w:tblGrid>" +
  inside +
  "</w:tbl>"
}

///|
fn docx_table_marks_sequence(
  commands : Array[@render.Command],
) -> Array[String] {
  let out = []
  for command in commands {
    match command {
      @render.Mark(k, p) => {
        if k == @core.MARK_TABLE.to_int() {
          out.push("table")
        }
        if k == @core.MARK_END.to_int() {
          out.push("end")
        }
        if k == @core.MARK_CELL.to_int() {
          out.push("cell:" + p)
        }
        if k == @core.MARK_PARAGRAPH.to_int() {
          out.push("paragraph")
        }
        if k == @core.MARK_HEADING.to_int() {
          out.push("heading:" + p)
        }
        if k == @core.MARK_LINE.to_int() {
          out.push("line")
        }
      }
      @render.FillText(text, _, _, _) =>
        if !text.trim().is_empty() {
          out.push(text)
        }
      _ => ()
    }
  }
  out
}

///|
fn docx_table_marks_synthetic() -> String {
  let head = docx_table_marks_row(
    docx_table_marks_cell(docx_table_marks_text("Header A")) +
    docx_table_marks_cell(docx_table_marks_text("Header B")),
    props="<w:tblHeader/>",
  )
  let span = docx_table_marks_row(
      docx_table_marks_cell(
        "<w:p/>" +
        docx_table_marks_text("Body A") +
        docx_table_marks_text(
          "Small heading",
          props="<w:pPr><w:outlineLvl w:val=\"1\"/></w:pPr>",
        ) +
        "<w:p><w:r><w:t>Second</w:t><w:br/><w:t>line</w:t></w:r></w:p>",
      ) +
      docx_table_marks_cell(
        docx_table_marks_text("Merged B"),
        props="<w:vMerge w:val=\"restart\"/>",
      ),
    ) +
    docx_table_marks_row(
      docx_table_marks_cell("<w:p/>") +
      docx_table_marks_cell("<w:p/>", props="<w:vMerge/>"),
    ) +
    docx_table_marks_row(
      docx_table_marks_cell(
        docx_table_marks_text("Merged bottom"),
        props="<w:gridSpan w:val=\"2\"/>",
      ),
    )
  docx_table_marks_table(head + span)
}

///|
test "physical DOCX tables mark real cells in grid order and preserve following paragraph" {
  let fixture = docx_test_story_document(
    docx_table_marks_text("Before") +
    docx_table_marks_synthetic() +
    docx_table_marks_text("After"),
  )
  let result = convert(fixture)
  let sequence = docx_table_marks_sequence(
    docx_test_page_commands(result, "pages", 0, "body"),
  )
  assert_eq(sequence, [
    "paragraph", "Before", "table", "cell:A1 col", "Header A", "cell:B1 col", "Header B",
    "cell:A2", "Body A", "heading:2", "Small heading", "paragraph", "Second", "line",
    "line", "cell:B2:B3", "Merged B", "cell:A4:B4", "Merged bottom", "end", "paragraph",
    "After",
  ])
  let scroll = docx_test_page_commands(result, "scroll", 0, "body")
  for command in scroll {
    if command is @render.Mark(k, _) {
      assert_false(
        k == @core.MARK_TABLE.to_int() || k == @core.MARK_CELL.to_int(),
      )
    }
  }
  let document = @core.open_single(result.bdf)
  let hash = document.manifest.views[0].text_index.unwrap()
  let index = @core.decode_text_index(document.part(hash))
  assert_true(index.any(fn(run) { run.text == "After" }))
}

///|
test "physical DOCX leaves non-admitted split nested and invalid grid or roles unmarked" {
  let valid = docx_table_marks_cell(docx_table_marks_text("Left"))
  let other = docx_table_marks_cell(docx_table_marks_text("Right"))
  let bad_rows = [
    docx_table_marks_row(
      valid +
      docx_table_marks_cell(
        docx_table_marks_text("Orphan"),
        props="<w:vMerge/>",
      ),
    ),
    docx_table_marks_row(
      docx_table_marks_cell(
        docx_table_marks_text("Invalid span"),
        props="<w:gridSpan w:val=\"invalid\"/>",
      ) +
      other,
    ),
    docx_table_marks_row(
      docx_table_marks_cell(
        docx_table_marks_text("Vertical"),
        props="<w:textDirection w:val=\"tbRl\"/>",
      ) +
      other,
    ),
    docx_table_marks_row(
      docx_table_marks_cell(
        "<w:p><w:r><w:t>Trailing break</w:t><w:br w:type=\"page\"/></w:r></w:p>",
      ) +
      other,
    ),
    docx_table_marks_row(valid + other) +
    docx_table_marks_row(valid + other, props="<w:tblHeader/>"),
    docx_table_marks_row(
      valid + other,
      props="<w:tblHeader w:val=\"invalid\"/>",
    ),
    docx_table_marks_row(valid + other) +
    docx_table_marks_row(
      valid + other,
      props="<w:trHeight w:val=\"22000\" w:hRule=\"exact\"/>",
    ),
    docx_table_marks_row(
      valid + docx_table_marks_cell(docx_table_marks_synthetic() + "<w:p/>"),
    ),
    docx_table_marks_row(
      docx_table_marks_cell(
        docx_table_marks_text("Wide"),
        props="<w:gridSpan w:val=\"2\"/><w:vMerge w:val=\"restart\"/>",
      ),
    ) +
    docx_table_marks_row(
      docx_table_marks_cell("<w:p/>", props="<w:vMerge/>") + other,
    ),
  ]
  for rows in bad_rows {
    let result = convert(docx_test_story_document(docx_table_marks_table(rows)))
    let doc = @core.open_single(result.bdf)
    for view in doc.manifest.views {
      for page in view.pages {
        for layer in page.layers {
          let commands = @render.decode_commands(doc.part(layer.object))
          for command in commands {
            if command is @render.Mark(k, _) {
              assert_false(
                k == @core.MARK_TABLE.to_int() || k == @core.MARK_CELL.to_int(),
              )
            }
          }
        }
      }
    }
  }
}

///|
test "explicit physical Word to Markdown keeps the merged table and adjacent text" {
  let fixture = docx_test_story_document(
    docx_table_marks_text("Before table") +
    docx_table_marks_synthetic() +
    docx_table_marks_text("After table"),
  )
  let bdf = convert(fixture).bdf
  let options = @mdexport.MarkdownOptions::new()
  let pages = @mdexport.write_bytes(bdf, { ..options, views: ["pages"], })
  assert_true(
    pages.markdown.contains(
      "Before table\n\n| Header A | Header B |\n|---|---|\n" +
      "| Body A<br>Small heading<br>Second line | Merged B |\n" +
      "| Merged bottom |  |\n\nAfter table",
    ),
    msg=pages.markdown,
  )
  let scroll = @mdexport.write_bytes(bdf, options)
  assert_false(scroll.markdown.contains("| Header A | Header B |"))
}

///|
test "physical DOCX leaves conflicting singleton Word grid, merge, or header properties unmarked" {
  let content = docx_table_marks_text("First")
  let first = docx_table_marks_cell(content)
  let second = docx_table_marks_cell(docx_table_marks_text("Second"))
  let rows = docx_table_marks_row(first + second)
  let cases = [
    docx_table_marks_table(
      docx_table_marks_row(
        docx_table_marks_cell(
          content,
          props="<w:gridSpan w:val=\"1\"/><w:gridSpan w:val=\"2\"/>",
        ) +
        second,
      ),
    ),
    docx_table_marks_table(
      docx_table_marks_row(
        docx_table_marks_cell(
          content,
          props="<w:vMerge w:val=\"restart\"/><w:vMerge/>",
        ) +
        second,
      ) +
      docx_table_marks_row(
        docx_table_marks_cell("<w:p/>", props="<w:vMerge/>") + second,
      ),
    ),
    docx_table_marks_table(
      docx_table_marks_row(
        first + second,
        props="<w:tblHeader/><w:tblHeader w:val=\"false\"/>",
      ),
    ),
    docx_table_marks_table(
      docx_table_marks_row(
        first + second,
        props="<w:gridBefore w:val=\"0\"/><w:gridBefore w:val=\"1\"/>",
      ),
    ),
    docx_table_marks_table(
      "<w:tblGrid><w:gridCol w:w=\"6500\"/></w:tblGrid>" + rows,
    ),
    docx_table_marks_table(
      docx_table_marks_row(
        "<w:tc><w:tcPr/><w:tcPr><w:gridSpan w:val=\"2\"/></w:tcPr>" +
        content +
        "</w:tc>" +
        second,
      ),
    ),
  ]
  for table in cases {
    let input = docx_test_story_document(
      docx_table_marks_text("Before") + table + docx_table_marks_text("After"),
    )
    let commands = docx_test_page_commands(convert(input), "pages", 0, "body")
    assert_true(docx_test_commands_text(commands).contains("First"))
    assert_true(docx_test_commands_text(commands).contains("Second"))
    for command in commands {
      if command is @render.Mark(k, _) {
        assert_false(
          k == @core.MARK_TABLE.to_int() || k == @core.MARK_CELL.to_int(),
        )
      }
    }
  }
}
