///|
test "solid fill ignores a row index beyond the sheet extent" {
  let geometry : GridGeometry = {
    columns: [{ count: 1, size: 10.0F, }],
    rows: [{ count: 1, size: 10.0F, }],
    frozen_rows: 0,
  }
  let fills : Map[Int32, Map[Int32, GridSolidFill]] = Map([
    (2147483647, Map([(0, { key: "red", color: 0xff0000ffU, paint: None, })])),
  ])
  let result = draw_sized_grid_no_fonts(
    [{ index: 2147483647, cells: [], }],
    geometry,
    [{ count: 16384, size: 10.0F, }],
    "",
    "",
    fills~,
  )
  assert_eq(result.tiles.length(), 0)
}

///|
test "link tile counts do not overflow for large sheets" {
  assert_eq(
    grid_link_tile_count(0.0, 0.0, 22528000.0, 430080000.0),
    2310000000L,
  )
}

///|
test "optional region sink shares origins by phase and keeps None bytes" {
  let geometry : GridGeometry = {
    columns: [{ count: 1, size: 60.0F }],
    rows: [{ count: 1, size: 15.0F }], frozen_rows: 0,
  }
  let rows : Array[SizedGridRow] = [{ index: 0, cells: [] }]
  let fills : Map[Int32, Map[Int32, GridSolidFill]] = Map([
    (0, Map([(0, { key: "red", color: 0xff0000ffU, paint: None })])),
  ])
  let columns : Array[Run] = [{ count: 16384, size: 60.0F }]
  let baseline = draw_sized_grid_no_fonts(rows,geometry,columns,"","",fills~)
  let explicit_none = draw_sized_grid_no_fonts(rows,geometry,columns,"","",fills~,region_sink=None)
  assert_eq(baseline.tiles[0].object, explicit_none.tiles[0].object)
  let region : GridRegion = { id: 7, x: 10, y: 5, width: 20, height: 10 }
  let sink : GridRegionSink = {
    targets: fn(_,_,_,_,_) { [region] },
    new_object: fn(r,phase) {
      let obj = @core.ObjectBuilder::new()
      obj.set_bbox(0.0F,0.0F,Float::from_double(r.width),Float::from_double(r.height))
      if phase == 0 { obj.mark(2,"gridlines-before-fill") }
      (obj,false)
    },
    measure_only: false, initial_regions: [], output: [],
  }
  let printed = draw_sized_grid_no_fonts(rows,geometry,columns,"","",fills~,notes=[(0,0)],region_sink=Some(sink))
  assert_eq(printed.tiles.length(),0)
  assert_eq(sink.output.map(l => (l.region,l.phase)),[(7,0),(7,2)])
  assert_true(sink.output.all(l => l.drawn))
  let context : GridDrawContext = { tiles: [], indexes: Map([]), width:60,height:15,
    document_language:"", sink:Some(sink),phase:0 }
  let tile = context.in_bounds(0,0,60,15)[0]
  assert_eq((tile.origin_x,tile.origin_y),(10.0,5.0))
  assert_eq(context.in_bounds(0,0,60,15).length(),1)
  assert_eq(context.tiles.length(),1)
  context.phase = 1
  ignore(context.in_bounds(0,0,60,15))
  assert_eq(context.tiles.length(),2)
}

///|
test "region border clipping preserves the complete edge and cuts crossings" {
  let region : GridRegion = { id:0,x:10,y:5,width:20,height:10 }
  let clip = fn(x0,y0,x1,y1) {
    grid_region_clip({x0,y0,x1,y1},region).map(s => (s.x0,s.y0,s.x1,s.y1))
  }
  assert_eq(clip(0,5,40,5),Some((10.0,5.0,30.0,5.0)))
  assert_eq(clip(9,4,9,20),None)
  assert_eq(clip(0,0,40,20),Some((10.0,5.0,30.0,15.0)))
}

