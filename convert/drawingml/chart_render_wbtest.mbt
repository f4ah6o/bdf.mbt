///|
fn cr_test_node(
  name : String,
  value : String,
  children : Array[ChartNode],
) -> ChartNode {
  {
    name,
    attrs: if value == "" {
      Map([])
    } else {
      Map([("val", value)])
    },
    text: "",
    children,
  }
}

///|
fn cr_test_model(
  kind : String,
  horizontal : Bool,
  grouping : String,
) -> ChartModel {
  let empty = cr_test_node("", "", [])
  let series : ChartSeries = {
    idx: 0,
    name: "Sales",
    cats: ["A", "B"],
    vals: [-2, 4],
    xs: [],
    sp_pr: None,
    d_pts: Map([]),
    marker: None,
    d_lbls: None,
    format: "",
  }
  let plot : ChartPlot = {
    kind,
    horizontal,
    grouping,
    vary: false,
    series: [series],
    gap: 150,
    overlap: if grouping == "stacked" {
      100
    } else {
      0
    },
    hole: 0,
    first_ang: 0,
    d_lbls: None,
    markers: kind == "line",
    node: empty,
  }
  let val_axis = cr_test_node("valAx", "", [
    cr_test_node("majorGridlines", "", []),
  ])
  let pa = cr_test_node("plotArea", "", [
    val_axis,
    cr_test_node("catAx", "", []),
  ])
  let chart = cr_test_node("chart", "", [
    cr_test_node("autoTitleDeleted", "1", []),
    pa,
  ])
  {
    root: cr_test_node("chartSpace", "", [chart]),
    chart,
    plot_area: pa,
    plots: [plot],
    base: None,
    warnings: [],
  }
}

///|
fn cr_test_options(
  labels : Array[(String, Double, Double, String, String)],
) -> ChartRenderOptions {
  {
    theme: Map([]),
    default_family: "Arial",
    measure: (style, text) => text_width(text, style.size),
    ascent: _ => 0.8,
    descent: _ => 0.2,
    label: (_obj, _style, text, x, y, ha, va) => {
      labels.push((text, x, y, ha, va))
    },
    title_vertical_metrics: (_, _) => (0.8, 0.2),
    title_runs: (_, _, _) => [],
    figure: false,
    draw_axis_titles: false,
    axis_title_embedded: false,
    table_id: "chart-1",
  }
}

///|
test "shared chart bar line pie emit native BDF paths and labels" {
  for kind in ["bar", "line", "pie"] {
    let model = cr_test_model(kind, false, "clustered")
    let labels = []
    let obj = @core.ObjectBuilder::new()
    render_chart(model, obj, 10, 20, 300, 200, cr_test_options(labels))
    let decoded = @core.decode_object_with_paths(obj.encode())
    assert_true(decoded.paths.length() > 0)
    if kind != "pie" {
      assert_true(labels.any(label => label.0 == "A"))
      assert_true(labels.any(label => label.0 == "B"))
      assert_true(labels.any(label => label.0 == "0"))
    }
    for entry in decoded.paths {
      if entry is @core.Inline(path) {
        for number in path.coordinates {
          assert_false(number.is_nan() || number.is_inf())
        }
      }
    }
  }
}

///|
test "area and doughnut emit closed area and opposed ring paths" {
  let area = cr_test_model("area", false, "clustered")
  let doughnut = cr_test_model("doughnut", false, "clustered")
  let doughnut = { ..doughnut, plots: [{ ..doughnut.plots[0], hole: 0.65, }], }
  for (model, verbs) in [
    (area, b"\x00\x01\x01\x01\x04"),
    (doughnut, b"\x06\x06\x04"),
  ] {
    let obj = @core.ObjectBuilder::new()
    render_chart(model, obj, 0, 0, 300, 200, cr_test_options([]))
    let paths = @core.decode_object_with_paths(obj.encode()).paths
    let candidates = paths.filter(entry => {
      entry is @core.Inline(path) && path.verbs == verbs
    })
    guard candidates.get(0) is Some(@core.Inline(path)) else {
      fail("expected an area or doughnut fill path")
    }
    let points = path.coordinates
    if model.plots[0].kind == "doughnut" {
      assert_eq(points[7], 0)
      assert_eq(points[15], 1)
      assert_true(points[10] > 0 && points[10] < points[2])
      assert_eq(points[5], points[14])
      assert_eq(points[6], points[13])
    } else {
      assert_eq(points[5], points[7])
      assert_eq(points[0], points[6])
      assert_eq(points[2], points[4])
    }
  }
}

///|
test "area axes do not render a later doughnut plot as lines" {
  let area = cr_test_model("area", false, "clustered")
  let pie_labels = cr_test_node("dLbls", "", [cr_test_node("showVal", "1", [])])
  let doughnut = {
    ..cr_test_model("doughnut", false, "clustered").plots[0],
    d_lbls: Some(pie_labels),
  }
  let combined = { ..area, plots: [area.plots[0], doughnut], }
  let area_obj = @core.ObjectBuilder::new()
  let combined_obj = @core.ObjectBuilder::new()
  let area_labels = []
  let combined_labels = []
  render_chart(area, area_obj, 0, 0, 300, 200, cr_test_options(area_labels))
  render_chart(combined, combined_obj, 0, 0, 300, 200, cr_test_options(combined_labels))
  assert_eq(combined_obj.encode(), area_obj.encode())
  assert_eq(combined_labels, area_labels)
}

///|
test "shared chart nice axis finite and malformed custom units bounded" {
  let axis = cr_axis(-2, 4, None, 10)
  assert_eq(axis.lo, -3)
  assert_eq(axis.hi, 5)
  assert_eq(axis.step, 1)
  assert_eq(axis.ticks().length(), 9)
  let node = cr_test_node("valAx", "", [
    cr_test_node("majorUnit", "0.00000001", []),
  ])
  let bounded = cr_axis(0, 100, Some(node), 6)
  assert_true(bounded.ticks().length() <= 11)
  let reverse = cr_test_node("valAx", "", [
    cr_test_node("scaling", "", [
      cr_test_node("min", "0", []),
      cr_test_node("max", "10", []),
      cr_test_node("orientation", "maxMin", []),
    ]),
  ])
  assert_eq(cr_axis(1, 9, Some(reverse), 5).pos(0), 1)
}

