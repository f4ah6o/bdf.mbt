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

///|
test "DXF TEXT cap-height conversion and alignment use existing font metrics" {
  let drawing = parse_dxf(read_tags(b"0\nSECTION\n2\nTABLES\n0\nSTYLE\n2\nStandard\n3\nArial.ttf\n40\n7\n0\nENDSEC\n0\nEOF\n"))
  let fonts = @canvas.Fonts::new(None)
  let output = @cad.Drawing::new()
  let ctx : DxfCtx = {drawing:output, matrix:@canvas.Matrix::identity(), dark:true, plot:false, frozen:Map([]), _ins_layer:"", by_block:0xffffffffU,fonts:fonts,depth:0,deferred_points:[]}
  let entity : DxfEntity = {typ:"TEXT", kids:[], tags:[{code:1,s:"AB",f:0.0},{code:10,s:"",f:10.0},{code:20,s:"",f:20.0},{code:11,s:"",f:100.0},{code:21,s:"",f:200.0},{code:72,s:"",f:2.0},{code:73,s:"",f:3.0}]}
  ctx.text(drawing,entity)
  let spec = dxf_font_spec(dxf_style(drawing,""))
  let (asc,desc,cap) = @cad.font_metrics(fonts,spec)
  let em = 7.0/cap
  let bounds = output.bounds()
  assert_true((bounds.max.x-100.0).abs()<1.0e-9)
  assert_true((bounds.max.y-(193.0+em*asc)).abs()<1.0e-9)
  assert_true((bounds.min.y-(193.0-em*desc)).abs()<1.0e-9)
  assert_true((bounds.w()-@cad.measure(fonts,spec,"AB")*em).abs()<1.0e-9)
}

///|
test "DXF single zero-length point uses one-unit model fit" {
  let result = convert(b"0\nSECTION\n2\nENTITIES\n0\nPOINT\n10\n10\n20\n20\n0\nENDSEC\n0\nEOF\n")
  let document = @core.open_single(result.bdf)
  let page = document.manifest.views[0].pages[0]
  assert_true((page.width-1190.5511811023623).abs()<0.001)
  assert_true((page.height-1190.5511811023623).abs()<0.001)
}

///|
test "DXF unknown TTF names do not infer suffix decorations" {
  for (file,family,bold,italic) in [("Customi.ttf","Customi",false,false),("Custombd.ttf","Custombd",false,false),("Ariali.ttf","Arial",false,true),("Arialbd.ttf","Arial",true,false)] {
    let style : DxfEntity = {typ:"STYLE",kids:[],tags:[{code:3,s:file,f:0.0}]}
    let spec = dxf_font_spec(style)
    assert_eq(spec.family,family)
    assert_eq(spec.bold,bold)
    assert_eq(spec.italic,italic)
  }
}
