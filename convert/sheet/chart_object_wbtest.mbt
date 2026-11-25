///|
fn chart_object_picture() -> GridPicture {
  {
    kind: 2,
    from_row: 0,
    from_column: 0,
    to_row: 0,
    to_column: 0,
    from_x_offset: 0,
    from_y_offset: 0,
    to_x_offset: 0,
    to_y_offset: 0,
    x: 10,
    y: 10,
    width: 40,
    height: 30,
    description: "",
    image: b"synthetic-pixels",
    alpha: None,
    fill_left: 0,
    fill_top: 0,
    fill_right: 0,
    fill_bottom: 0,
    crop_left: 0,
    crop_top: 0,
    crop_right: 0,
    crop_bottom: 0,
    image_width: 4,
    image_height: 3,
    flip_horizontal: false,
    flip_vertical: false,
    rotation: 0,
    frame_width: 0,
    frame_height: 0,
  }
}

///|
fn chart_object_context() -> GridDrawContext {
  {
    sink: None,
    phase: 0,
    tiles: [],
    indexes: Map([]),
    width: 100,
    height: 80,
    document_language: "",
  }
}

///|
test "sheet chart child is a referenced BDF object and never an image part" {
  let ctx = chart_object_context()
  let writer = @core.DocumentWriter::new()
  let child = @core.ObjectBuilder::new()
  child.set_bbox(0, 0, 4, 3)
  child.fill_color(0xff0000ffU)
  child.fill_rect(0, 0, 4, 3)
  let data = child.encode()
  ignore(
    ctx.paint_picture(
      writer,
      chart_object_picture(),
      [0, 80],
      [0, 100],
      100,
      None,
      100,
      shape_object=Some(data),
    ),
  )
  let document = @core.open_single(writer.write_single())
  let mut images = 0
  let mut objects = 0
  for part in document.manifest.parts {
    if part.kind == "img" {
      images += 1
    }
    if part.kind == "obj" {
      objects += 1
    }
  }
  assert_eq(images, 0)
  assert_eq(objects, 2)
  assert_eq(
    document.part(@core.sha256_hex(data).unsafe_substring(start=0, end=32)),
    data,
  )
  assert_true(!ctx.tiles.is_empty())
}

///|
test "sheet chart object rejects malformed bytes and unsupported crop" {
  let child = @core.ObjectBuilder::new().encode()
  for
    (picture, data) in [
      (chart_object_picture(), b"invalid"),
      ({ ..chart_object_picture(), crop_left: 0.1, }, child),
    ] {
    assert_true(
      try {
        ignore(
          chart_object_context().paint_picture(
            @core.DocumentWriter::new(),
            picture,
            [0, 80],
            [0, 100],
            100,
            None,
            100,
            shape_object=Some(data),
          ),
        )
        false
      } catch {
        _ => true
      },
    )
  }
}

///|
test "sheet deferred chart wrapper retains child dependency and transformed placement" {
  let child = @core.ObjectBuilder::new()
  child.set_bbox(-8, -8, 20, 19)
  child.fill_rect(0, 0, 4, 3)
  let data = child.encode()
  let writer = @core.DocumentWriter::new()
  let context = chart_object_context()
  let pending : Array[(Int32, Int32, Bytes)] = []
  ignore(
    context.paint_picture(
      writer,
      { ..chart_object_picture(), rotation: 5400000, flip_horizontal: true, },
      [0, 80],
      [0, 100],
      100,
      Some(pending),
      100,
      shape_object=Some(data),
    ),
  )
  let hash = @core.sha256_hex(data).unsafe_substring(start=0, end=32)
  let doc = @core.open_single(writer.write_single())
  assert_eq(doc.part(hash), data)
  assert_true(pending.length() > 0)
  let mut referenced = false
  for (_, _, bytes) in pending {
    let object = @core.decode_object(bytes)
    if object.objects.contains(hash) {
      referenced = true
    }
    assert_eq(object.images.length(), 0)
  }
  assert_true(referenced)
}

///|
test "an unpainted worksheet shape retains its label" {
  let geometry : GridGeometry = {
    columns: [{ count: 2, size: 30.0F }],
    rows: [{ count: 2, size: 13.125F }],
    frozen_rows: 0,
  }
  let label : GridShapeTextLine = {
    align: "l",
    runs: [{ text: "Review", size: 7.0, bold: false, italic: false, color: 0x000000ffU }],
  }
  let writer = @core.DocumentWriter::new()
  let picture = { ..chart_object_picture(), kind: 0, to_row: 1, to_column: 1 }
  let grid = draw_sized_grid_no_fonts(
    [], geometry, [{ count: 16384, size: 30.0F }], "", "",
    pictures=[picture],
    hidden_pictures=[false],
    shape_no_fills=[true],
    shape_texts=[[label]],
    picture_writer=Some(writer),
  )
  assert_true(
    grid.tiles.any(tile => {
      @core.decode_object(tile.object).strings.contains("Review") catch {
        _ => false
      }
    }),
  )
}

///|
test "a sheet line uses fractional row positions for its endpoints" {
  let geometry : GridGeometry = {
    columns: [{ count: 2, size: 30.0F }],
    rows: [{ count: 2, size: 13.125F }],
    frozen_rows: 0,
  }
  let writer = @core.DocumentWriter::new()
  let children : Array[(Int32, Int32, Bytes)] = []
  let picture = {
    ..chart_object_picture(),
    kind: 0,
    to_row: 1,
    to_column: 1,
  }
  ignore(
    draw_sized_grid_no_fonts(
      [], geometry, [{ count: 16384, size: 30.0F }], "", "",
      pictures=[picture],
      shape_geometries=["line"],
      shape_no_fills=[true],
      shape_strokes=[Some((0xff0000ffU, 1.0))],
      picture_writer=Some(writer),
      picture_children=Some(children),
    ),
  )
  assert_eq(children.length(), 1)
  let (_, _, encoded) = children[0]
  let object = @core.decode_object_resources(encoded)
  guard object.paths[0] is @core.Inline(path) else {
    fail("expected an inline line path")
  }
  assert_eq(path.verbs, b"\x00\x01")
  assert_eq(path.coordinates, [0.0, 0.0, 30.0, 13.125])
}