///|
test "shared chart negative bars and horizontal categories retain positive rectangles" {
  for horizontal in [false, true] {
    let obj = @core.ObjectBuilder::new()
    let labels = []
    render_chart(
      cr_test_model("bar", horizontal, "stacked"),
      obj,
      0,
      0,
      300,
      200,
      cr_test_options(labels),
    )
    let decoded = @core.decode_object_with_paths(obj.encode())
    let mut bars = 0
    for entry in decoded.paths {
      if entry is @core.Inline(path) && path.verbs == b"\x05" {
        assert_true(path.coordinates[2] > 0)
        assert_true(path.coordinates[3] > 0)
        bars += 1
      }
    }
    assert_eq(bars, 2)
    let a = labels.filter(label => label.0 == "A")[0]
    let b = labels.filter(label => label.0 == "B")[0]
    if horizontal {
      assert_true(a.2 > b.2)
    } else {
      assert_true(a.1 < b.1)
    }
  }
}

///|
test "shared chart labels use bounded numeric formats and explicit style" {
  assert_eq(chart_render_number(0.25, "0%"), "25%")
  assert_eq(chart_render_number(-1234.5, "$#,##0.00"), "$-1,234.50")
  assert_eq(chart_render_number(2, "0.00"), "2.00")
  assert_eq(chart_render_number(0, "General"), "0")
  let model = cr_test_model("line", false, "standard")
  let renderer = {
    model,
    obj: @core.ObjectBuilder::new(),
    opt: cr_test_options([]),
    w: 300,
    h: 200,
    validate_only: false,
    adapt_data_label: None,
  }
  assert_eq(renderer.auto_color(0), 0x4472c4ffU)
  assert_eq(renderer.auto_color(6), cr_lum(0x4472c4ffU, 0.6, 0))
  let none = cr_test_node("spPr", "", [cr_test_node("noFill", "", [])])
  assert_eq(renderer.fill(Some(none), Some(0xff0000ffU)), None)
}

///|
test "shared chart rejects invalid ranges and nonfinite output before BDF serialization" {
  let base = cr_test_model("bar", false, "clustered")
  for pair in [("10", "5"), ("10", "10"), ("0", "1e-320")] {
    let axis = cr_test_node("valAx", "", [
      cr_test_node("scaling", "", [
        cr_test_node("min", pair.0, []),
        cr_test_node("max", pair.1, []),
      ]),
    ])
    let pa = cr_test_node("plotArea", "", [axis])
    let model : ChartModel = { ..base, plot_area: pa, }
    let rejected = try {
      render_chart(
        model,
        @core.ObjectBuilder::new(),
        0,
        0,
        300,
        200,
        cr_test_options([]),
      )
      false
    } catch {
      DrawingmlInvalid(_) => true
      _ => false
    }
    assert_true(rejected)
  }
  let path = CrPath::new()
  path.move_to(0.0 / 0.0, 0)
  let rejected = try {
    ignore(path.add(@core.ObjectBuilder::new()))
    false
  } catch {
    DrawingmlInvalid(_) => true
    _ => false
  }
  assert_true(rejected)
}

///|
test "shared chart rich title uses upstream insets and needs room for the plot" {
  let base = cr_test_model("bar", false, "clustered")
  let text : ChartNode = {
    name: "t",
    attrs: Map([]),
    text: "Units",
    children: [],
  }
  let rich = cr_test_node("rich", "", [
    cr_test_node("bodyPr", "", []),
    cr_test_node("p", "", [
      cr_test_node("pPr", "", [cr_test_node("defRPr", "", [])]),
      cr_test_node("r", "", [text]),
    ]),
  ])
  let title = cr_test_node("title", "", [cr_test_node("tx", "", [rich])])
  let chart = cr_test_node("chart", "", [title, base.plot_area])
  let model : ChartModel = {
    ..base,
    chart,
    root: cr_test_node("chartSpace", "", [chart]),
  }
  let options = cr_test_options([])
  let renderer : ChartRenderer = {
    model,
    obj: @core.ObjectBuilder::new(),
    opt: options,
    w: 300,
    h: 200,
    validate_only: false,
    adapt_data_label: None,
  }
  let (lines, height) = renderer.rich_title_lines(rich)
  assert_eq(lines.length(), 1)
  assert_true((lines[0].baseline + 7 - 20.2).abs() < 0.000001)
  assert_true((height - 19.2).abs() < 0.000001)
  assert_true(chart_fits(model, 300, options, height=200))
  assert_false(chart_fits(model, 20, options, height=35))
  assert_false(chart_fits(model, 10, options, height=200))
}

///|
test "chart title preflight rejects overflows with automatic and manual plots" {
  let base = cr_test_model("bar", false, "clustered")
  let options : ChartRenderOptions = {
    ..cr_test_options([]),
    measure: (_, text) => 10.0 * text.length().to_double(),
  }
  fn model(texts : Array[String], wrap : String, manual : Bool) -> ChartModel {
    let body : ChartNode = {
      ..cr_test_node("bodyPr", "", []),
      attrs: Map([("wrap", wrap)]),
    }
    let paragraphs = texts.map(text => {
      let t : ChartNode = { ..cr_test_node("t", "", []), text, }
      cr_test_node("p", "", [cr_test_node("r", "", [t])])
    })
    let rich = cr_test_node("rich", "", [body, ..paragraphs])
    let title = cr_test_node("title", "", [cr_test_node("tx", "", [rich])])
    let plot_area = if manual {
      let layout = cr_test_node("layout", "", [
        cr_test_node("manualLayout", "", [cr_test_node("w", "0.8", [])]),
      ])
      { ..base.plot_area, children: [layout, ..base.plot_area.children], }
    } else {
      base.plot_area
    }
    { ..base, chart: cr_test_node("chart", "", [title, plot_area]), plot_area, }
  }
  for manual in [false, true] {
    let exact = model(["1234"], "none", manual)
    assert_true(chart_fits(exact, 68, options, height=200))
    assert_false(chart_fits(exact, 67.99, options, height=200))
    let long = "Unit revenue by period Unit revenue by period Unit revenue by period"
    assert_false(
      chart_fits(model(["Q1", long], "none", manual), 432, options, height=288),
    )
    assert_true(
      chart_fits(
        model(["Q1", long], "square", manual),
        432,
        options,
        height=288,
      ),
    )
    assert_false(
      chart_fits(
        model(Array::make(50, "Units"), "square", manual),
        432,
        options,
        height=288,
      ),
    )
  }
  let exact_manual = model(["1234"], "none", true)
  assert_true(chart_fits(exact_manual, 68, options, height=26.2))
  assert_false(chart_fits(exact_manual, 68, options, height=26.19))
}

