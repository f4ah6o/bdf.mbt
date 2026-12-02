///|
// Synthetic public fixture: two cells/categories, no external workbook.
fn shared_chart_fixture_book() -> XlsxWorkbook raise {
  let bytes = @base64.decode(
    "UEsDBBQAAAAAAFmYcl3y7KMrjAAAAIwAAAATAAAAW0NvbnRlbnRfVHlwZXNdLnhtbDxUeXBlcyB4bWxucz0iaHR0cDovL3NjaGVtYXMub3BlbnhtbGZvcm1hdHMub3JnL3BhY2thZ2UvMjAwNi9jb250ZW50LXR5cGVzIj48RGVmYXVsdCBFeHRlbnNpb249InhtbCIgQ29udGVudFR5cGU9ImFwcGxpY2F0aW9uL3htbCIvPjwvVHlwZXM+UEsDBBQAAAAAAFmYcl2bW43CIgEAACIBAAAYAAAAeGwvd29ya3NoZWV0cy9zaGVldDEueG1sPHdvcmtzaGVldCB4bWxucz0iaHR0cDovL3NjaGVtYXMub3BlbnhtbGZvcm1hdHMub3JnL3NwcmVhZHNoZWV0bWwvMjAwNi9tYWluIj48c2hlZXREYXRhPjxyb3cgcj0iMSI+PGMgcj0iQTEiIHQ9ImlubGluZVN0ciI+PGlzPjx0Pk5vcnRoPC90PjwvaXM+PC9jPjxjIHI9IkIxIj48dj4xMjwvdj48L2M+PC9yb3c+PHJvdyByPSIyIj48YyByPSJBMiIgdD0iaW5saW5lU3RyIj48aXM+PHQ+U291dGg8L3Q+PC9pcz48L2M+PGMgcj0iQjIiPjx2PjIzPC92PjwvYz48L3Jvdz48L3NoZWV0RGF0YT48L3dvcmtzaGVldD5QSwMEFAAAAAAAWZhyXZvTnajMAAAAzAAAABQAAAB4bC9jaGFydHMvY2hhcnQxLnhtbDxjaGFydFNwYWNlPjxjaGFydD48cGxvdEFyZWE+PGJhckNoYXJ0PjxzZXI+PHR4Pjx2PlNhbGVzPC92PjwvdHg+PGNhdD48c3RyUmVmPjxmPkRhdGEhQTE6QTI8L2Y+PC9zdHJSZWY+PC9jYXQ+PHZhbD48bnVtUmVmPjxmPkRhdGEhQjE6QjI8L2Y+PC9udW1SZWY+PC92YWw+PC9zZXI+PC9iYXJDaGFydD48L3Bsb3RBcmVhPjwvY2hhcnQ+PC9jaGFydFNwYWNlPlBLAwQUAAAAAABZmHJdWqGe8OwAAADsAAAAIwAAAHhsL2RyYXdpbmdzL19yZWxzL2RyYXdpbmcxLnhtbC5yZWxzPFJlbGF0aW9uc2hpcHMgeG1sbnM9Imh0dHA6Ly9zY2hlbWFzLm9wZW54bWxmb3JtYXRzLm9yZy9wYWNrYWdlLzIwMDYvcmVsYXRpb25zaGlwcyI+PFJlbGF0aW9uc2hpcCBJZD0icklkMSIgVHlwZT0iaHR0cDovL3NjaGVtYXMub3BlbnhtbGZvcm1hdHMub3JnL29mZmljZURvY3VtZW50LzIwMDYvcmVsYXRpb25zaGlwcy9jaGFydCIgVGFyZ2V0PSIuLi9jaGFydHMvY2hhcnQxLnhtbCIvPjwvUmVsYXRpb25zaGlwcz5QSwMEFAAAAAAAWZhyXZHQ1X3HAAAAxwAAABgAAAB4bC9kcmF3aW5ncy9kcmF3aW5nMS54bWw8d3NEcj48YWJzb2x1dGVBbmNob3I+PHBvcyB4PSIxMjcwMDAiIHk9IjI1NDAwMCIvPjxleHQgY3g9IjQzMTgwMDAiIGN5PSIyNTE0NjAwIi8+PGdyYXBoaWNGcmFtZT48Z3JhcGhpYz48Z3JhcGhpY0RhdGE+PGNoYXJ0IGlkPSJySWQxIi8+PC9ncmFwaGljRGF0YT48L2dyYXBoaWM+PC9ncmFwaGljRnJhbWU+PC9hYnNvbHV0ZUFuY2hvcj48L3dzRHI+UEsBAhQDFAAAAAAAWZhyXfLsoyuMAAAAjAAAABMAAAAAAAAAAAAAAIABAAAAAFtDb250ZW50X1R5cGVzXS54bWxQSwECFAMUAAAAAABZmHJdm1uNwiIBAAAiAQAAGAAAAAAAAAAAAAAAgAG9AAAAeGwvd29ya3NoZWV0cy9zaGVldDEueG1sUEsBAhQDFAAAAAAAWZhyXZvTnajMAAAAzAAAABQAAAAAAAAAAAAAAIABFQIAAHhsL2NoYXJ0cy9jaGFydDEueG1sUEsBAhQDFAAAAAAAWZhyXVqhnvDsAAAA7AAAACMAAAAAAAAAAAAAAIABEwMAAHhsL2RyYXdpbmdzL19yZWxzL2RyYXdpbmcxLnhtbC5yZWxzUEsBAhQDFAAAAAAAWZhyXZHQ1X3HAAAAxwAAABgAAAAAAAAAAAAAAIABQAQAAHhsL2RyYXdpbmdzL2RyYXdpbmcxLnhtbFBLBQYAAAAABQAFAGABAAA9BQAAAAA="[:],
  )
  {
    ooxml_package: @ooxml.open_ooxml(bytes),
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
  let object = @core.decode_object(page.encode())
  let (x, y, width, height) = object.bbox
  // Numeric equality alone cannot distinguish -0.0 from +0.0.
  assert_eq(x.reinterpret_as_uint64(), 0UL)
  assert_eq(y.reinterpret_as_uint64(), 0UL)
  assert_eq((width, height), (432.0, 288.0))
  let ops = @render.compile_object(object)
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
    has_noncanonical_chart_names: false,
    chart_property: None,
    children: [],
    text: "",
  }
  for _ in 0..<130 {
    deep = {
      name: "node",
      attrs: [],
      has_noncanonical_chart_names: false,
      chart_property: None,
      children: [deep],
      text: "",
    }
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

///|
test "XLSX unusable ChartEx previews preserve the worksheet and warn as appropriate" {
  let bytes = fixture_workbook(
    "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",
  )
  for
    (pages, expected) in [
      ("1", []),
      ("2", ["image xl/media/preview.png: missing part xl/media/preview.png"]),
      ("3", ["linked (external) images are not embedded"]),
      ("4", ["unsupported image format (xl/charts/chartEx1.xml)"]),
    ] {
    let result = convert_plain_no_fonts(bytes, pages~)
    assert_eq(result.warnings, expected)
    let doc = @core.open_single(result.bdf)
    assert_eq(doc.manifest.views.length(), 1)
    assert_false(doc.manifest.parts.any(part => part.kind == "img"))
    assert_false(
      doc.manifest.tables.any(table => table.id.has_prefix("chart-")),
    )
    let view = doc.manifest.views[0]
    let runs = @core.decode_text_index(doc.part(view.text_index.unwrap()))
    assert_true(runs.any(run => run.text == "A"))
  }
}

///|
test "XLSX ChartEx preview uses its own frame-local placement" {
  let bytes = fixture_workbook(
    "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",
  )
  let result = convert_plain_no_fonts(bytes)
  assert_true(result.warnings.is_empty())
  let doc = @core.open_single(result.bdf)
  assert_eq(doc.manifest.views[0].cols.map(run => run.count), [13])
  assert_eq(doc.manifest.parts.filter(part => part.kind == "img").length(), 1)
  let mut found = false
  for part in doc.manifest.parts {
    if part.kind != "obj" {
      continue
    }
    let object = @core.decode_object(doc.part(part.hash))
    if object.images.is_empty() {
      continue
    }
    let commands = @render.compile_object(object)
    assert_true(commands.any(command => command is @render.Translate(36, 36)))
    assert_true(
      commands.any(command => command is @render.Image(_, 0, 0, 72, 72)),
    )
    found = true
  }
  assert_true(found)
}

///|
test "XLSX ChartEx preview combines source crop, destination insets and opacity" {
  let bytes = fixture_workbook(
    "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",
  )
  let result = convert_plain_no_fonts(bytes)
  assert_true(result.warnings.is_empty())
  let doc = @core.open_single(result.bdf)
  assert_eq(doc.manifest.parts.filter(part => part.kind == "img").length(), 1)
  let mut found = false
  for part in doc.manifest.parts {
    if part.kind != "obj" {
      continue
    }
    let object = @core.decode_object(doc.part(part.hash))
    if object.images.is_empty() {
      continue
    }
    let commands = @render.compile_object(object)
    assert_true(commands.any(command => command is @render.Translate(36, 36)))
    assert_true(commands.any(command => command is @render.Alpha(0.5)))
    assert_true(
      commands.any(command => {
        command is @render.ImageSub(_, 0, 0.5, 3, 3.5, 31.5, 9, 40.5, 54)
      }),
    )
    found = true
  }
  assert_true(found)
}

///|
test "XLSX ChartEx empty crop retains the figure and image reference without drawing pixels" {
  let bytes = fixture_workbook(
    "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",
  )
  let result = convert_plain_no_fonts(bytes)
  assert_true(result.warnings.is_empty())
  let doc = @core.open_single(result.bdf)
  let images = doc.manifest.parts.filter(part => part.kind == "img")
  assert_eq(images.map(part => part.hash), ["78957d5f5b355504e7080d469fe1bf10"])
  let view = doc.manifest.views[0]
  let runs = @core.decode_text_index(doc.part(view.text_index.unwrap()))
  assert_true(runs.any(run => run.text == "A"))
  assert_true(runs.all(run => run.text != "ChartEx preview"))
  assert_false(doc.manifest.tables.any(table => table.id.has_prefix("chart-")))
  let figure = "a137fdd3f96cdcf4197f67a751f8ef03"
  let object = @core.decode_object(doc.part(figure))
  assert_eq(object.images, [images[0].hash])
  let commands = @render.compile_object(object)
  assert_true(commands[0] is @render.Mark(10, "ChartEx preview"))
  assert_true(commands.any(command => command is @render.Alpha(0.5)))
  assert_true(commands[commands.length() - 1] is @render.Mark(11, ""))
  assert_false(
    commands.any(command => {
      command is @render.Image(_, _, _, _, _) ||
      command is @render.ImageSub(_, _, _, _, _, _, _, _, _)
    }),
  )
  let tile = @core.decode_object(doc.part(view.tiles[0].object))
  assert_true(
    @render.compile_object(tile).any(command => {
      command is @render.UseAt(hash, 36, 36) && hash == figure
    }),
  )
}

///|
test "XLSX embedded chart with dTable still draws the native chart and stores its data" {
  let bytes = fixture_workbook(
    "UEsDBBQAAAAIADyWc10rDTHOkAAAAO4AAAATAAAAW0NvbnRlbnRfVHlwZXNdLnhtbH2PQQ6CQAxFr0Jma6DEhQsDbNQbeIFmLMzEYaah1eDtHZCVMS7b/1//b3N9MUkxjyFKa5wqHwHEOhpRqsQUs9KnaUTN4zQAo73jQLCv6wPYFJWilrrcMF1zph4fQYvLnNfiU2xNxk1x+viWqNYgc/AWNcuwqPCTmyjIH/AZb1/tyq1ZlcnVI86z7LYEWN/s3lBLAwQUAAAACAA8lnNd/luGcooAAADwAAAACwAAAF9yZWxzLy5yZWxzjc8xDsIwDAXQq1Q+QF0YGFDaiaUr4gImddqqTRw5QZTbk7EgBkbrf70vmyuvlGcJaZpjqja/htTClHM8IyY7sadUS+RQEifqKZdTR4xkFxoZj01zQt0b0Jm9WfVDC9oPB6hur8j/2OLcbPki9uE55B8TX40ik46cW9hWfIoud5GlLihgZ/Djwe4NUEsDBBQAAAAIADyWc122VKrPjgAAAPEAAAAaAAAAeGwvX3JlbHMvd29ya2Jvb2sueG1sLnJlbHONzz0OwjAMBeCrVDlA3TIwoCYTS1fEBaLUbaI2P7KNgNsTMaAiMTBZfpa+Jw8X3KyEnNiHws0jbom18iLlBMDOY7Tc5oKpXuZM0UpdaYFi3WoXhEPXHYH2hjLD3mzGSSsap14112fBf+w8z8HhObtbxCQ/KuCeaWWPKBW1tKBo9YkY3qNvq6rADPD1oXkBUEsDBBQAAAAIADyWc13ZnySHtgEAAD4GAAAUAAAAeGwvY2hhcnRzL2NoYXJ0MS54bWztVcFO4zAQ/ZVuxHmnaRcOUYnUBomV9rAIEHc3mTaRHDsaO6Xw9XhiN0kpqAhpb3uZTGaeZ96LnpxFnuSlIPvQiBwn+1oqk+TXUWltkwCYvMRamJ+6QeV6G021sO6VtlCQeK7UtpYwm06voBsShQHiGwNqUakoXQQ6nNjKSuySPUeq8jJdiGSti5c7Ak4bDsTBpve4Q9XiAviFI3XRQeBwFvwoGI1upLZLQsH5WlB22O3ym4omOyGvo1zLCLi4Jd02jnIoy9ZYJCx80yDxoyr2vj31ZU0F0lHFq9mlD0gVmknMfHY9OadfdAyMpXvccLZJO1o/LpYXceLCnLGbgMmE+8KdEpvpVlm/au5XNXbi+PBmv3I57GrsGBAHwOozwCwAsmMAjDnAQBp6GY4OP1Rbv1ezYjWrkRqH6dV4o2S6wPQWFZKQHWyoflHx7JziX+cUz08UDzxhEAZBKvROeG+I+MQQ8YeGmP03xD80RHxO8fyc4svvGQKOL5jiUaz9FWRK/fxb0+vq1BncekKyn7T+tlZWCk/qf/DFjIowbIPjG0/iFlUxZHc6nFuHcwcA9NcyjP8X6RtQSwMEFAAAAAgAPJZzXVqhnvCKAAAA7AAAACMAAAB4bC9kcmF3aW5ncy9fcmVscy9kcmF3aW5nMS54bWwucmVsc43PTQrCMBAF4KuUHCDTunAhTVZuuhUvMKSTH2x+SEbQ2xvQRQUXLt88+IY3X2hDDjk1H0obHnFLTQnPXE4AzXiK2GQulHpjc43IPVYHBc0NHcFhHI9Q94bQ894cllWJuqyTGK7PQv/Y2dpg6JzNPVLiHy/AeKzcQayOWAkp35dPMckOCtAzfI3TL1BLAwQUAAAACAA8lnNdoGjiJCwBAAAeAwAAGAAAAHhsL2RyYXdpbmdzL2RyYXdpbmcxLnhtbJ1TbWrDMAy9ivEB5q5r0hGawiBs7M8o7ASa4tSG2A6y06a3n9MkW7pRNvpPH0/PepK86UrKjr4g1pna+iy6OVchNJkQHpU04O9cI23MVo4MhOjSXpQER233phbLxSIVviEJpVdShmLI8JEPbmAzoO1U/69uXFVplIXD1kgbBhKSNQTtrFe68Xy76XXCh3d1G+STReVoiDXOsy7nq2Qdyzg7fZliyMsuMIyAZPWYrnoERshDmqzTb8yeoFEanwmMHCL28DKL7ca38O2wI6bLnC85szGR8/eTDUoGjRNXxFyWxri4TtlVZLYbyOIIrsqAP0WIOdWoZmYWEIC1pG/YJSqgEMeP2dkat4o3MzHK+vnRa3l/bvyix7k/ivq9Gqx1PJIePgn/eRZi+hPbT1BLAwQUAAAACAA8lnNdOCmE05EAAADjAAAADwAAAHhsL3dvcmtib29rLnhtbI2PQQ6CQAxFrzLpASy4cEGAjW48RoXiTGCmk3aMHl8CsnfV/v/T99P2LTo/RGb3iUuyDnwpuUG0wXMkO0nmtCaTaKSySn2iZWUazTOXuOC5qi4YKSTYCY3+w5BpCgPfZHhFTmWHKC9UgiTzIRv07dZgv+kSRe7g6kkLuM26jx3U4LQJ66L3sQbsWzyu8His/wJQSwMEFAAAAAgAPJZzXeG7CyyMAAAA8gAAACMAAAB4bC93b3Jrc2hlZXRzL19yZWxzL3NoZWV0MS54bWwucmVsc43PPQ7CMAwF4KtEOUDcMjCgNhNLV9QLWImbRjQ/SoyA25MFVCQGxucnfdYbLrQh+xTr6nMVj7DFOsqVOZ8AqlkpYFUpU2zNkkpAbrE4yGiu6AgOXXeEsjekHvammOwoy2R7KeZnpn/stCze0DmZW6DIP16ALXj30TUSiyMepVLv26fsVWMl6AG+JuoXUEsDBBQAAAAIADyWc13NIYom2QAAANABAAAYAAAAeGwvd29ya3NoZWV0cy9zaGVldDEueG1sjdHBasMwDAbgVwl+gKlxRg/BMbTrZec9gXGUxiy2g6w1e/w6SQllpLCb9Vv6BLaaIn2nHpGLXz+E1IieeawBku3Rm/QWRwz5povkDeeSrpBGQtMuQ34AeTgcwRsXxCrU9B8jdp2zeIn2x2PgFSEcDLsYUu/GJLRaNlwMG60oTkV2y5za+XAqRcGNcGFwAb+Ycu6SVqxPClgrmAuwj+bzPHbTUsFtTSFzmyk3U74wz3umXMz3fbPazOqF+bFnVotZ/THh6R1aMpML14Jq1zaCPttSQO7YPlHfAVBLAQIUAxQAAAAIADyWc10rDTHOkAAAAO4AAAATAAAAAAAAAAAAAACAAQAAAABbQ29udGVudF9UeXBlc10ueG1sUEsBAhQDFAAAAAgAPJZzXf5bhnKKAAAA8AAAAAsAAAAAAAAAAAAAAIABwQAAAF9yZWxzLy5yZWxzUEsBAhQDFAAAAAgAPJZzXbZUqs+OAAAA8QAAABoAAAAAAAAAAAAAAIABdAEAAHhsL19yZWxzL3dvcmtib29rLnhtbC5yZWxzUEsBAhQDFAAAAAgAPJZzXdmfJIe2AQAAPgYAABQAAAAAAAAAAAAAAIABOgIAAHhsL2NoYXJ0cy9jaGFydDEueG1sUEsBAhQDFAAAAAgAPJZzXVqhnvCKAAAA7AAAACMAAAAAAAAAAAAAAIABIgQAAHhsL2RyYXdpbmdzL19yZWxzL2RyYXdpbmcxLnhtbC5yZWxzUEsBAhQDFAAAAAgAPJZzXaBo4iQsAQAAHgMAABgAAAAAAAAAAAAAAIAB7QQAAHhsL2RyYXdpbmdzL2RyYXdpbmcxLnhtbFBLAQIUAxQAAAAIADyWc104KYTTkQAAAOMAAAAPAAAAAAAAAAAAAACAAU8GAAB4bC93b3JrYm9vay54bWxQSwECFAMUAAAACAA8lnNd4bsLLIwAAADyAAAAIwAAAAAAAAAAAAAAgAENBwAAeGwvd29ya3NoZWV0cy9fcmVscy9zaGVldDEueG1sLnJlbHNQSwECFAMUAAAACAA8lnNdzSGKJtkAAADQAQAAGAAAAAAAAAAAAAAAgAHaBwAAeGwvd29ya3NoZWV0cy9zaGVldDEueG1sUEsFBgAAAAAJAAkAbwIAAOkIAAAAAA==",
  )
  let doc = @core.open_single(convert_plain_no_fonts(bytes).bdf)
  assert_true(doc.manifest.tables.any(table => table.id == "chart-1"))
  assert_false(doc.manifest.parts.any(part => part.kind == "img"))
  let runs = @core.decode_text_index(
    doc.part(doc.manifest.views[0].text_index.unwrap()),
  )
  assert_true(runs.any(run => run.text == "Revenue"))
}


///|
test "XLSX ChartEx tiles a sheet preview and preserves the print image" {
  let bytes = fixture_workbook(
    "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",
  )
  for mode in ["", "sheet", "print", "both"] {
    let result = convert_plain_no_fonts(bytes, views=mode)
    assert_true(result.warnings.is_empty())
    let doc = @core.open_single(result.bdf)
    let images = doc.manifest.parts.filter(part => part.kind == "img")
    assert_eq(images.map(part => part.hash), ["78957d5f5b355504e7080d469fe1bf10"])
    let mut found = false
    for part in doc.manifest.parts {
      if part.kind != "obj" {
        continue
      }
      let object = @core.decode_object(doc.part(part.hash))
      if object.images.is_empty() {
        continue
      }
      let commands = @render.compile_object(object)
      let paints = @core.decode_object_resources(doc.part(part.hash)).paints
      if mode == "print" || mode == "both" {
        assert_true(commands.any(cmd => cmd is @render.Image(_, 0, 0, 72, 72)))
        assert_true(paints.is_empty())
      } else {
        assert_true(paints is [@core.Pattern(0, 0, [0.75, 0, 0, 0.75, 0, 0])])
        assert_true(commands.any(cmd => cmd is @render.FillPaint(0)))
        assert_true(commands.any(cmd => cmd is @render.FillRect(-1, -1, 74, 74)))
        assert_false(commands.any(cmd => cmd is @render.Image(_, _, _, _, _)))
      }
      assert_true(commands.any(cmd => cmd is @render.Alpha(0.5)))
      found = true
    }
    assert_true(found)
  }
}


///|
test "ChartEx tile offsets accept strict units and bound resolved points" {
  for (raw, expected) in [
    ("25400", 2.0), ("2pt", 2.0), ("-3pt", -3.0), ("1in", 72.0),
    ("2.54cm", 72.0), ("25.4mm", 72.0), ("1pc", 12.0), ("-1pi", -12.0),
    ("12700000000000000", 1000000000000.0),
  ] {
    assert_eq(xlsx_chart_preview_offset(raw).unwrap(), expected)
  }
  for raw in ["", "bad", "1ex", "NaN", "1e500", "9223372036854775808", "1e12in"] {
    assert_true(xlsx_chart_preview_offset(raw) is None)
  }
}

///|
test "shared XLSX pie explosion attributes may not hide a qualified duplicate" {
  let book = shared_chart_fixture_book()
  for (fragment, legacy, shared) in [
    ("val=\"0\"", "0", "0"),
    ("val=\"25\" q:val=\"0\"", "25", ""),
    ("q:val=\"25\" val=\"0\"", "25", ""),
    ("q:val=\"0\"", "0", ""),
    ("val=\"0\" q:other=\"1\"", "0", ""),
  ] {
    let node = xlsx_draw_parse("<explosion xmlns=\"http://schemas.openxmlformats.org/drawingml/2006/chart\" xmlns:q=\"urn:audit\" " + fragment + "/>")
    assert_eq(xlsx_draw_attr(node, "val"), legacy)
    assert_eq(book.xlsx_shared_chart_node(node).attr("val"), shared)
  }

  let xml =
    "<chartSpace xmlns=\"http://schemas.openxmlformats.org/drawingml/2006/chart\" xmlns:q=\"urn:audit\"><firstSliceAng val=\"450\" q:val=\"0\"/><explosion val=\"0\"/></chartSpace>"
  let root = book.xlsx_shared_chart_node(xlsx_draw_parse(xml))
  assert_eq(root.child("explosion").unwrap().attr("val"), "")
}

///|
test "shared XLSX embedded bars recover only unrenderable data-label sizes" {
  let book = shared_chart_fixture_book()
  let options = xlsx_shared_chart_options(Map([]), "", None, None)
  for (input_size, expected, expected_clips) in [
    ("0", 10.0F, 2),
    ("-100", 10.0F, 2),
    ("1e-43", 10.0F, 2),
    ("0.0001", 10.0F, 2),
    ("0.00010000001", Float::from_double(0.00010000001 / 100.0), 0),
    ("400000", 4000.0F, 0),
    ("1200", 12.0F, 0),
  ] {
    let root = xlsx_draw_parse(
      "<chartSpace><chart><plotArea><barChart><dLbls><showVal val='1'/><txPr><p><pPr><defRPr sz='" +
      input_size +
      "'/></pPr></p></txPr></dLbls><ser><cat><strRef><f>Data!A1:A2</f></strRef></cat><val><numRef><f>Data!B1:B2</f></numRef></val></ser></barChart></plotArea></chart></chartSpace>",
    )
    let chart = @drawingml.parse_chart(book.xlsx_shared_chart_node(root)).unwrap()
    let writer = @core.DocumentWriter::new()
    let object = xlsx_render_shared_chart_object(
      chart, 340.0, 198.0, writer, "chart-1", "sheet1", options,
      embedded=true, restore_label_size=true,
    )
    let resources = @core.decode_object_resources(object.encode())
    let mut size = 0.0F
    let actual = []
    let mut clips = 0
    for command in @render.compile_object(resources.object) {
      match command {
        Font(_, next) => size = Float::from_double(next)
        ClipRect(0.0, 0.0, 340.0, 198.0) => clips += 1
        FillText("12" | "23", _, _, _) => actual.push(size)
        _ => ()
      }
    }
    assert_eq(actual, [expected, expected])
    assert_eq(clips, expected_clips)
    assert_eq(writer.tables.length(), 1)
  }
}

///|
test "shared XLSX chart restores a zero-size label only when the whole line fits" {
  let options = xlsx_shared_chart_options(Map([]), "", None, None)
  let style : @drawingml.ChartTextStyle = {
    family: "Calibri", size: 10.0, spacing: 0.0, weight: 400, italic: false,
    color: 0x000000ff,
  }
  assert_true(xlsx_chart_label_fits_frame(
    style, "東京, 2", 70.0, 30.0, "c", "b", 100.0, 50.0, options,
  ))
  assert_false(xlsx_chart_label_fits_frame(
    style, "東京, 2", 70.0, 9.0, "c", "b", 100.0, 50.0, options,
  ))
  assert_false(xlsx_chart_label_fits_frame(
    style, "東京, 2", 10.0, 30.0, "c", "b", 100.0, 50.0, options,
  ))
  assert_false(xlsx_chart_label_fits_frame(
    style, "東京, 2", 95.0, 30.0, "c", "b", 100.0, 50.0, options,
  ))
}

///|
test "XLSX chart tick and bar properties use qualified XML names" {
  let book = shared_chart_fixture_book()
  for uri in [
    "http://schemas.openxmlformats.org/drawingml/2006/chart",
    "http://purl.oclc.org/ooxml/drawingml/chart",
  ] {
    for (attrs, bar) in [
      ("val='col' q:val='bar'", Some("col")),
      ("q:val='bar' val='col'", Some("col")),
      ("c:val='bar'", None),
      ("q:val='bar'", None),
      ("val='bar'", Some("bar")),
    ] {
      let xml =
        "<chartSpace xmlns='" + uri + "' xmlns:c='" + uri +
        "' xmlns:q='urn:foreign'><catAx><q:tickLblPos val='none'/>" +
        "<c:tickLblPos val='nextTo' q:val='none'/></catAx>" +
        "<dateAx><c:tickLblPos q:val='none' val='nextTo'/></dateAx>" +
        "<valAx><tickLblPos c:val='none'/></valAx>" +
        "<barChart><q:barDir val='bar'/><barDir " + attrs +
        "/><q:barDir val='bar'/></barChart>" +
        "<bar3DChart><q:barDir val='bar'/></bar3DChart></chartSpace>"
      let chart = book.xlsx_shared_chart_node(xlsx_draw_parse(xml))
      assert_eq(
        chart.child("catAx").unwrap().children_named("tickLblPos").length(),
        1,
      )
      for axis in ["catAx", "dateAx"] {
        let tick = chart.child(axis).unwrap().child("tickLblPos").unwrap()
        assert_eq(tick.attrs.get("val"), Some("nextTo"))
      }
      let tick = chart.child("valAx").unwrap().child("tickLblPos").unwrap()
      assert_eq(tick.attrs.get("val"), None)
      let directions = chart.child("barChart").unwrap().children_named("barDir")
      assert_eq(directions.length(), 1)
      assert_eq(directions[0].attrs.get("val"), bar)
      assert_true(chart.child("bar3DChart").unwrap().child("barDir") is None)
    }
  }
}
