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