///|
test "shared chart sparse line properties do not invent black bar borders" {
  let model = cr_test_model("bar", false, "clustered")
  let renderer = {
    model,
    obj: @core.ObjectBuilder::new(),
    opt: cr_test_options([]),
    w: 300,
    h: 200,
    validate_only: false,
    adapt_data_label: None,
  }
  let sparse = cr_test_node("ln", "", [cr_test_node("prstDash", "dash", [])])
  let sp = cr_test_node("spPr", "", [sparse])
  let series : ChartSeries = { ..model.plots[0].series[0], sp_pr: Some(sp), }
  assert_true(renderer.series_line(model.plots[0], series, -1) is None)
  let line_plot : ChartPlot = { ..model.plots[0], kind: "line", }
  let line = renderer.series_line(line_plot, series, -1).unwrap()
  assert_eq(line.width, 2.25)
  assert_eq(line.color, renderer.auto_color(0))
  assert_eq(line.dash.length(), 0)
}

///|
test "shared chart XLSX axis titles are opt-in and preserve embedded versus chart-sheet positions" {
  let base = cr_test_model("bar", false, "clustered")
  fn title(text : String) -> ChartNode {
    { name: "title", attrs: Map([]), text, children: [], }
  }
  let pa = cr_test_node("plotArea", "", [
    cr_test_node("valAx", "", [title("Units axis")]),
    cr_test_node("catAx", "", [title("Category axis")]),
  ])
  let model : ChartModel = { ..base, plot_area: pa, }
  let baseline_labels = []
  render_chart(
    model,
    @core.ObjectBuilder::new(),
    0,
    0,
    300,
    200,
    cr_test_options(baseline_labels),
  )
  assert_false(
    baseline_labels.any(t => t.0 == "Units axis" || t.0 == "Category axis"),
  )
  for embedded in [false, true] {
    let labels = []
    let options : ChartRenderOptions = {
      ..cr_test_options(labels),
      draw_axis_titles: true,
      axis_title_embedded: embedded,
    }
    render_chart(model, @core.ObjectBuilder::new(), 0, 0, 300, 200, options)
    let value = labels.filter(t => t.0 == "Units axis")[0]
    let category = labels.filter(t => t.0 == "Category axis")[0]
    if embedded {
      assert_eq(value.1, 0)
      assert_eq(value.2, 0)
      assert_eq(value.3, "c")
    } else {
      assert_eq(value.1, 4)
      assert_eq(value.2, 95)
      assert_eq(value.3, "l")
    }
    assert_eq(value.4, "baseline")
    assert_eq(category.1, 110)
    assert_eq(category.2, 194)
    assert_eq(category.3, "c")
    assert_eq(category.4, "baseline")
  }
}

///|
test "rich title preflight uses the same legend, axes and manual plot layout as drawing" {
  let base = cr_test_model("bar", false, "clustered")
  let p = cr_test_node("p", "", [
    cr_test_node("r", "", [
      { ..cr_test_node("rPr", "", []), attrs: Map([("b", "0")]), },
      { ..cr_test_node("t", "", []), text: "Q1", },
    ]),
  ])
  let rich = cr_test_node("rich", "", [p, p, p])
  let title = cr_test_node("title", "", [cr_test_node("tx", "", [rich])])
  fn check(
    legend_pos : String,
    width : Double,
    height : Double,
    overlay : Bool,
    axis : String,
    manual : Bool,
    expected : Bool,
  ) -> Unit raise {
    let legend = cr_test_node("legend", "", [
      cr_test_node("legendPos", legend_pos, []),
      cr_test_node("overlay", if overlay { "1" } else { "0" }, []),
    ])
    let nodes = base.plot_area.children.map(node => {
      if node.name == axis {
        {
          ..node,
          children: [..node.children, cr_test_node("tickLblPos", "none", [])],
        }
      } else {
        node
      }
    })
    if manual {
      nodes.push(
        cr_test_node("layout", "", [
          cr_test_node("manualLayout", "", [
            cr_test_node("w", "0.8", []),
            cr_test_node("h", "0.5", []),
          ]),
        ]),
      )
    }
    let area = { ..base.plot_area, children: nodes, }
    let model : ChartModel = {
      ..base,
      chart: cr_test_node("chart", "", [title, legend, area]),
      plot_area: area,
    }
    let labels = []
    let options = cr_test_options(labels)
    assert_eq(chart_fits(model, width, options, height~), expected)
    assert_true(labels.is_empty())
    let object = @core.ObjectBuilder::new()
    render_chart(model, object, 0, 0, width, height, options)
    let paths = @core.decode_object_with_paths(object.encode()).paths
    assert_eq(!paths.is_empty(), expected)
  }
  for pos in ["t", "b"] {
    check(pos, 432, 80, false, "", false, false)
    check(pos, 432, 80, true, "", false, true)
    check(pos, 432, 80, false, "catAx", false, true)
    check(pos, 432, 80, false, "", true, true)
  }
  for pos in ["l", "r", "tr"] {
    check(pos, 432, 80, false, "", false, true)
    check(pos, 70, 120, false, "", false, false)
    check(pos, 70, 120, true, "", false, true)
    check(pos, 70, 120, false, "valAx", false, true)
  }
}

