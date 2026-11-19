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
test "XLSX unsupported ChartEx warns once without emitting an empty SVG" {
  let bytes = fixture_workbook(
    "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",
  )
  let result = convert_plain_no_fonts(bytes)
  assert_eq(result.warnings, [
    "graphic frame content http://schemas.microsoft.com/office/drawing/2014/chartex is not supported",
  ])
  let doc = @core.open_single(result.bdf)
  assert_false(doc.manifest.parts.any(part => part.kind == "img"))
  assert_false(doc.manifest.tables.any(table => table.id.has_prefix("chart-")))
}

///|
test "XLSX ChartEx uses its embedded preview image" {
  let bytes = fixture_workbook(
    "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",
  )
  let result = convert_plain_no_fonts(bytes)
  assert_true(result.warnings.is_empty())
  let doc = @core.open_single(result.bdf)
  let images = doc.manifest.parts.filter(part => part.kind == "img")
  assert_eq(images.length(), 1)
  assert_eq(doc.part(images[0].hash)[:8].to_bytes(), b"\x89PNG\r\n\x1A\n")
  assert_false(doc.manifest.tables.any(table => table.id.has_prefix("chart-")))
}
