///|
// Synthetic public fixture: two cells/categories, no external workbook.
fn shared_chart_fixture_book() -> XlsxWorkbook raise {
  let bytes = @base64.decode(
    "UEsDBBQAAAAAAFmYcl3y7KMrjAAAAIwAAAATAAAAW0NvbnRlbnRfVHlwZXNdLnhtbDxUeXBlcyB4bWxucz0iaHR0cDovL3NjaGVtYXMub3BlbnhtbGZvcm1hdHMub3JnL3BhY2thZ2UvMjAwNi9jb250ZW50LXR5cGVzIj48RGVmYXVsdCBFeHRlbnNpb249InhtbCIgQ29udGVudFR5cGU9ImFwcGxpY2F0aW9uL3htbCIvPjwvVHlwZXM+UEsDBBQAAAAAAFmYcl2bW43CIgEAACIBAAAYAAAAeGwvd29ya3NoZWV0cy9zaGVldDEueG1sPHdvcmtzaGVldCB4bWxucz0iaHR0cDovL3NjaGVtYXMub3BlbnhtbGZvcm1hdHMub3JnL3NwcmVhZHNoZWV0bWwvMjAwNi9tYWluIj48c2hlZXREYXRhPjxyb3cgcj0iMSI+PGMgcj0iQTEiIHQ9ImlubGluZVN0ciI+PGlzPjx0Pk5vcnRoPC90PjwvaXM+PC9jPjxjIHI9IkIxIj48dj4xMjwvdj48L2M+PC9yb3c+PHJvdyByPSIyIj48YyByPSJBMiIgdD0iaW5saW5lU3RyIj48aXM+PHQ+U291dGg8L3Q+PC9pcz48L2M+PGMgcj0iQjIiPjx2PjIzPC92PjwvYz48L3Jvdz48L3NoZWV0RGF0YT48L3dvcmtzaGVldD5QSwMEFAAAAAAAWZhyXZvTnajMAAAAzAAAABQAAAB4bC9jaGFydHMvY2hhcnQxLnhtbDxjaGFydFNwYWNlPjxjaGFydD48cGxvdEFyZWE+PGJhckNoYXJ0PjxzZXI+PHR4Pjx2PlNhbGVzPC92PjwvdHg+PGNhdD48c3RyUmVmPjxmPkRhdGEhQTE6QTI8L2Y+PC9zdHJSZWY+PC9jYXQ+PHZhbD48bnVtUmVmPjxmPkRhdGEhQjE6QjI8L2Y+PC9udW1SZWY+PC92YWw+PC9zZXI+PC9iYXJDaGFydD48L3Bsb3RBcmVhPjwvY2hhcnQ+PC9jaGFydFNwYWNlPlBLAwQUAAAAAABZmHJdWqGe8OwAAADsAAAAIwAAAHhsL2RyYXdpbmdzL19yZWxzL2RyYXdpbmcxLnhtbC5yZWxzPFJlbGF0aW9uc2hpcHMgeG1sbnM9Imh0dHA6Ly9zY2hlbWFzLm9wZW54bWxmb3JtYXRzLm9yZy9wYWNrYWdlLzIwMDYvcmVsYXRpb25zaGlwcyI+PFJlbGF0aW9uc2hpcCBJZD0icklkMSIgVHlwZT0iaHR0cDovL3NjaGVtYXMub3BlbnhtbGZvcm1hdHMub3JnL29mZmljZURvY3VtZW50LzIwMDYvcmVsYXRpb25zaGlwcy9jaGFydCIgVGFyZ2V0PSIuLi9jaGFydHMvY2hhcnQxLnhtbCIvPjwvUmVsYXRpb25zaGlwcz5QSwMEFAAAAAAAWZhyXZHQ1X3HAAAAxwAAABgAAAB4bC9kcmF3aW5ncy9kcmF3aW5nMS54bWw8d3NEcj48YWJzb2x1dGVBbmNob3I+PHBvcyB4PSIxMjcwMDAiIHk9IjI1NDAwMCIvPjxleHQgY3g9IjQzMTgwMDAiIGN5PSIyNTE0NjAwIi8+PGdyYXBoaWNGcmFtZT48Z3JhcGhpYz48Z3JhcGhpY0RhdGE+PGNoYXJ0IGlkPSJySWQxIi8+PC9ncmFwaGljRGF0YT48L2dyYXBoaWM+PC9ncmFwaGljRnJhbWU+PC9hYnNvbHV0ZUFuY2hvcj48L3dzRHI+UEsBAhQDFAAAAAAAWZhyXfLsoyuMAAAAjAAAABMAAAAAAAAAAAAAAIABAAAAAFtDb250ZW50X1R5cGVzXS54bWxQSwECFAMUAAAAAABZmHJdm1uNwiIBAAAiAQAAGAAAAAAAAAAAAAAAgAG9AAAAeGwvd29ya3NoZWV0cy9zaGVldDEueG1sUEsBAhQDFAAAAAAAWZhyXZvTnajMAAAAzAAAABQAAAAAAAAAAAAAAIABFQIAAHhsL2NoYXJ0cy9jaGFydDEueG1sUEsBAhQDFAAAAAAAWZhyXVqhnvDsAAAA7AAAACMAAAAAAAAAAAAAAIABEwMAAHhsL2RyYXdpbmdzL19yZWxzL2RyYXdpbmcxLnhtbC5yZWxzUEsBAhQDFAAAAAAAWZhyXZHQ1X3HAAAAxwAAABgAAAAAAAAAAAAAAIABQAQAAHhsL2RyYXdpbmdzL2RyYXdpbmcxLnhtbFBLBQYAAAAABQAFAGABAAA9BQAAAAA="[:],
  )
  {
    package: @ooxml.open_ooxml(bytes),
    part: "xl/workbook.xml",
    date1904: false,
    warnings: [],
    cached_shared_strings: None,
    sheets: [
      {
        name: "Data",
        part: "xl/worksheets/sheet1.xml",
        chart: false,
        hidden: false,
        index: 0,
      },
    ],
  }
}