///|
test "Han chart title keeps closing punctuation and wraps without adding a space" {
  let model = cr_test_model("bar", false, "clustered")
  let options : ChartRenderOptions = {
    ..cr_test_options([]),
    measure: (_, text) => 10.0 * text.length().to_double(),
  }
  let renderer : ChartRenderer = {
    model,
    opt: options,
    obj: @core.ObjectBuilder::new(),
    w: 68,
    h: 200,
    validate_only: false,
    adapt_data_label: None,
  }
  fn rich(text : String) -> ChartNode {
    cr_test_node("rich", "", [
      cr_test_node("p", "", [
        cr_test_node("r", "", [{ ..cr_test_node("t", "", []), text, }]),
      ]),
    ])
  }
  let han = rich("甲乙丙丁、戊己")
  assert_true(chart_supported_rich_title(han))
  let (lines, _) = renderer.rich_title_lines(han)
  let texts = lines.map(line => {
    let builder = StringBuilder()
    for item in line.chars {
      builder.write_char(item.char)
    }
    builder.to_string()
  })
  assert_eq(texts, ["甲乙丙", "丁、戊己"])
  assert_eq(lines[1].mark, Some(@core.MARK_WRAP))
  assert_false(chart_supported_rich_title(rich("売り上げ")))
  assert_false(chart_supported_rich_title(rich("매출")))
}

///|
test "shared chart accepts bounded bar gradients and keeps other gradient routes" {
  fn node(name : String, children : Array[ChartNode]) -> ChartNode {
    cr_test_node(name, "", children)
  }
  fn stop(position : String, color : String) -> ChartNode {
    {
      ..node("gs", [cr_test_node("srgbClr", color, [])]),
      attrs: Map([("pos", position)]),
    }
  }
  let stops = node("gsLst", [stop("0", "FF0000"), stop("100%", "0000FF")])
  let angle = { ..node("lin", []), attrs: Map([("ang", "2700000")]), }
  let gradient = node("gradFill", [stops, angle])
  fn chart(plot : String, fill : ChartNode, point_count : String) -> ChartNode {
    let cache = node("numLit", [cr_test_node("ptCount", point_count, [])])
    let series = node("ser", [node("spPr", [fill]), node("val", [cache])])
    node("chartSpace", [
      node("chart", [node("plotArea", [node(plot, [series])])]),
    ])
  }
  assert_true(parse_chart(chart("barChart", gradient, "1")) is Some(_))
  assert_true(parse_chart(chart("bar3DChart", gradient, "1")) is Some(_))
  assert_true(parse_chart(chart("lineChart", gradient, "1")) is None)
  assert_true(parse_chart(chart("barChart", gradient, "4097")) is None)
  assert_true(parse_chart(chart("areaChart", gradient, "4097")) is None)
  let office = {
    ..node("gradFill", [stops, angle, node("tileRect", [])]),
    attrs: Map([("rotWithShape", "0")]),
  }
  assert_true(parse_chart(chart("barChart", office, "1")) is Some(_))
  let default_angle = node("gradFill", [stops, node("lin", [])])
  assert_true(parse_chart(chart("barChart", default_angle, "1")) is Some(_))
  let default_geometry = node("gradFill", [stops, node("tileRect", [])])
  assert_true(parse_chart(chart("barChart", default_geometry, "1")) is Some(_))
  let text_tile = { ..node("tileRect", []), text: "unexpected", }
  let text_geometry = node("gradFill", [stops, angle, text_tile])
  // Fixed Go ignores text content on a tile rectangle.
  assert_true(parse_chart(chart("barChart", text_geometry, "1")) is Some(_))
  let nonempty_tile = { ..node("tileRect", []), attrs: Map([("l", "20%")]), }
  let invalid_tiles = node("gradFill", [stops, angle, nonempty_tile])
  assert_true(parse_chart(chart("barChart", invalid_tiles, "1")) is None)
  let invalid_angle = { ..angle, attrs: Map([("ang", "invalid")]), }
  let invalid_linear = node("gradFill", [stops, invalid_angle])
  assert_true(parse_chart(chart("barChart", invalid_linear, "1")) is None)
  let conflicting_geometry = node("gradFill", [stops, angle, node("path", [])])
  assert_true(parse_chart(chart("barChart", conflicting_geometry, "1")) is None)
  let radial = node("gradFill", [stops, node("path", [])])
  assert_true(parse_chart(chart("barChart", radial, "1")) is Some(_))
  let invalid_path = { ..node("path", []), attrs: Map([("path", "unknown")]), }
  assert_true(
    parse_chart(chart("barChart", node("gradFill", [stops, invalid_path]), "1"))
    is None,
  )
  let tied_stops = node("gsLst", [stop("0", "FF0000"), stop("0", "0000FF")])
  assert_true(
    parse_chart(chart("barChart", node("gradFill", [tied_stops, angle]), "1"))
    is Some(_),
  )
  let bad_stops = node("gsLst", [stop("0", "FF0000"), stop("101%", "0000FF")])
  assert_true(
    parse_chart(chart("barChart", node("gradFill", [bad_stops, angle]), "1"))
    is None,
  )
}

