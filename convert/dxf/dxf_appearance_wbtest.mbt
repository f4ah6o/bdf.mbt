///|
test "DXF fixed ACI palettes and signed bounds" {
  assert_eq(dxf_aci(10, true), 0xff0000ffU)
  assert_eq(dxf_aci(42, true), 0xa57c00ffU)
  assert_eq(dxf_aci(109, true), 0x135817ffU)
  assert_eq(dxf_aci(109, false), 0x132617ffU)
  assert_eq(dxf_aci(250, true), 0x000000ffU)
  assert_eq(dxf_aci(250, false), 0x333333ffU)
  assert_eq(dxf_aci(-2147483648, true), 0xffffffffU)
  assert_eq(dxf_aci(-7, false), 0x000000ffU)
}

///|
test "DXF STYLE resolves fonts without changing shared font defaults" {
  let drawing = parse_dxf(
    read_tags(
      b"0\nSECTION\n2\nTABLES\n0\nSTYLE\n2\nStandard\n3\nArialbd.ttf\n40\n8\n0\nSTYLE\n2\nJP\n3\ntxt.shx\n4\nbigfont.shx\n0\nENDSEC\n0\nEOF\n",
    ),
  )
  let standard = dxf_style(drawing, "missing")
  assert_eq(standard.num(40, 0.0), 8.0)
  let spec = dxf_font_spec(standard)
  assert_eq(spec.family, "Arial")
  assert_true(spec.bold)
  let jp = dxf_font_spec(dxf_style(drawing, "jp"))
  assert_eq(jp.family, "")
  assert_eq(jp.east_asian, "MS Gothic")
}

///|
test "DXF POINT modes are strokes with explicit sizes" {
  let point = @cad.Point::new(10.0, 20.0)
  let dot = dxf_point_path(point, 0, 0.0)
  assert_eq(dot.points, [point, point])
  let cross = dxf_point_path(point, 2, 4.0)
  assert_eq(cross.points, [
    @cad.Point::new(8.0, 20.0),
    @cad.Point::new(12.0, 20.0),
    @cad.Point::new(10.0, 18.0),
    @cad.Point::new(10.0, 22.0),
  ])
  assert_true(dxf_point_path(point, 1, 4.0).is_empty())
  assert_eq(
    dxf_point_path(point, 64, 4.0).bounds().min,
    @cad.Point::new(8.0, 18.0),
  )
}