///|
test "shared XLSX chart fills missing references but preserves supplied caches" {
  let book = shared_chart_fixture_book()
  let root = xlsx_draw_parse(
    "<chartSpace><chart><plotArea><barChart><ser><cat><strRef><f>Data!$A$1:$A$2</f></strRef></cat><val><numRef><f>Data!$B$1:$B$2</f></numRef></val></ser></barChart></plotArea></chart></chartSpace>",
  )
  let model = @drawingml.parse_chart(book.xlsx_shared_chart_node(root)).unwrap()
  assert_eq(model.plots[0].series[0].cats, ["North", "South"])
  assert_eq(model.plots[0].series[0].vals, [12.0, 23.0])
  let cache = xlsx_draw_parse(
    "<numRef><f>Data!$B$1:$B$2</f><numCache><pt idx='0'><v>99</v></pt></numCache></numRef>",
  )
  let resolved = book.xlsx_shared_chart_node(cache)
  assert_eq(resolved.children_named("numCache").length(), 1)
  assert_eq(
    resolved.child("numCache").unwrap().child("pt").unwrap().child("v").unwrap().text,
    "99",
  )
  assert_eq(book.xlsx_chart_cells("Data!A1:A1048576").length(), 0)
}

///|
test "shared XLSX chart renders BDF marks text fonts and keeps unsupported legacy" {
  let book = shared_chart_fixture_book()
  for kind in ["barChart", "lineChart", "pieChart"] {
    let root = xlsx_draw_parse(
      "<chartSpace><chart><plotArea><" +
      kind +
      "><ser><tx><v>Sales</v></tx><cat><strRef><f>Data!A1:A2</f></strRef></cat><val><numRef><f>Data!B1:B2</f></numRef></val></ser></" +
      kind +
      "></plotArea></chart></chartSpace>",
    )
    let model = @drawingml.parse_chart(book.xlsx_shared_chart_node(root)).unwrap()
    let object = @core.ObjectBuilder::new()
    object.set_bbox(0.0F, 0.0F, 340.0F, 198.0F)
    @drawingml.render_chart(
      model,
      object,
      0.0,
      0.0,
      340.0,
      198.0,
      xlsx_shared_chart_options(Map([]), "chart_data", None, None),
    )
    let resources = @core.decode_object_resources(object.encode())
    let text = @render.extract_text(resources, _ => None)
    assert_true(!text.runs.is_empty())
    assert_eq(model.table().unwrap().rows.length(), 2)
  }
  let root = xlsx_draw_parse(
    "<chartSpace><chart><plotArea><waterfallChart/></plotArea></chart></chartSpace>",
  )
  assert_true(@drawingml.parse_chart(book.xlsx_shared_chart_node(root)) is None)
}