///|
test "shared chart admits only the supported bar series shadow forms" {
  fn node(name : String, children : Array[ChartNode]) -> ChartNode {
    cr_test_node(name, "", children)
  }
  fn chart(
    plot : String,
    series : Array[ChartNode],
    background : Array[ChartNode],
  ) -> ChartNode {
    let point = {
      ..node("pt", [{ ..node("v", []), text: "5", }]),
      attrs: Map([("idx", "0")]),
    }
    node(
      "chartSpace",
      [
        node("chart", [
          cr_test_node("autoTitleDeleted", "1", []),
          node("plotArea", [
            node(plot, [
              node(
                "ser",
                [
                  node("val", [
                    node("numLit", [cr_test_node("ptCount", "1", []), point]),
                  ]),
                  ..series,
                ],
              ),
            ]),
          ]),
        ]),
        ..background,
      ],
    )
  }
  let shadow = {
    ..node("outerShdw", [cr_test_node("srgbClr", "444444", [])]),
    attrs: Map([("blurRad", "38100"), ("dist", "38100"), ("dir", "5400000")]),
  }
  let container = {
    ..node("cont", [shadow]),
    attrs: Map([("name", "shadow"), ("type", "sib")]),
  }
  let dag = node("effectDag", [shadow])
  let nested = node("effectDag", [container])
  let list = node("effectLst", [shadow])
  for effect in [dag, nested, list] {
    assert_true(
      parse_chart(chart("barChart", [node("spPr", [effect])], [])) is Some(_),
    )
  }
  for
    invalid in [
      node("effectLst", [shadow, node("glow", [])]),
      node("effectLst", [container]),
      node("effectLst", [node("innerShdw", [])]),
      node("effectLst", [{ ..shadow, children: [node("schemeClr", [])], }]),
      node("effectDag", [node("glow", [])]),
      node("effectDag", [shadow, node("effect", [])]),
      { ..dag, attrs: Map([("ref", "shadow")]), },
      node("effectDag", [{ ..container, children: [container], }]),
      node("effectDag", [
        {
          ..shadow,
          attrs: Map([("blurRad", "NaN"), ("dist", "38100"), ("dir", "5400000")]),
        },
      ]),
      node("effectDag", [{ ..shadow, children: [node("schemeClr", [])], }]),
    ] {
    assert_true(
      parse_chart(chart("barChart", [node("spPr", [invalid])], [])) is None,
    )
  }
  assert_true(
    parse_chart(chart("barChart", [node("spPr", [dag, dag])], [])) is None,
  )
  assert_true(
    parse_chart(
      chart("barChart", [node("spPr", [dag, node("effectLst", [])])], []),
    )
    is None,
  )
  assert_true(
    parse_chart(chart("barChart", [node("dPt", [node("spPr", [dag])])], []))
    is None,
  )
  assert_true(parse_chart(chart("barChart", [], [node("spPr", [dag])])) is None)
  for plot in ["lineChart", "areaChart", "bar3DChart"] {
    assert_true(parse_chart(chart(plot, [node("spPr", [dag])], [])) is None)
  }
  for plot in ["lineChart", "areaChart", "bar3DChart"] {
    assert_true(parse_chart(chart(plot, [node("spPr", [list])], [])) is None)
  }
  assert_true(
    parse_chart(chart("barChart", [node("dPt", [node("spPr", [list])])], []))
    is None,
  )
  assert_true(
    parse_chart(chart("barChart", [], [node("spPr", [list])])) is None,
  )
  assert_true(
    parse_chart(chart("barChart", [node("spPr", [list, list])], [])) is None,
  )
  let list_model = parse_chart(chart("barChart", [node("spPr", [list])], [])).unwrap()
  assert_true(chart_fits(list_model, 432, cr_test_options([]), height=288))
  assert_false(chart_fits(list_model, 432, cr_test_options([]), height=10))
  let fill = node("solidFill", [cr_test_node("srgbClr", "444444", [])])
  for
    (width, fits) in [
      ("0", true),
      ("12699999999999", true),
      ("12700000000000", true),
      ("12700000000001", false),
      ("Inf", true),
      ("NaN", true),
    ] {
    let line = { ..node("ln", [fill]), attrs: Map([("w", width)]), }
    let outlines = [
      [node("spPr", [list, line])],
      [
        node("spPr", [list]),
        node("dPt", [cr_test_node("idx", "0", []), node("spPr", [line])]),
      ],
    ]
    for shapes in outlines {
      let model = parse_chart(chart("barChart", shapes, [])).unwrap()
      assert_eq(chart_fits(model, 432, cr_test_options([]), height=288), fits)
    }
  }
  for
    (limit, fits) in [
      ("100000000000000", true),
      ("100000000000001", false),
      ("Inf", true),
    ] {
    let miter = { ..node("miter", []), attrs: Map([("lim", limit)]), }
    let outline = node("ln", [fill, miter])
    let model = parse_chart(
      chart("barChart", [node("spPr", [list, outline])], []),
    ).unwrap()
    assert_eq(chart_fits(model, 432, cr_test_options([]), height=288), fits)
  }
  for (key, value, shown, fits) in [
    ("sz", "100000000000", true, true),
    ("sz", "100000000001", true, false),
    ("spc", "100000000000", true, true),
    ("spc", "100000000001", true, false),
    ("sz", "100000000001", false, true),
  ] {
    let properties = {
      ..node("defRPr", []),
      attrs: Map([(key, value)]),
    }
    let labels = node("dLbls", [
      cr_test_node("showVal", if shown { "1" } else { "0" }, []),
      node("txPr", [node("p", [node("pPr", [properties])])]),
    ])
    let model = parse_chart(
      chart("barChart", [node("spPr", [list]), labels], []),
    ).unwrap()
    assert_eq(chart_fits(model, 432, cr_test_options([]), height=288), fits)
  }
  assert_true(
    chart_fits(list_model, 432, cr_test_options([]), height=288, origin=(1.0e9, 0)),
  )
  assert_false(
    chart_fits(list_model, 432, cr_test_options([]), height=288, origin=(1.0e9 + 1, 0)),
  )
  let rendered_labels : Array[(String, Double, Double, String, String)] = []
  let validator : ChartRenderer = {
    model: list_model,
    obj: @core.ObjectBuilder::new(),
    opt: cr_test_options(rendered_labels),
    w: 432,
    h: 288,
    validate_only: true,
    adapt_data_label: None,
  }
  let style = validator.style(None, 10, false)
  validator.label(style, "visible", 1.0e9, -1.0e9, "c", "t")
  validator.label(style, "", 1.0e9 + 1, 0, "c", "t")
  let outside = Ok(validator.label(style, "visible", 1.0e9 + 1, 0, "c", "t")) catch {
    e => Err(e)
  }
  assert_true(outside is Err(_))
  assert_true(rendered_labels.is_empty())
  let radial : ChartGradient = {
    geometry: Radial(0, 0, 1, 1),
    stops: [{ offset: 0, color: 0, }, { offset: 1, color: 0, }],
  }
  validator.rect(None, None, 0, 0, 1.0e9, 0, gradient=Some(radial))
  let outside = Ok(
    validator.rect(None, None, 0, 0, 1.0e9, 1.0e9, gradient=Some(radial)),
  ) catch {
    e => Err(e)
  }
  assert_true(outside is Err(_))
  let list_without_fill = parse_chart(
    chart("barChart", [node("spPr", [list, node("noFill", [])])], []),
  ).unwrap()
  assert_false(
    chart_fits(list_without_fill, 432, cr_test_options([]), height=288),
  )
  let visible = parse_chart(chart("barChart", [node("spPr", [dag])], [])).unwrap()
  assert_true(chart_fits(visible, 432, cr_test_options([]), height=288))
  assert_false(chart_fits(visible, 432, cr_test_options([]), height=10))
  let plot = visible.plots[0]
  let series = plot.series[0]
  for horizontal in [false, true] {
    let plot = { ..plot, horizontal, series: [series, series], }
    for
      (gap, overlap, fits) in [
        (-250.0, 0.0, false),
        (-200.001, 0.0, false),
        (-200.0, 0.0, false),
        (-199.99999999, 0.0, false),
        (-199.9, 0.0, true),
        (0.0, 200.0, false),
        (0.0, 199.9, true),
        (0.0, 0.0, true),
        (0.0 / 0.0, 0.0, false),
        (0.0, 1.0 / 0.0, false),
      ] {
      let model = { ..visible, plots: [{ ..plot, gap, overlap, }], }
      assert_eq(chart_fits(model, 432, cr_test_options([]), height=288), fits)
    }
    let many = {
      ..plot,
      series: Array::make(32, series),
      overlap: 110.0,
      gap: 0.0,
    }
    let model = { ..visible, plots: [many], }
    assert_false(chart_fits(model, 432, cr_test_options([]), height=288))
    let stacked = { ..many, grouping: "stacked", gap: 0.0, }
    let model = { ..visible, plots: [stacked], }
    assert_true(chart_fits(model, 432, cr_test_options([]), height=288))
  }
  let no_fill = parse_chart(
    chart("barChart", [node("spPr", [dag, node("noFill", [])])], []),
  ).unwrap()
  assert_false(chart_fits(no_fill, 432, cr_test_options([]), height=288))
  let gradient = node("gradFill", [
    node("gsLst", [
      {
        ..node("gs", [cr_test_node("srgbClr", "444444", [])]),
        attrs: Map([("pos", "0")]),
      },
    ]),
    node("lin", []),
  ])
  assert_true(
    parse_chart(
      chart(
        "barChart",
        [node("spPr", [dag]), node("dPt", [node("spPr", [gradient])])],
        [],
      ),
    )
    is Some(_),
  )
  assert_true(
    parse_chart(
      chart("bar3DChart", [node("dPt", [node("spPr", [gradient])])], []),
    )
    is Some(_),
  )
}