///|
test "sheet shape object optional map validates indices and print sink retains child" {
  let geometry : GridGeometry = {
    columns: [{ count: 1, size: 100.0F, }],
    rows: [{ count: 1, size: 80.0F, }],
    frozen_rows: 1,
  }
  let columns : Array[Run] = [{ count: 16384, size: 100.0F, }]
  let child = @core.ObjectBuilder::new()
  child.fill_rect(0, 0, 4, 3)
  let bytes = child.encode()
  assert_true(
    try {
      ignore(
        draw_sized_grid_no_fonts(
          [],
          geometry,
          columns,
          "",
          "",
          shape_objects=Map([(0, bytes)]),
        ),
      )
      false
    } catch {
      _ => true
    },
  )
  let region : GridRegion = { id: 1, x: 0, y: 0, width: 100, height: 80, }
  let sink : GridRegionSink = {
    targets: fn(_, _, _, _, _) { [region] },
    new_object: fn(_, _) { (@core.ObjectBuilder::new(), false) },
    measure_only: false,
    initial_regions: [],
    output: [],
  }
  let writer = @core.DocumentWriter::new()
  ignore(
    draw_sized_grid_no_fonts(
      [],
      geometry,
      columns,
      "",
      "",
      pictures=[chart_object_picture()],
      shape_objects=Map([(0, bytes)]),
      picture_writer=Some(writer),
      region_sink=Some(sink),
    ),
  )
  assert_true(sink.output.any(layer => layer.drawn))
  assert_eq(
    @core.open_single(writer.write_single()).part(
      @core.sha256_hex(bytes).unsafe_substring(start=0, end=32),
    ),
    bytes,
  )
}

///|
test "sheet index keeps chart runs in their owning tiles through a child wrapper" {
  let writer = @core.DocumentWriter::new()
  let chart = @core.ObjectBuilder::new()
  chart.set_bbox(0, 0, 100, 60)
  let font = chart.add_font({
    hash: None,
    family: "Calibri",
    weight: 400,
    style: 0,
  })
  chart.mark(@core.MARK_BOX, "")
  chart.font(font, 10)
  chart.fill_text("Left", 5, 20, 15)
  chart.mark(@core.MARK_BOX, "")
  chart.fill_text("Right", 45, 20, 20)
  let chart_bytes = chart.encode()
  let chart_hash = writer.add_part("obj", chart_bytes)
  let wrapper = @core.ObjectBuilder::new()
  wrapper.set_bbox(0, 0, 100, 60)
  wrapper.use_object(wrapper.add_object(chart_hash, (0, 0, 100, 60)))
  let wrapper_bytes = wrapper.encode()
  let wrapper_hash = writer.add_part("obj", wrapper_bytes)
  let grid : DrawnGrid = {
    geometry: {
      columns: [{ count: 100, size: 30, }],
      rows: [{ count: 5, size: 18, }],
      frozen_rows: 0,
    },
    tiles: [
      for x in 0..<2 => {
        let tile = @core.ObjectBuilder::new()
        let ref_id = tile.add_object(wrapper_hash, (0, 0, 100, 60))
        tile.use_object_at(ref_id, if x == 0 { 2038 } else { -10 }, 10)
        { x, y: 0, object: tile.encode(), drawn: true, }
      }
    ],
  }
  let tiles = store_grid_parts(writer, grid, [])
  let children = Map([
    (chart_hash, @core.decode_object_resources(chart_bytes)),
    (wrapper_hash, @core.decode_object_resources(wrapper_bytes)),
  ])
  store_grid_views(
    writer,
    [
      {
        id: "sheet1",
        title: "Charts",
        grid,
        gridlines: true,
        frozen_columns: 0,
      },
    ],
    [tiles],
    true,
    resolve_text_object=hash => children.get(hash),
  )
  let doc = @core.open_single(writer.write_single())
  let runs = @core.decode_text_index(
    doc.part(doc.manifest.views[0].text_index.unwrap()),
  )
  assert_eq(
    runs.map(run => (run.a, run.b, run.ordinal, run.separator, run.text)),
    [(0, 0, 0, 2, "Left"), (1, 0, 1, 2, "Right")],
  )
}

///|
test "sheet uses an unchanged chart child directly in the tile" {
  let writer = @core.DocumentWriter::new()
  let context = chart_object_context()
  let chart = @core.ObjectBuilder::new()
  chart.set_bbox(-28, -28, 96, 86)
  chart.fill_rect(0, 0, 40, 30)
  let data = chart.encode()
  let pending : Array[(Int32, Int32, Bytes)] = []
  ignore(
    context.paint_picture(
      writer,
      { ..chart_object_picture(), image_width: 40, image_height: 30, },
      [0, 80],
      [0, 100],
      100,
      Some(pending),
      100,
      shape_object=Some(data),
    ),
  )
  assert_eq(pending.length(), 1)
  assert_eq(pending[0].2, data)
  let child_hash = @core.sha256_hex(data).unsafe_substring(start=0, end=32)
  let tile = @core.decode_object(context.tiles[0].object.encode())
  assert_eq(tile.objects, [child_hash])
}
