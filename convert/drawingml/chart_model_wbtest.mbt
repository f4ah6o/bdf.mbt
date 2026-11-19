///|
fn cm_text(name : String, text : String) -> ChartNode {
  { name, text, attrs: Map([]), children: [], }
}

///|
fn cm_cache(value : String) -> ChartNode {
  cr_test_node("val", "", [
    cr_test_node("numLit", "", [
      {
        name: "pt",
        text: "",
        attrs: Map([("idx", "2")]),
        children: [cm_text("v", value)],
      },
    ]),
  ])
}

///|
test "chart cache retains sparse NaN and rejects unbounded finite values" {
  let (values, _) = chart_numbers(Some(cm_cache("3")))
  assert_eq(values.length(), 3)
  assert_true(values[0].is_nan())
  assert_true(values[1].is_nan())
  assert_eq(values[2], 3)
  for value in ["1e100", "Infinity"] {
    assert_true(
      try {
        ignore(chart_numbers(Some(cm_cache(value))))
        false
      } catch {
        _ => true
      },
    )
  }
}

///|
test "chart parser pie has no doughnut hole and unsupported kind retains legacy" {
  for kind in ["pieChart", "waterfallChart"] {
    let root = cr_test_node("chartSpace", "", [
      cr_test_node("chart", "", [
        cr_test_node("plotArea", "", [cr_test_node(kind, "", [])]),
      ]),
    ])
    let model = parse_chart(root)
    if kind == "pieChart" {
      assert_eq(model.unwrap().plots[0].hole, 0)
    } else {
      assert_true(model is None)
    }
  }
}

///|
test "chart parser normalizes area3D and reads doughnut hole size" {
  for (source, kind, options, hole) in [
    ("areaChart", "area", [], 0.0),
    ("area3DChart", "area", [], 0.0),
    ("doughnutChart", "doughnut", [], 0.5),
    (
      "doughnutChart",
      "doughnut",
      [cr_test_node("holeSize", "65", [])],
      0.65,
    ),
  ] {
    let plot = cr_test_node(source, "", options)
    let root = cr_test_node("chartSpace", "", [
      cr_test_node("chart", "", [cr_test_node("plotArea", "", [plot])]),
    ])
    let parsed = parse_chart(root).unwrap().plots[0]
    assert_eq(parsed.kind, kind)
    assert_eq(parsed.hole, hole)
  }
}

///|
test "chart simple rich subset does not silently flatten rich formatting" {
  let text = cm_text("t", "Units")
  let rich = cr_test_node("rich", "", [
    cr_test_node("bodyPr", "", []),
    cr_test_node("p", "", [cr_test_node("r", "", [text])]),
  ])
  assert_true(chart_simple_rich(rich))
  let complex = {
    ..rich,
    children: [
      cr_test_node("p", "", [
        cr_test_node("r", "", [{ ..text, text: " Units", }]),
      ]),
    ],
  }
  assert_false(chart_simple_rich(complex))
  let two = {
    ..rich,
    children: [
      cr_test_node("p", "", [
        cr_test_node("r", "", [text]),
        cr_test_node("r", "", [text]),
      ]),
    ],
  }
  assert_false(chart_simple_rich(two))
  let styled = {
    ..rich,
    children: [
      { ..cr_test_node("bodyPr", "", []), attrs: Map([("rot", "60000")]), },
      rich.child("p").unwrap(),
    ],
  }
  assert_false(chart_simple_rich(styled))
}

///|
test "chart explicit advanced labels remain on format-specific legacy route" {
  for name in ["dTable", "separator", "dLblPos", "explosion"] {
    let root = cr_test_node("chartSpace", "", [cr_test_node(name, "", [])])
    assert_true(chart_needs_legacy(root))
    assert_true(chart_needs_legacy(root, axis_titles=false, leader_lines=false))
  }
  let axis = cr_test_node("chartSpace", "", [
    cr_test_node("valAx", "", [cr_test_node("title", "", [])]),
  ])
  assert_true(chart_needs_legacy(axis))
  assert_false(chart_needs_legacy(axis, axis_titles=false))
  let leader = cr_test_node("chartSpace", "", [
    cr_test_node("showLeaderLines", "1", []),
  ])
  assert_true(chart_needs_legacy(leader))
  assert_false(chart_needs_legacy(leader, leader_lines=false))
  let style = cr_test_node("leaderLines", "", [])
  let styled = { ..leader, children: [leader.children[0], style] }
  assert_true(chart_needs_legacy(styled, leader_lines=false))
  assert_false(chart_needs_legacy({ ..leader, children: [style] }))
}