///|
test "shared bar gradients resolve bounded HSL stops and retain alpha" {
  fn color(hue : String, sat : String, lum : String, alpha : String) -> ChartNode {
    {
      ..cr_test_node("hslClr", "", if alpha == "" {
        []
      } else {
        [cr_test_node("alpha", alpha, [])]
      }),
      attrs: Map([("hue", hue), ("sat", sat), ("lum", lum)]),
    }
  }
  fn stop(color : ChartNode) -> ChartNode {
    {
      ..cr_test_node("gs", "", [color]),
      attrs: Map([("pos", "50000")]),
    }
  }
  let red = stop(color("0", "100%", "50000", ""))
  let blue = stop(color("14400000", "100000", "50%", "50%"))
  let gray = stop(color("7200000", "0%", "50%", ""))
  assert_eq(chart_gradient_stop(red).unwrap().color, (0xff0000ffU).reinterpret_as_int())
  assert_eq(chart_gradient_stop(blue).unwrap().color, 0x0000ff80)
  assert_eq(chart_gradient_stop(gray).unwrap().color, (0x808080ffU).reinterpret_as_int())
  let wrap = stop(color("21599999", "75%", "62.5%", ""))
  assert_eq(chart_gradient_stop(wrap).unwrap().color, (0xe75858ffU).reinterpret_as_int())
  let gradient = cr_test_node("gradFill", "", [
    cr_test_node("gsLst", "", [red, blue]),
    cr_test_node("lin", "", []),
  ])
  assert_eq(
    chart_gradient(gradient).unwrap().stops.map(s => s.color),
    [chart_gradient_stop(red).unwrap().color, chart_gradient_stop(blue).unwrap().color],
  )
  for invalid in [
    color("-1", "10%", "50%", ""),
    color("21600000", "10%", "50%", ""),
    color("NaN", "10%", "50%", ""),
    color("Inf", "10%", "50%", ""),
    color("0", "-1%", "50%", ""),
    color("0", "110%", "50%", ""),
    color("0", "NaN", "50%", ""),
    color("0", "10%", "-1%", ""),
    color("0", "10%", "110%", ""),
    color("0", "10%", "Inf", ""),
    color("0", "10%", "50%", "110%"),
    color("0", "10%", "50%", "NaN"),
  ] {
    assert_true(chart_gradient_stop(stop(invalid)) is None)
  }
}

