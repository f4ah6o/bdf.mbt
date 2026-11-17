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
  assert_eq(first.map(r => r.key), ["a0:b:0:0", "a0:t:0", "a0:l:0", "corner"])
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
    { region: target.id, layer: 0, object: part.encode(), drawn: true, },
    { region: target.id, layer: 1, object: part.encode(), drawn: true, },
  ]
  let writer = @core.DocumentWriter::new()
  let (body, x, y) = xlsx_print_page_body(writer, regions, layers, 0)
  assert_eq((x, y), (50.4, 54.0))
  let ops = @render.compile_object(@core.decode_object(body.encode()))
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