///|
test "chart model normalizes fixed Go aliases and skips warned unsupported plots" {
  let plot_nodes = [
    cr_test_node("radarChart", "", []),
    cr_test_node("bar3DChart", "", []),
    cr_test_node("line3DChart", "", []),
    cr_test_node("stockChart", "", []),
    cr_test_node("pie3DChart", "", []),
    cr_test_node("ofPieChart", "", []),
    cr_test_node("radarChart", "", []),
    cr_test_node("bubbleChart", "", []),
    cr_test_node("surfaceChart", "", []),
    cr_test_node("surface3DChart", "", []),
  ]
  let model = parse_chart(cr_test_node("chartSpace", "", [
    cr_test_node("chart", "", [cr_test_node("plotArea", "", plot_nodes)]),
  ])).unwrap()
  assert_eq(model.plots.map(plot => plot.kind), ["bar", "line", "line", "pie", "pie"])
  assert_eq(model.warnings, [
    "radar charts are not supported",
    "bubble charts are not supported",
    "surface charts are not supported",
    "surface3D charts are not supported",
  ])
  let unsupported = parse_chart(cr_test_node("chartSpace", "", [
    cr_test_node("chart", "", [cr_test_node("plotArea", "", [plot_nodes[0]])]),
  ])).unwrap()
  assert_true(unsupported.plots.is_empty())
  assert_true(unsupported.table() is None)
  assert_eq(unsupported.describe(true), "Chart")
}

///|
test "scatter series preserves sparse X values and emits numeric X and Y table columns" {
  let series = cr_test_node("ser", "", [
    { ..cm_cache("3"), name: "xVal", },
    { ..cm_cache("2"), name: "yVal", },
  ])
  let model = parse_chart(cr_test_node("chartSpace", "", [
    cr_test_node("chart", "", [
      cr_test_node("plotArea", "", [cr_test_node("scatterChart", "", [series])]),
    ]),
  ])).unwrap()
  let parsed = model.plots[0].series[0]
  assert_eq(parsed.xs.length(), 3)
  assert_true(parsed.xs[0].is_nan())
  assert_eq(parsed.xs[2], 3)
  let table = model.table().unwrap()
  assert_eq(table.columns.map(column => column.name), ["Series", "X", "Y"])
  assert_true(table.rows[0][1] is @parquet.Null)
  assert_true(table.rows[2][1] is @parquet.NumberValue(3.0))
  assert_true(table.rows[2][2] is @parquet.NumberValue(2.0))
}

///|
test "mixed chart with categorical first and later scatter keeps legacy routing" {
  let first = cr_test_node("areaChart", "", [])
  let second = cr_test_node("scatterChart", "", [])
  let model = parse_chart(cr_test_node("chartSpace", "", [
    cr_test_node("chart", "", [cr_test_node("plotArea", "", [first, second])]),
  ]))
  assert_true(model is None)
}

///|
test "scatter switches to legacy only for finite X outside the shared range" {
  fn parse(x : String, y : String) -> ChartModel? raise {
    let series = cr_test_node("ser", "", [
      { ..cm_cache(x), name: "xVal", },
      { ..cm_cache(y), name: "yVal", },
    ])
    parse_chart(cr_test_node("chartSpace", "", [
      cr_test_node("chart", "", [
        cr_test_node("plotArea", "", [cr_test_node("scatterChart", "", [series])]),
      ]),
    ]))
  }
  for x in ["1000000000000", "-1000000000000"] {
    assert_true(parse(x, "2") is Some(_))
  }
  for x in ["1000000000001", "-1000000000001", "1700000000000"] {
    assert_true(parse(x, "2") is None)
  }
  for (x, y) in [("Infinity", "2"), ("3", "1000000000001")] {
    assert_true(
      try {
        ignore(parse(x, y))
        false
      } catch {
        DrawingmlInvalid("chart numeric value bound") => true
        _ => false
      },
    )
  }
}