///|
test "shared bar gradient stops resolve system and bounded linear RGB" {
  fn stop(name : String, attrs : Map[String, String]) -> @core.ColorStop? {
    let color = { ..cr_test_node(name, "", []), attrs, }
    chart_gradient_stop({
      ..cr_test_node("gs", "", [color]),
      attrs: Map([("pos", "100000")]),
    })
  }
  assert_eq(
    stop("sysClr", Map([("val", "window"), ("lastClr", "1020A0")])).unwrap().color,
    0x1020a0ff,
  )
  assert_eq(stop("sysClr", Map([("val", "menu")])).unwrap().color, -1)
  assert_eq(stop("sysClr", Map([("val", "windowText")])).unwrap().color, 255)
  assert_eq(
    stop("scrgbClr", Map([("r", "0"), ("g", "50%"), ("b", "100000")])).unwrap().color,
    0x00bcffff,
  )
  assert_true(stop("sysClr", Map([("val", "window"), ("lastClr", "invalid")])) is None)
  assert_true(stop("scrgbClr", Map([("r", "-5%"), ("g", "0"), ("b", "0")])) is None)
  assert_true(stop("schemeClr", Map([("val", "accent1")])) is None)
}

///|
test "chart background gradients keep unsupported styles on the legacy routes" {
  fn node(name : String, children : Array[ChartNode]) -> ChartNode {
    cr_test_node(name, "", children)
  }
  fn gradient(color : ChartNode, count : Int32) -> ChartNode {
    let stop = { ..node("gs", [color]), attrs: Map([("pos", "50000")]), }
    node("gradFill", [node("gsLst", Array::make(count, stop)), node("lin", [])])
  }
  fn chart(styles : Array[ChartNode], plot_background : Bool, count : String) -> ChartNode {
    let cache = node("numLit", [
      cr_test_node("ptCount", count, []),
      { ..node("pt", [{ ..node("v", []), text: "5", }]), attrs: Map([("idx", "0")]), },
    ])
    let plot = node("barChart", [node("ser", [node("val", [cache])])])
    let area = node("plotArea", if plot_background { [plot] + styles } else { [plot] })
    let root = node("chart", [cr_test_node("autoTitleDeleted", "1", []), area])
    node("chartSpace", if plot_background { [root] } else { [root] + styles })
  }
  let color = cr_test_node("srgbClr", "112233", [])
  let grad = gradient(color, 2)
  let simple_line = {
    ..node("ln", [node("solidFill", [color])]),
    attrs: Map([("w", "12700")]),
  }
  let style = node("spPr", [grad, simple_line])
  for plot_background in [false, true] {
    let model = parse_chart(chart([style], plot_background, "1")).unwrap()
    let obj = @core.ObjectBuilder::new()
    render_chart(model, obj, 0, 0, 432, 288, cr_test_options([]))
    let paints = @core.decode_object_resources(obj.encode()).paints
    assert_true(paints is [@core.Gradient(0, _, _)])
  }
  for rejected in [
    node("spPr", [grad, node("noFill", [])]),
    node("spPr", [grad, node("ln", [])]),
    node("spPr", [gradient(cr_test_node("schemeClr", "accent1", []), 2)]),
    node("spPr", [gradient(cr_test_node("sysClr", "window", []), 2)]),
    node("spPr", [gradient(color, 17)]),
  ] {
    assert_true(parse_chart(chart([rejected], false, "1")) is None)
    assert_true(parse_chart(chart([rejected], true, "1")) is None)
  }
  assert_true(parse_chart(chart([style, style], false, "1")) is None)
  assert_true(parse_chart(chart([style], true, "4097")) is None)
}

///|
test "rotated chart titles must fit the chart and remain clear of its plot and legend" {
  let base = cr_test_model("bar", false, "clustered")
  fn model(angle : String, plot_x : String, legend : Bool) -> ChartModel {
    let body = {
      ..cr_test_node("bodyPr", "", []),
      attrs: Map([("rot", angle)]),
    }
    let paragraph = cr_test_node("p", "", [
      cr_test_node("r", "", [{ ..cr_test_node("t", "", []), text: "Sales", }]),
    ])
    let rich = cr_test_node("rich", "", [body, paragraph])
    let title = cr_test_node("title", "", [cr_test_node("tx", "", [rich])])
    let area = if plot_x == "" {
      base.plot_area
    } else {
      let manual = cr_test_node("manualLayout", "", [
        cr_test_node("x", plot_x, []),
        cr_test_node("y", "0.2", []),
        cr_test_node("w", "0.4", []),
        cr_test_node("h", "0.65", []),
      ])
      let layout = cr_test_node("layout", "", [manual])
      { ..base.plot_area, children: [..base.plot_area.children, layout], }
    }
    let children = [title, area]
    if legend {
      children.push(
        cr_test_node("legend", "", [
          cr_test_node("legendPos", "r", []),
          cr_test_node("overlay", "1", []),
        ]),
      )
    }
    { ..base, chart: cr_test_node("chart", "", children), plot_area: area, }
  }
  let options = cr_test_options([])
  assert_true(chart_fits(model("300000", "", true), 432, options, height=288))
  assert_true(chart_fits(model("-300000", "", true), 432, options, height=288))
  assert_true(
    chart_fits(model("5400000", "0.08", false), 432, options, height=288),
  )
  assert_false(
    chart_fits(model("5400000", "", false), 432, options, height=288),
  )
  assert_false(
    chart_fits(model("5400000", "0.5", false), 432, options, height=288),
  )
  assert_false(
    chart_fits(model("5400000", "0.08", true), 432, options, height=288),
  )
  assert_false(
    chart_fits(model("5400000", "0.08", false), 432, options, height=26),
  )
  fn inner_plot(x : String, hide_value_ticks : Bool) -> ChartModel {
    let initial = model("5400000", "0.08", false)
    let manual = cr_test_node("manualLayout", "", [
      cr_test_node("layoutTarget", "inner", []),
      cr_test_node("x", x, []),
      cr_test_node("y", "0.2", []),
      cr_test_node("w", "0.12", []),
      cr_test_node("h", "0.65", []),
    ])
    let area = {
      ..initial.plot_area,
      children: [
        cr_test_node("layout", "", [manual]),
        cr_test_node("valAx", "", [
          cr_test_node(
            "tickLblPos",
            if hide_value_ticks {
              "none"
            } else {
              "nextTo"
            },
            [],
          ),
        ]),
        cr_test_node("catAx", "", []),
      ],
    }
    {
      ..initial,
      chart: {
        ..initial.chart,
        children: [initial.chart.child("title").unwrap(), area],
      },
      plot_area: area,
    }
  }
  assert_false(chart_fits(inner_plot("0.83", false), 432, options, height=288))
  assert_true(chart_fits(inner_plot("0.86", false), 432, options, height=288))
  assert_true(chart_fits(inner_plot("0.83", true), 432, options, height=288))
}

