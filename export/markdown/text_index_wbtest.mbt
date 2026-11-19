///|
fn indexed_text_node(parent : Int32) -> @render.TextNode {
  {
    kind: "paragraph",
    parent,
    level: None,
    row: None,
    col: None,
    rows: None,
    cols: None,
    scope: None,
    alt: None,
    bounds: None,
    data: None,
    code: false,
    quote: 0,
    list: None,
  }
}

///|
fn indexed_text_run(node : Int32, text : String) -> @render.TextRun {
  {
    text,
    x: 0.0,
    y: 0.0,
    advance: 0.0,
    size: 10.0,
    font: None,
    align: 0,
    matrix: (1.0, 0.0, 0.0, 1.0, 0.0, 0.0),
    separator: 0,
    ordinal: 0,
    alt_text: false,
    lang: "",
    node,
  }
}

///|
test "Markdown subtree run ranges preserve order and filter unrelated runs" {
  let content : @render.TextContent = {
    nodes: [-1, 0, 1, 0, -1, 4].map(indexed_text_node),
    runs: [
      indexed_text_run(2, "child"),
      indexed_text_run(5, "other root"),
      indexed_text_run(0, ""),
      indexed_text_run(-1, "unstructured"),
      indexed_text_run(3, "sibling"),
      indexed_text_run(0, "parent"),
      indexed_text_run(7, "invalid"),
    ],
    links: [],
  }
  let index = MarkdownTextIndex::new(content)
  assert_eq(index.children(-1), [0, 4])
  assert_eq(index.children(0), [1, 3])
  assert_eq(index.children(1), [2])
  assert_true(index.children(2).is_empty())
  assert_eq(index.runs_for(0, include_empty=true).map(run => run.text), [
    "child", "", "sibling", "parent",
  ])
  assert_eq(index.runs_for(0).map(run => run.text), [
    "child", "sibling", "parent",
  ])
  assert_eq(index.runs_for(4).map(run => run.text), ["other root"])
  assert_true(index.runs_for(-1).is_empty())
  assert_true(index.runs_for(7).is_empty())
  let filtered = MarkdownTextIndex::new({
    ..content,
    runs: [indexed_text_run(3, "new snapshot")],
  })
  assert_eq(filtered.runs_for(0).map(run => run.text), ["new snapshot"])
  assert_eq(index.runs_for(1).map(run => run.text), ["child"])
}

///|
test "Markdown text queries retain bounded fallback for invalid or non-preorder nodes" {
  let index = MarkdownTextIndex::new({
    nodes: [-1, -1, 0, 8, 4].map(indexed_text_node),
    runs: [
      indexed_text_run(0, "root"),
      indexed_text_run(3, "invalid parent"),
      indexed_text_run(4, "cycle"),
      indexed_text_run(2, "late child"),
      indexed_text_run(8, "invalid node"),
    ],
    links: [],
  })
  assert_eq(index.children(0), [2])
  assert_eq(index.runs_for(0).map(run => run.text), ["root", "late child"])
  assert_true(index.runs_for(1).is_empty())
  assert_eq(index.runs_for(3).map(run => run.text), ["invalid parent"])
  assert_eq(index.runs_for(4).map(run => run.text), ["cycle"])
  let unstructured = MarkdownTextIndex::new({
    nodes: [],
    runs: [indexed_text_run(-1, "unstructured")],
    links: [],
  })
  assert_true(unstructured.children(-1).is_empty())
  assert_true(unstructured.runs_for(0).is_empty())
}

///|
test "Markdown text queries do not leak between views or export calls" {
  let writer = @core.DocumentWriter::new()
  for (id, label) in [("one", "First item"), ("two", "Second item")] {
    let body = markdown_code_object()
    body.mark(@core.MARK_LIST, "bullet")
    body.mark(@core.MARK_LIST_ITEM, "")
    body.fill_text(label, 10, 40, 70)
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_END, "")
    let object = writer.add_part("obj", body.encode())
    writer.add_view(
      Json::object({
        "id": Json::string(id),
        "kind": Json::string("fixed"),
        "pages": Json::array([
          Json::object({
            "w": Json::number(100),
            "h": Json::number(100),
            "layers": Json::array([
              Json::object({
                "role": Json::string("body"),
                "obj": Json::string(object),
              }),
            ]),
          }),
        ]),
      }),
    )
  }
  let input = writer.write_single()
  let options = { ..MarkdownOptions::new(), views: ["two", "one", "two"], }
  let render = write_bytes(input, options)
  assert_eq(render.views, 3)
  assert_eq(
    render.markdown,
    "# two\n\n- Second item\n\n# one\n\n- First item\n\n# two\n\n- Second item\n",
  )
  let invalid = Some(write_bytes(b"invalid", MarkdownOptions::new())) catch {
    _ => None
  }
  assert_true(invalid is None)
  let other = write_bytes(markdown_views_fixture(), MarkdownOptions::new())
  assert_eq(other.markdown, "# First \\[x\\]\n\nOne\n\n# Second\n\nTwo\n")
  assert_eq(write_bytes(input, options).markdown, render.markdown)
}
