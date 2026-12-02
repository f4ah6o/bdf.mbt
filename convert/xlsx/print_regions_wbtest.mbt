///|
test "XLSX print regions share title and corner objects by identity" {
  let names : XlsxPrintNames = {
    ..xlsx_print_names_new(),
    title_rows: Some((0, 0)),
    title_columns: Some((0, 0)),
  }
  let plan = print_test_plan("<worksheet/>", names~, used_column=13)
  let regions : XlsxPrintRegions = { plan, regions: [], keys: Map([]), }
  let first = regions.targets(0, 0, 60, 15)
  assert_eq(first.map(r => r._key), ["a0:b:0:0", "a0:t:0", "a0:l:0", "corner"])
  let second = regions.targets(1, 1, 59, 14)
  assert_eq(first.map(r => r.id), second.map(r => r.id))
  assert_eq(regions.regions.length(), 4)
  assert_eq(regions.targets(-10, -10, -1, -1).length(), 0)
}

///|
test "XLSX print border clipping retains edges and rejects external segments" {
  assert_eq(
    xlsx_print_clip_segment(-5, 0, 15, 0, 0, 0, 10, 10),
    Some((0.0, 0.0, 10.0, 0.0)),
  )
  assert_eq(
    xlsx_print_clip_segment(0, -5, 0, 15, 0, 0, 10, 10),
    Some((0.0, 0.0, 0.0, 10.0)),
  )
  assert_eq(xlsx_print_clip_segment(-5, -1, 15, -1, 0, 0, 10, 10), None)
  assert_eq(
    xlsx_print_clip_segment(5, 5, 5, 5, 0, 0, 10, 10),
    Some((5.0, 5.0, 5.0, 5.0)),
  )
}

///|
test "XLSX print composition clips fills but preserves edge border layer" {
  let plan = print_test_plan("<worksheet/>", used_row=0, used_column=0)
  let regions : XlsxPrintRegions = { plan, regions: [], keys: Map([]), }
  let target = regions.targets(0, 0, 60, 15)[0]
  let part = @core.ObjectBuilder::new()
  part.set_bbox(0.0F, 0.0F, 60.0F, 15.0F)
  part.fill_color(255U)
  part.fill_rect(0.0F, 0.0F, 60.0F, 15.0F)
  let layers : Array[XlsxPrintLayer] = [
    {
      region: target.id,
      layer: 0,
      object: part.encode(),
      drawn: true,
      end_language: "",
    },
    {
      region: target.id,
      layer: 1,
      object: part.encode(),
      drawn: true,
      end_language: "",
    },
  ]
  let writer = @core.DocumentWriter::new()
  let (body, x, y) = xlsx_print_page_body(writer, regions, layers, 0)
  assert_eq((x, y), (50.4, 54.0))
  let ops = @render.compile_object(@core.decode_object(body.object.encode()))
  let mut clips = 0
  let mut uses = 0
  for op in ops {
    match op {
      ClipRect(_, _, _, _) => clips += 1
      Use(_) => uses += 1
      _ => ()
    }
  }
  assert_eq((clips, uses), (1, 2))
}

///|
test "XLSX print transforms preserve upstream instruction choice" {
  let object = @core.ObjectBuilder::new()
  xlsx_print_transform(object, 1.0, 0.0, 0.0)
  assert_eq(
    @render.compile_object(@core.decode_object(object.encode())).length(),
    0,
  )
  xlsx_print_transform(object, 1.0, 2.0, 3.0)
  xlsx_print_transform(object, 1.5, 0.0, 0.0)
  let ops = @render.compile_object(@core.decode_object(object.encode()))
  assert_eq(ops.length(), 2)
  match ops[0] {
    Translate(x, y) => assert_eq((x, y), (2.0, 3.0))
    _ => fail("expected translate")
  }
  match ops[1] {
    Transform(a, b, c, d, e, f) =>
      assert_eq((a, b, c, d, e, f), (1.5, 0.0, 0.0, 1.5, 0.0, 0.0))
    _ => fail("expected transform")
  }
}

///|
test "XLSX print USE language persists through restore and resets before next region" {
  let plan = print_test_plan("<worksheet/>", used_row=0, used_column=0)
  let regions : XlsxPrintRegions = { plan, regions: [], keys: Map([]), }
  let target = regions.targets(0, 0, 60, 15)[0]
  let ja = @core.ObjectBuilder::new()
  ja.mark(12, "ja")
  let en = @core.ObjectBuilder::new()
  en.mark(12, "en")
  let layers : Array[XlsxPrintLayer] = [
    {
      region: target.id,
      layer: 0,
      object: ja.encode(),
      drawn: true,
      end_language: "ja",
    },
    {
      region: target.id,
      layer: 1,
      object: en.encode(),
      drawn: true,
      end_language: "en",
    },
  ]
  let writer = @core.DocumentWriter::new()
  let canvas : XlsxPrintCanvas = {
    object: @core.ObjectBuilder::new(),
    language: "",
  }
  xlsx_print_place(writer, canvas, regions, layers, target._key, 0, 0)
  assert_eq(canvas.language, "en")
  xlsx_print_place(writer, canvas, regions, layers, target._key, 0, 0)
  assert_eq(canvas.language, "en")
  let sequence : Array[String] = []
  for op in @render.compile_object(@core.decode_object(canvas.object.encode())) {
    match op {
      Mark(12, lang) => sequence.push("lang=" + lang)
      Use(_) => sequence.push("use")
      Save => sequence.push("save")
      Restore => sequence.push("restore")
      _ => ()
    }
  }
  assert_eq(sequence, [
    "save", "use", "restore", "lang=", "save", "use", "restore", "lang=", "save",
    "use", "restore", "lang=", "save", "use", "restore",
  ])
}

///|
test "XLSX print sink gridlines survive empty cells and precede fills" {
  let plan = print_test_plan("<worksheet><printOptions gridLines=\"1\"/></worksheet>", used_row=0, used_column=0)
  let regions : XlsxPrintRegions = { plan, regions: [], keys: Map([]) }
  let sink = regions.sink(0,0,[])
  let geometry : @sheet.GridGeometry = {
    rows: [{count:1,size:15.0F}], columns:[{count:1,size:60.0F}], frozen_rows:0,
  }
  let fills : Map[Int32,Map[Int32,@sheet.GridSolidFill]] = Map([
    (0,Map([(0,{ key:"red", color:0xff0000ffU, paint:None })]))
  ])
  ignore(@sheet.draw_sized_grid_no_fonts([{index:0,cells:[]}],geometry,
    [{count:16384,size:60.0F}],"","",fills~,region_sink=Some(sink)))
  assert_eq(sink.output.length(),1)
  assert_true(sink.output[0].drawn)
  let mut stroke = -1
  let mut fill = -1
  for i, op in @render.compile_object(@core.decode_object(sink.output[0].object)) {
    match op {
      StrokePath(_) => stroke = i
      FillRect(_,_,_,_) => fill = i
      _ => ()
    }
  }
  assert_true(stroke >= 0 && fill > stroke)
}