///|
test "measure-only sink observes overflow without creating seeded or later-phase objects" {
  let region : GridRegion = {id:0,x:0,y:0,width:100,height:100}
  let phases : Array[Int32] = []
  let mut made = 0
  let sink : GridRegionSink = {
    targets: fn(_,_,_,_,phase) {phases.push(phase);[region]},
    new_object: fn(_,_) {made+=1;(@core.ObjectBuilder::new(),false)},
    measure_only:true,initial_regions:[region],output:[],
  }
  let rows : Array[SizedGridRow] = [{index:0,cells:[]}]
  let geometry : GridGeometry = {rows:[{count:1,size:15.0F}],columns:[{count:1,size:60.0F}],frozen_rows:0}
  let fills : Map[Int32,Map[Int32,GridSolidFill]] = Map([(0,Map([(0,{key:"red",color:0xff0000ffU,paint:None})]))])
  let drawn=draw_sized_grid_no_fonts(rows,geometry,[{count:16384,size:60.0F}],"","",fills~,notes=[(0,0)],region_sink=Some(sink))
  assert_eq(made,0)
  assert_true(!phases.is_empty())
  assert_true(phases.all(p=>p==0))
  assert_eq(drawn.tiles.length(),0)
  assert_eq(sink.output.length(),0)
}

///|
test "XLSX hairline borders use the upstream dotted stroke" {
  let geometry : GridGeometry = {
    columns: [{ count: 1, size: 60.0F }],
    rows: [{ count: 1, size: 15.0F }],
    frozen_rows: 0,
  }
  let borders : Map[Int32, Map[Int32, GridCellBorder]] = Map([
    (0, Map([(0, { top: 1, bottom: 0, left: 0, right: 0 })])),
  ])
  let result = draw_sized_grid_no_fonts(
    [{ index: 0, cells: [] }], geometry,
    [{ count: 16384, size: 60.0F }], "", "", borders~,
  )
  let object = @core.decode_object(result.tiles[0].object)
  let commands = @render.compile_object(object)
  assert_true(commands.any(command => command is Line(0.5, 0, 0, 10.0)))
  assert_true(commands.any(command => command is Dash([0.75, 0.75], 0.0)))
}

///|
test "stacked vertical text (rotation 255) centers all characters vertically in cell" {
  let geometry : GridGeometry = {
    columns: [{ count: 1, size: 24.0F }],
    rows: [{ count: 1, size: 120.0F }],
    frozen_rows: 0,
  }
  let rows : Array[SizedGridRow] = [
    {
      index: 0,
      cells: [
        {
          column: 0,
          cell: { text: "①ABCD", number: false },
          center: false,
          visible: true,
          occupied: true,
          color: 0x000000ffU,
        },
      ],
    },
  ]
  let verticals : Map[Int32, Map[Int32, String]] = Map([
    (0, Map([(0, "center")])),
  ])
  let horizontals : Map[Int32, Map[Int32, String]] = Map([
    (0, Map([(0, "center")])),
  ])
  let rotations : Map[Int32, Map[Int32, Int32]] = Map([(0, Map([(0, 255)]))])
  let result = draw_sized_grid_no_fonts(
    rows,
    geometry,
    [{ count: 16384, size: 24.0F }],
    "",
    "",
    verticals~,
    horizontals~,
    rotations~,
  )
  let object = @core.decode_object(result.tiles[0].object)
  let commands = @render.compile_object(object)
  let ys : Array[Double] = []
  for cmd in commands {
    match cmd {
      @render.FillText(_, _, ty, _) => ys.push(ty)
      _ => ()
    }
  }
  assert_eq(ys.length(), 5)
  // Top glyph must start well above the midpoint (60pt) and bottom glyph well below it,
  // so the whole 5-char column is centered around y = 60pt.
  let mid_y = (ys[0] + ys[4]) / 2.0
  assert_true(ys[0] < 45.0)
  assert_true(ys[4] > 75.0)
  assert_true((mid_y - 60.0).abs() < 8.0)
}

///|
test "fullwidth East Asian symbols use 1.0em fallback advance" {
  for ch in ['●', '○', '■', '□', '⑤', '①', '※', '★'] {
    assert_eq(fallback_advance(ch, false), 11.0)
  }
  assert_eq(fallback_advance('0', false), 0.55 * 11.0)
}
