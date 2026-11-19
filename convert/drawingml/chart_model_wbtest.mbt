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
  for kind in ["pieChart", "scatterChart"] {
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
  for name in ["dTable", "separator", "dLblPos", "showLeaderLines", "explosion"] {
    let root = cr_test_node("chartSpace", "", [cr_test_node(name, "", [])])
    assert_true(chart_needs_legacy(root))
    assert_true(chart_needs_legacy(root, axis_titles=false))
  }
  let axis = cr_test_node("chartSpace", "", [
    cr_test_node("valAx", "", [cr_test_node("title", "", [])]),
  ])
  assert_true(chart_needs_legacy(axis))
  assert_false(chart_needs_legacy(axis, axis_titles=false))
}