///|
test "shared XLSX embedded chart uses child BDF and registers table and font" {
  let book = shared_chart_fixture_book()
  let options = xlsx_shared_chart_options(Map([]), "", None, None)
  let drawing = book
    .xlsx_plain_drawing("xl/drawings/drawing1.xml", Map([]), Map([]), [], options)
    .unwrap()
  assert_eq(drawing.pictures.length(), 1)
  assert_true(drawing.chart_models.get(0) is Some(_))
  assert_eq(drawing.pictures[0].image, b"")
  assert_eq(drawing.pictures[0].description, "")
  assert_true(drawing.texts[0].is_empty())
  let writer = @core.DocumentWriter::new()
  let bytes = fixture_workbook(metrics_fixture_font)
  let hash = writer.add_part("font", bytes)
  let font = @sfnt.parse(bytes)
  let object = book.xlsx_shared_chart_object(
    "xl/charts/chart1.xml",
    340.0,
    198.0,
    writer,
    "sheet1_chart0",
    "sheet1",
    Map([]),
    Some(font),
    Some(hash),
  )
  ignore(writer.add_part("obj", object.encode()))
  let doc = @core.open_single(writer.write_single())
  assert_eq(doc.manifest.tables.length(), 1)
  assert_eq(doc.part(hash), bytes)
}

///|
test "shared XLSX caches preserve missing numeric points and quoted sheet names" {
  let book = shared_chart_fixture_book()
  let source = xlsx_draw_parse(
    "<chartSpace><chart><plotArea><lineChart><ser><cat><numRef><f>Data!A1:A2</f></numRef></cat><val><numRef><f>Data!B1:B3</f><numCache/></numRef></val></ser></lineChart></plotArea></chart></chartSpace>",
  )
  let model = @drawingml.parse_chart(book.xlsx_shared_chart_node(source)).unwrap()
  let series = model.plots[0].series[0]
  assert_eq(series.cats, ["North", "South"])
  assert_eq(series.vals.length(), 3)
  assert_true(series.vals[2].is_nan())
  let quoted = { ..book, sheets: [{ ..book.sheets[0], name: "O'Brien", }], }
  assert_eq(
    quoted
    .xlsx_chart_cells("'O''Brien'!$B$1:$B$2", shared=true)
    .map(cell => cell.1),
    [12.0, 23.0],
  )
  let style : @drawingml.ChartTextStyle = {
    family: "Calibri",
    size: 10.0,
    weight: 400,
    italic: false,
    color: 0U,
    spacing: 2.0,
  }
  let options = xlsx_shared_chart_options(Map([]), "", None, None)
  assert_eq((options.measure)(style, "AB"), 15.0)
  assert_eq((options.ascent)(style), 0.9)
  assert_eq((options.descent)(style), 0.25)
}

///|
test "shared XLSX oracle label state font dedupe and embedded reach" {
  let book = shared_chart_fixture_book()
  let writer = @core.DocumentWriter::new()
  let object = book.xlsx_shared_chart_object(
    "xl/charts/chart1.xml",
    432.0,
    288.0,
    writer,
    xlsx_next_chart_table_id(writer),
    "sheet1",
    Map([]),
    None,
    None,
    embedded=true,
  )
  assert_eq(object.bbox(), (-224.0F, -224.0F, 880.0F, 736.0F))
  assert_eq(xlsx_next_chart_table_id(writer), "chart-2")
  assert_eq(object.fonts.length(), 2)
  assert_eq(object.fonts[0].family, "\"Calibri\", sans-serif")
}

