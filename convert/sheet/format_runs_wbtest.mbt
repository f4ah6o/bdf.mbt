///|
fn format_grid(
  pieces : Array[GridFormatPiece]?,
  center~ : Bool = false,
  width~ : Float = 80.0F,
  hidden~ : Bool = false,
  value~ : String = "12",
) -> DrawnGrid raise {
  let geometry : GridGeometry = {
    columns: [{ count: 1, size: width, }],
    rows: [{ count: 1, size: 30.0F, }],
    frozen_rows: 0,
  }
  draw_sized_grid_no_fonts(
    [
      {
        index: 0,
        cells: [
          {
            column: 0,
            cell: { text: value, number: true, },
            center,
            visible: true,
            occupied: true,
            color: 0x000000ffU,
          },
        ],
      },
    ],
    geometry,
    [{ count: 16384, size: width, }],
    "",
    "",
    hidden_values=Map([(0,Map([(0,hidden)]))]),
    format_pieces=pieces.map(p => Map([(0, Map([(0, p)]))])),
  )
}

///|
fn format_commands(
  pieces : Array[GridFormatPiece],
  center~ : Bool = false,
) -> Array[(String, Double)] raise {
  let grid = format_grid(Some(pieces), center~)
  let result = []
  for tile in grid.tiles {
    for
      command in @render.compile_object(
        @core.decode_object_resources(tile.object).object,
      ) {
      if command is FillText(text, x, _, _) {
        result.push((text, x))
      }
    }
  }
  result
}

///|
test "format gaps reserve advance without glyphs; alignment includes trailing gap" {
  let plain = format_commands([Text("12")])
  let trailing = format_commands([Text("12"), Gap("x")])
  let leading = format_commands([Gap("x"), Text("12")])
  assert_eq(plain[0].0, "12")
  assert_true(trailing[0].1 < plain[0].1)
  assert_eq(leading, plain)
  let centered = format_commands([Text("12")], center=true)
  let centered_gap = format_commands([Text("12"), Gap("x")], center=true)
  assert_true(centered_gap[0].1 < centered[0].1)
  let internal = format_commands([Text("1"), Gap("x"), Text("2")])
  assert_eq(internal.map(p => p.0), ["1", "2"])
  assert_true(
    internal[1].1 - internal[0].1 > sized_fallback_advance('1', false, 11.0),
  )
}

///|
test "first fill uses actual glyph; gap excluded from search and complete copy unchanged" {
  let commands = format_commands([Text("12"), Fill('-'), Fill('X')])
  assert_true(commands.any(p => p.0.contains("-")))
  assert_false(commands.any(p => p.0.contains("X")))
  let grid = format_grid(Some([Text("12"), Gap("secret"), Fill('-')]))
  for tile in grid.tiles {
    let content = @render.extract_text(
      @core.decode_object_resources(tile.object),
      _ => None,
    )
    assert_eq(@render.table_cells(content)[0].text, "12")
    assert_false(content.runs.any(r => r.text.contains("secret")))
  }
  assert_eq(format_commands([Text("12"), Fill(' ')]).map(p => p.0), ["12"])
}

///|
test "format resolver measured runs first fill and narrow room" {
  let advance = (_ : Char, _ : Bool) => 2.0
  let runs = grid_format_runs(
    [Text("12"), Gap("x"), Fill('-'), Fill('X')],
    12.0,
    false,
    advance,
  )
  assert_eq(runs.map(r => (r.text, r.width)), [
    ("12", 4.0),
    ("", 2.0),
    ("---", 6.0),
  ])
  assert_eq(
    grid_format_runs([Text("12"), Fill('-')], 2.0, false, advance).map(r => {
      r.text
    }),
    ["12"],
  )
}

