///|
fn xlsx_print_gaps(
  last : Int32,
  spans : Array[(Int32, Int32)],
) -> Array[(Int32, Int32)] {
  spans.sort_by((a, b) => a.0.compare(b.0))
  let result : Array[(Int32, Int32)] = []
  let mut first = 0
  for (a, b) in spans {
    if a > first {
      result.push((first, Int32::min(a, last + 1) - 1))
    }
    first = Int32::max(first, b + 1)
    if first > last {
      return result
    }
  }
  if first <= last {
    result.push((first, last))
  }
  result
}

///|
// Seed phase zero with gridlines in their upstream order. The same object is
// handed to the shared emitter, so gridlines precede fills without extra USEs.
fn XlsxPrintRegions::sink(
  self : XlsxPrintRegions,
  used_row : Int32,
  used_column : Int32,
  merges : Array[@sheet.GridMergeRegion],
) -> @sheet.GridRegionSink raise {
  let paths : Map[Int32, (Array[Byte], Array[Double])] = Map([])
  let objects : Map[Int32, @core.ObjectBuilder] = Map([])
  let line = fn(x0 : Double, y0 : Double, x1 : Double, y1 : Double) {
    if x0 == x1 && y0 == y1 {
      return
    }
    for
      region in self.targets(
        Double::min(x0, x1) - 0.375,
        Double::min(y0, y1) - 0.375,
        Double::max(x0, x1) + 0.375,
        Double::max(y0, y1) + 0.375,
      ) {
      if xlsx_print_clip_segment(
          x0,
          y0,
          x1,
          y1,
          region.x,
          region.y,
          region.width,
          region.height,
        )
        is Some((a, b, c, d)) {
        let (verbs, coordinates) = match paths.get(region.id) {
          Some(path) => path
          None => {
            let path : (Array[Byte], Array[Double]) = ([], [])
            paths[region.id] = path
            path
          }
        }
        verbs.push(0)
        verbs.push(1)
        coordinates.append([
          a - region.x,
          b - region.y,
          c - region.x,
          d - region.y,
        ])
      }
    }
  }
  if self.plan.setup.gridlines && used_row >= 0 && used_column >= 0 {
    for row in -1..<=used_row {
      if row >= 0 && self.plan.rows.at(row) == 0 {
        continue
      }
      let spans : Array[(Int32, Int32)] = []
      for merge in merges {
        if row >= merge.row_start && row < merge.row_end {
          spans.push((merge.column_start, merge.column_end))
        }
      }
      let y = self.plan.rows.pos(row + 1)
      for (a, b) in xlsx_print_gaps(used_column, spans) {
        line(self.plan.columns.pos(a), y, self.plan.columns.pos(b + 1), y)
      }
    }
    for column in -1..<=used_column {
      if column >= 0 && self.plan.columns.at(column) == 0 {
        continue
      }
      let spans : Array[(Int32, Int32)] = []
      for merge in merges {
        if column >= merge.column_start && column < merge.column_end {
          spans.push((merge.row_start, merge.row_end))
        }
      }
      let x = self.plan.columns.pos(column + 1)
      for (a, b) in xlsx_print_gaps(used_row, spans) {
        line(x, self.plan.rows.pos(a), x, self.plan.rows.pos(b + 1))
      }
    }
  }
  for region in self.regions {
    if paths.get(region.id) is Some((verbs, coordinates)) {
      let object = @core.ObjectBuilder::new()
      object.set_bbox(
        0.0F,
        0.0F,
        Float::from_double(region.width),
        Float::from_double(region.height),
      )
      object.line(0.375F, 0, 0, 10.0F)
      object.stroke_color(0x000000ffU)
      let path : @core.Path = { verbs: Bytes::from_array(verbs), coordinates, }
      object.stroke_path(object.add_path(@core.Inline(path)))
      objects[region.id] = object
    }
  }
  {
    targets: fn(x0, y0, x1, y1, _) {
      self
      .targets(x0, y0, x1, y1)
      .map(fn(r) {
        { id: r.id, x: r.x, y: r.y, width: r.width, height: r.height, }
      })
    },
    new_object: fn(region, phase) {
      if phase == 0 && objects.get(region.id) is Some(object) {
        (object, true)
      } else {
        let object = @core.ObjectBuilder::new()
        object.set_bbox(
          0.0F,
          0.0F,
          Float::from_double(region.width),
          Float::from_double(region.height),
        )
        (object, false)
      }
    },
    measure_only: false,
    initial_regions: self.regions
    .filter(r => objects.contains(r.id))
    .map(r => { id: r.id, x: r.x, y: r.y, width: r.width, height: r.height, }),
    output: [],
  }
}