///|
test "shared XLSX chartsheet paints white page before chart but embedded does not" {
  let book = shared_chart_fixture_book()
  let writer = @core.DocumentWriter::new()
  let page = book.xlsx_shared_chart_object(
    "xl/charts/chart1.xml",
    432.0,
    288.0,
    writer,
    "chart-1",
    "sheet1",
    Map([]),
    None,
    None,
  )
  let ops = @render.compile_object(@core.decode_object(page.encode()))
  assert_true(ops[0] is FillColor(-1))
  assert_true(ops[1] is FillRect(0.0, 0.0, 432.0, 288.0))
  let embedded = book.xlsx_shared_chart_object(
    "xl/charts/chart1.xml",
    432.0,
    288.0,
    writer,
    "chart-2",
    "sheet2",
    Map([]),
    None,
    None,
    embedded=true,
  )
  let embedded_ops = @render.compile_object(
    @core.decode_object(embedded.encode()),
  )
  assert_true(!(embedded_ops[0] is FillColor(_)))
}

///|
test "shared XLSX preserves nonzero text spacing and checks XML before recursive copy" {
  let options = xlsx_shared_chart_options(Map([]), "", None, None)
  let object = @core.ObjectBuilder::new()
  let style : @drawingml.ChartTextStyle = {
    family: "Calibri",
    size: 10,
    weight: 400,
    italic: false,
    color: 0U,
    spacing: 2,
  }
  (options.label)(object, style, "AB", 0, 0, "l", "t")
  let commands = @render.compile_object(@core.decode_object(object.encode()))
  assert_true(
    commands.any(command => {
      match command {
        @render.TextStyle(_, _, _, spacing) => spacing == 2
        _ => false
      }
    }),
  )
  let book = shared_chart_fixture_book()
  let mut deep : XlsxDrawNode = {
    name: "v",
    attrs: [],
    children: [],
    text: "",
  }
  for _ in 0..<130 {
    deep = { name: "node", attrs: [], children: [deep], text: "", }
  }
  assert_true(
    try {
      ignore(book.xlsx_shared_chart_node(deep))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "shared XLSX chart table fixed page is absent for embedded and one for chartsheet" {
  let book = shared_chart_fixture_book()
  for embedded in [true, false] {
    let writer = @core.DocumentWriter::new()
    ignore(
      book.xlsx_shared_chart_object(
        "xl/charts/chart1.xml",
        432,
        288,
        writer,
        "chart-1",
        "sheet1",
        Map([]),
        None,
        None,
        embedded~,
      ),
    )
    let metadata = writer.tables[0]
    match metadata {
      Object(fields) =>
        assert_eq(
          fields.get("page"),
          if embedded {
            None
          } else {
            Some(Json::number(1))
          },
        )
      _ => abort("table metadata")
    }
  }
}

///|
test "XLSX worksheet text index includes native chart text once" {
  let bytes = fixture_workbook(embedded_chart_titles_fixture)
  let document = @core.open_single(convert_plain_no_fonts(bytes, pages="1").bdf)
  let view = document.manifest.views[0]
  let runs = @core.decode_text_index(document.part(view.text_index.unwrap()))
  assert_eq(runs.filter(run => run.text == "Units").length(), 1)
  let categories = runs.filter(run => ["A", "B", "C"].contains(run.text))
  assert_eq(categories.map(run => run.text), ["A", "B", "C"])
  assert_true(runs.any(run => run.text == "Series 1"))
  assert_true(runs.any(run => run.text == "Series 2"))
  assert_true(runs.all(run => run.text != "Column chart: Units"))
  let unindexed = @core.open_single(
    convert_plain_no_fonts(bytes, pages="1", no_text_index=true).bdf,
  )
  assert_true(unindexed.manifest.views[0].text_index is None)
}

///|
test "XLSX embedded chart with dTable still draws the native chart and stores its data" {
  let bytes = fixture_workbook(
    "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",
  )
  let doc = @core.open_single(convert_plain_no_fonts(bytes).bdf)
  assert_true(doc.manifest.tables.any(table => table.id == "chart-1"))
  assert_false(doc.manifest.parts.any(part => part.kind == "img"))
  let runs = @core.decode_text_index(
    doc.part(doc.manifest.views[0].text_index.unwrap()),
  )
  assert_true(runs.any(run => run.text == "Revenue"))
}