///|
test "area series gradients render bounded paint and retain empty plot fallback" {
  fn node(name : String, children : Array[ChartNode]) -> ChartNode {
    cr_test_node(name, "", children)
  }
  fn stop(pos : String, color : ChartNode) -> ChartNode {
    { ..node("gs", [color]), attrs: Map([("pos", pos)]), }
  }
  fn chart(kind : String, style : ChartNode, value : String) -> ChartNode {
    let point = {
      ..node("pt", [{ ..node("v", []), text: value, }]),
      attrs: Map([("idx", "0")]),
    }
    let cache = node("numLit", [
      cr_test_node("ptCount", "2", []),
      point,
      { ..point, attrs: Map([("idx", "1")]), },
    ])
    let series = node("ser", [style, node("val", [cache])])
    node("chartSpace", [
      node("chart", [
        cr_test_node("autoTitleDeleted", "1", []),
        node("plotArea", [node(kind, [series])]),
      ]),
    ])
  }
  let rgb = cr_test_node("srgbClr", "4472C4", [])
  let red = cr_test_node("srgbClr", "ED7D31", [])
  let stops = node("gsLst", [stop("0", rgb), stop("100000", red)])
  let gradient = node("gradFill", [stops, node("lin", [])])
  let model = parse_chart(chart("areaChart", node("spPr", [gradient]), "2")).unwrap()
  assert_true(chart_fits(model, 432, cr_test_options([]), height=288))
  assert_false(chart_fits(model, 432, cr_test_options([]), height=10))
  let object = @core.ObjectBuilder::new()
  render_chart(model, object, 0, 0, 432, 288, cr_test_options([]))
  let paints = @core.decode_object_resources(object.encode()).paints
  assert_eq(paints.length(), 1)
  let plot = model.plots[0]
  let series = plot.series[0]
  let layout = node("layout", [
    node("manualLayout", [
      cr_test_node("layoutTarget", "inner", []),
      cr_test_node("x", "0.5", []),
      cr_test_node("y", "0.19", []),
      cr_test_node("w", "0.00000003", []),
      cr_test_node("h", "0.65", []),
    ]),
  ])
  let collapsed = {
    ..model,
    plots: [
      {
        ..plot,
        series: [
          { ..series, vals: [2.0, 0.0, 0.0], },
          { ..series, vals: [0.0, 0.0, 0.0], sp_pr: None, },
        ],
      },
    ],
    plot_area: node("plotArea", [layout]),
  }
  assert_false(chart_fits(collapsed, 432, cr_test_options([]), height=288))
  for raw in ["Inf", "-Inf", "1000000000001", "-1000000000001"] {
    assert_true(
      parse_chart(chart("areaChart", node("spPr", [gradient]), raw)) is None,
    )
    let ordinary = Ok(parse_chart(chart("areaChart", node("spPr", []), raw))) catch {
      error => Err(error)
    }
    assert_true(ordinary is Err(DrawingmlInvalid("chart numeric value bound")))
  }
  for grouping in ["standard", "stacked", "percentStacked"] {
    let other = { ..series, vals: [2.0, 0.0, -3.0], sp_pr: None, }
    let negative = { ..series, vals: [-2.0, 0.0, 3.0], }
    let zero = { ..series, vals: [0.0, 0.0, 0.0], }
    let model = {
      ..model,
      plots: [{ ..plot, grouping, series: [negative, other], }],
    }
    assert_eq(
      chart_fits(model, 432, cr_test_options([]), height=288),
      grouping != "percentStacked",
    )
    let positive = {
      ..model,
      plots: [
        {
          ..plot,
          grouping,
          series: [
            { ..series, vals: [2.0, 0.0, 3.0], },
            { ..other, vals: [3.0, 0.0, 1.0], },
          ],
        },
      ],
    }
    assert_true(chart_fits(positive, 432, cr_test_options([]), height=288))
    let flat = {
      ..model,
      plots: [{ ..plot, grouping, series: [zero, other], }],
    }
    assert_false(chart_fits(flat, 432, cr_test_options([]), height=288))
  }
  for kind in ["lineChart", "area3DChart"] {
    assert_true(parse_chart(chart(kind, node("spPr", [gradient]), "2")) is None)
  }
  let area_root = chart("areaChart", node("spPr", [gradient]), "2")
  let area_chart = area_root.child("chart").unwrap()
  let area = area_chart.child("plotArea").unwrap().children[0]
  for
    kind in [
      "lineChart", "barChart", "areaChart", "area3DChart", "pieChart", "unknownChart",
    ] {
    for raw in ["Inf", "1000000000001"] {
      let other = chart(kind, node("spPr", []), raw)
        .child("chart")
        .unwrap()
        .child("plotArea")
        .unwrap().children[0]
      for plots in [[area, other], [other, area]] {
        let root = node("chartSpace", [node("chart", [node("plotArea", plots)])])
        assert_true(parse_chart(root) is None)
      }
    }
  }
  let themed = node("gradFill", [
    node("gsLst", [stop("0", cr_test_node("schemeClr", "accent1", []))]),
    node("lin", []),
  ])
  assert_true(
    parse_chart(chart("areaChart", node("spPr", [themed]), "2")) is None,
  )
  assert_true(
    parse_chart(
      chart("areaChart", node("spPr", [gradient, node("pattFill", [])]), "2"),
    )
    is None,
  )
  assert_true(
    parse_chart(
      chart("areaChart", node("spPr", [gradient, node("blipFill", [])]), "2"),
    )
    is None,
  )
}