///|
test "format run normalization and source length bound" {
  let advance = (_ : Char, _ : Bool) => 1.0
  let runs = grid_format_runs(
    [Text("a\tb\n\u0001c"), Gap("x"), Text("z".repeat(1100))],
    2000.0,
    false,
    advance,
  )
  assert_eq(runs[0].text, "a bc")
  assert_eq(runs[2].text.length(), 1019)
  assert_eq(runs[1].text, "")
}

///|
test "format optional None retains bytes and region sink keeps copy value" {
  let geometry : GridGeometry = {
    columns: [{ count: 1, size: 80.0F, }],
    rows: [{ count: 1, size: 30.0F, }],
    frozen_rows: 0,
  }
  let rows : Array[SizedGridRow] = [
    {
      index: 0,
      cells: [
        {
          column: 0,
          cell: { text: "12", number: true, },
          center: false,
          visible: true,
          occupied: true,
          color: 0x000000ffU,
        },
      ],
    },
  ]
  let columns = [{ count: 16384, size: 80.0F, }]
  let baseline = draw_sized_grid_no_fonts(rows, geometry, columns, "", "")
  let none = draw_sized_grid_no_fonts(
    rows,
    geometry,
    columns,
    "",
    "",
    format_pieces=None,
  )
  assert_eq(baseline.tiles[0].object, none.tiles[0].object)
  let region : GridRegion = { id: 0, x: 10, y: 0, width: 70, height: 30, }
  let sink : GridRegionSink = {
    targets: fn(_, _, _, _, _) { [region] },
    new_object: fn(_, _) { (@core.ObjectBuilder::new(), false) },
    measure_only: false,
    initial_regions: [],
    output: [],
  }
  ignore(
    draw_sized_grid_no_fonts(
      rows,
      geometry,
      columns,
      "",
      "",
      format_pieces=Some(
        Map([(0, Map([(0, [Text("12"), Gap("x"), Fill('-')])]))]),
      ),
      region_sink=Some(sink),
    ),
  )
  assert_true(!sink.output.is_empty())
  let content = @render.extract_text(
    @core.decode_object_resources(sink.output[0].object),
    _ => None,
  )
  assert_eq(@render.table_cells(content)[0].text, "12")
  assert_true(content.runs.any(r => r.text.contains("-")))
  assert_false(content.runs.any(r => r.text.contains("x")))
}

///|
test "hidden formatted values do not emit pieces or copy values" {
  let grid = format_grid(Some([Text("12"),Fill('-')]),hidden=true)
  for tile in grid.tiles {
    let content = @render.extract_text(@core.decode_object_resources(tile.object), _ => None)
    assert_false(content.runs.any(r => r.text.contains("12") || r.text.contains("-")))
    assert_true(@render.table_cells(content).all(c => c.text == ""))
  }
}

///|
test "format whitespace fill has no searchable NBSP or Unicode spaces" {
  let advance = (_ : Char,_ : Bool) => 1.0
  for c in ['\u{a0}','\u{85}','\u{2007}','\u{202f}'] {
    let runs = grid_format_runs([Text("12"),Fill(c)],10.0,false,advance)
    assert_eq(runs.map(r => r.text),["12",""])
    assert_eq(runs[1].width,8.0)
  }
}

///|
test "trailing literal whitespace does not discard fills or fraction gaps" {
  for pieces in [[Text("12 "),Fill('-')],[Text("12 "),Gap("x")]] {
    let grid = format_grid(Some(pieces),value="12 ")
    let emitted = []
    for tile in grid.tiles {
      let resources = @core.decode_object_resources(tile.object)
      for command in @render.compile_object(resources.object) {
        if command is FillText(text,x,_,_) { emitted.push((text,x)) }
      }
      let content = @render.extract_text(resources,_ => None)
      assert_eq(@render.table_cells(content)[0].text,"12 ")
    }
    if pieces[1] is Fill(_) {
      assert_true(emitted.any(p => p.0.contains("-")))
    } else {
      let plain = format_commands([Text("12")])
      assert_true(emitted[0].1 < plain[0].1)
    }
  }
}
