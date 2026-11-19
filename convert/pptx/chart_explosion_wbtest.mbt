///|
test "PPTX pie data point explosions are parsed" {
  let series = pptx_parse_xml(
    "<c:ser xmlns:c=\"http://schemas.openxmlformats.org/drawingml/2006/chart\">" +
    "<c:dPt><c:idx val=\"1\"/><c:explosion val=\"50\"/></c:dPt>" +
    "<c:dPt><c:idx val=\"0\"/><c:explosion val=\"25\"/></c:dPt></c:ser>",
  )
  let explosions = pptx_chart_explosions(series)
  assert_eq(explosions.length(), 2)
  assert_eq(explosions[0], 25.0)
  assert_eq(explosions[1], 50.0)
}

///|
test "shared PPTX pie explosion attributes may not hide a qualified duplicate" {
  for (fragment, legacy, shared) in [
    ("val=\"0\"", "0", "0"),
    ("val=\"25\" q:val=\"0\"", "25", ""),
    ("q:val=\"25\" val=\"0\"", "25", ""),
    ("q:val=\"0\"", "0", ""),
    ("val=\"0\" q:other=\"1\"", "0", ""),
  ] {
    let node = pptx_parse_xml("<explosion xmlns=\"http://schemas.openxmlformats.org/drawingml/2006/chart\" xmlns:q=\"urn:audit\" " + fragment + "/>")
    assert_eq(pptx_attribute(node.element, "val", ""), legacy)
    assert_eq(pptx_shared_chart_node(node, 0).attr("val"), shared)
  }

  let xml =
    "<chartSpace xmlns=\"http://schemas.openxmlformats.org/drawingml/2006/chart\" xmlns:q=\"urn:audit\"><firstSliceAng val=\"450\" q:val=\"0\"/><explosion val=\"0\"/></chartSpace>"
  let root = pptx_shared_chart_node(pptx_parse_xml(xml), 0)
  assert_eq(root.child("explosion").unwrap().attr("val"), "")
}
