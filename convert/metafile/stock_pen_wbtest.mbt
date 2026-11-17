///|
test "EMF stock WHITE BLACK NULL and DC pens preserve cosmetic and null flags" {
  for stock in [6, 7, 8, 19] {
    let emf = t_emf([0, 0, 2540, 2540], [960, 960], [25, 25], [
      t_record(37, t_i32s([0x80000000 | stock])),
      t_record(27, t_i32s([100, 480])),
      t_record(54, t_i32s([860, 480])),
      t_record(14, t_i32s([0, 0, 0])),
    ])
    let (encoded, _) = t_draw(emf, 72.0, 72.0, false)
    let mut strokes = 0
    for command in t_commands(encoded) {
      if command is @render.StrokePath(_) {
        strokes += 1
      }
    }
    assert_eq(strokes, if stock == 8 { 0 } else { 1 })
    if stock != 8 {
      assert_true(t_close(t_line_width(encoded), 0.75))
    }
  }
}

///|
test "bitmap-less blits use fill-only raster operations and never a pen" {
  for kind in [76, 77] {
    for
      rop in [
        0x000042, 0xff0062, 0xf00021, 0xa000c9, 0xfa0089, 0x5a0049, 0xcc0020,
      ] {
      for brush in [0, 4, 5] {
        let payload : Array[Int32] = Array::make(25, 0)
        payload[4] = 100
        payload[5] = 200
        payload[6] = 300
        payload[7] = 400
        payload[8] = rop
        let emf = t_emf([0, 0, 2540, 2540], [960, 960], [25, 25], [
          t_record(37, t_i32s([0x80000007])),
          t_record(37, t_i32s([0x80000000 | brush])),
          t_record(kind, t_i32s(payload)),
          t_record(14, t_i32s([0, 0, 0])),
        ])
        let (encoded, warnings) = t_draw(emf, 72.0, 72.0, false)
        let mut fills = 0
        let mut strokes = 0
        for command in t_commands(encoded) {
          match command {
            @render.FillPath(_, _) => fills += 1
            @render.StrokePath(_) => strokes += 1
            _ => ()
          }
        }
        let expected = if rop == 0xcc0020 {
          0
        } else if rop == 0x000042 || rop == 0xff0062 {
          1
        } else if brush == 5 || (rop == 0xa000c9 && brush == 0) {
          0
        } else {
          1
        }
        assert_eq(fills, expected)
        assert_eq(strokes, 0)
        if rop == 0xcc0020 {
          assert_true(!warnings.is_empty())
        }
      }
    }
  }
}

///|
test "bitmap-less brush raster operations retain hatch approximation warnings" {
  for rop in [0xf00021, 0xa000c9, 0xfa0089, 0x5a0049] {
    let payload : Array[Int32] = Array::make(25, 0)
    payload[4] = 100
    payload[5] = 200
    payload[6] = 300
    payload[7] = 400
    payload[8] = rop
    let emf = t_emf([0, 0, 2540, 2540], [960, 960], [25, 25], [
      t_record(39, t_i32s([1, 2, 0, 0])), // CREATEBRUSHINDIRECT: BS_HATCHED
      t_record(37, t_i32s([1])),
      t_record(76, t_i32s(payload)),
      t_record(14, t_i32s([0, 0, 0])),
    ])
    let (_, warnings) = t_draw(emf, 72.0, 72.0, false)
    assert_true(warnings.contains("metafile hatch brushes are approximated"))
  }
}