///|
test "scatter legacy selection still validates every numeric point and series" {
  fn point(index : String, value : String) -> ChartNode {
    {
      name: "pt",
      text: "",
      attrs: Map([("idx", index)]),
      children: [cm_text("v", value)],
    }
  }
  fn series(x : Array[ChartNode], y : ChartNode) -> ChartNode {
    cr_test_node("ser", "", [
      cr_test_node("xVal", "", [cr_test_node("numLit", "", x)]),
      y,
    ])
  }
  fn parse(series : Array[ChartNode]) -> ChartModel? raise {
    parse_chart(
      cr_test_node("chartSpace", "", [
        cr_test_node("chart", "", [
          cr_test_node("plotArea", "", [
            cr_test_node("scatterChart", "", series),
          ]),
        ]),
      ]),
    )
  }
  for
    (first, second) in [
      ("1000000000001", "Infinity"),
      ("Infinity", "1000000000001"),
    ] {
    assert_true(
      try {
        ignore(
          parse([
            series([point("0", first), point("1", second)], {
              ..cm_cache("2"),
              name: "yVal",
            }),
          ]),
        )
        false
      } catch {
        DrawingmlInvalid("chart numeric value bound") => true
        _ => false
      },
    )
  }
  let legacy = series([point("0", "1000000000001")], {
    ..cm_cache("2"),
    name: "yVal",
  })
  let invalid_y = series([], { ..cm_cache("1000000000001"), name: "yVal", })
  for input in [[legacy, invalid_y], [invalid_y, legacy]] {
    assert_true(
      try {
        ignore(parse(input))
        false
      } catch {
        DrawingmlInvalid("chart numeric value bound") => true
        _ => false
      },
    )
  }
  let oversized = series(
    [],
    cr_test_node("yVal", "", [
      cr_test_node("numLit", "", [cr_test_node("ptCount", "1048576", [])]),
    ]),
  )
  for input in [[legacy, oversized], [oversized, legacy]] {
    assert_true(
      try {
        ignore(parse(input))
        false
      } catch {
        DrawingmlInvalid("chart aggregate points limit") => true
        _ => false
      },
    )
  }
}

///|
test "only canonical zero explosion on a valid first-series 2D pie point is shared" {
  fn root(
    kind : String,
    index : String,
    explosions : Array[ChartNode],
    number : String,
    extras : Array[ChartNode],
  ) -> ChartNode {
    let point = cr_test_node(
      "dPt",
      "",
      [cr_test_node("idx", index, []), ..explosions],
    )
    let series = cr_test_node("ser", "", [cm_cache(number), point])
    let area = cr_test_node(
      "plotArea",
      "",
      [cr_test_node(kind, "", [series]), ..extras],
    )
    cr_test_node("chartSpace", "", [cr_test_node("chart", "", [area])])
  }
  let zero = cr_test_node("explosion", "0", [])
  let allowed = root("pieChart", "2", [zero], "3", [])
  assert_false(chart_needs_legacy(allowed))
  let model = parse_chart(allowed).unwrap()
  assert_true(chart_fits(model, 432, cr_test_options([]), height=288))
  assert_false(chart_fits(model, 432, cr_test_options([]), height=10))
  let plot = model.plots[0]
  let series = plot.series[0]
  for (values, fits) in [
    ([2.0, 0.00001, 3.0], true),
    ([2.0, 0.000000001, 3.0], false),
    ([2.0, -1.0, 3.0], false),
    ([2.0, 0.0, 3.0], true),
  ] {
    let series = { ..series, vals: values, }
    let plot = { ..plot, first_ang: 90, series: [series], }
    let model = { ..model, plots: [plot], }
    assert_eq(chart_fits(model, 432, cr_test_options([]), height=288), fits)
  }
  for kind in ["pie3DChart", "doughnutChart", "barChart", "ofPieChart"] {
    assert_true(chart_needs_legacy(root(kind, "2", [zero], "3", [])))
  }
  for value in ["1", "-1", "Inf", "NaN", "abc", "", "00", "-0", "0.0"] {
    let explosion = cr_test_node("explosion", value, [])
    assert_true(chart_needs_legacy(root("pieChart", "2", [explosion], "3", [])))
  }
  for index in ["-1", "3", "1", "abc"] {
    assert_true(chart_needs_legacy(root("pieChart", index, [zero], "3", [])))
  }
  assert_true(chart_needs_legacy(root("pieChart", "2", [zero, zero], "3", [])))
  assert_true(
    chart_needs_legacy(
      root("pieChart", "2", [zero], "3", [cr_test_node("barChart", "", [])]),
    ),
  )
  assert_true(chart_needs_legacy(root("pieChart", "2", [zero], "Inf", [])))
}
