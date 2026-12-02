///|
// A page-region in sheet coordinates. Creation is lazy, in drawing encounter
// order, so repeated titles can share an object without retaining empty regions.
priv struct XlsxPrintRegion {
  id : Int32
  _key : String
  x : Double
  y : Double
  width : Double
  height : Double
}

///|
priv struct XlsxPrintRegions {
  plan : XlsxPrintPlan
  regions : Array[XlsxPrintRegion]
  keys : Map[String, Int32]
}

///|
fn XlsxPrintRegions::get(
  self : XlsxPrintRegions,
  key : String,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
) -> XlsxPrintRegion {
  match self.keys.get(key) {
    Some(index) => self.regions[index]
    None => {
      let region : XlsxPrintRegion = {
        id: self.regions.length(),
        _key: key,
        x,
        y,
        width,
        height,
      }
      self.keys[key] = region.id
      self.regions.push(region)
      region
    }
  }
}

///|
fn xlsx_print_bands_in(
  axis : XlsxPrintAxis,
  bands : Array[(Int32, Int32)],
  a : Double,
  b : Double,
) -> (Int32, Int32) {
  let mut low = 0
  let mut high = bands.length()
  while low < high {
    let mid = (low + high) / 2
    if axis.pos(bands[mid].1) > a {
      high = mid
    } else {
      low = mid + 1
    }
  }
  let first = low
  low = 0
  high = bands.length()
  while low < high {
    let mid = (low + high) / 2
    if axis.pos(bands[mid].0) >= b {
      high = mid
    } else {
      low = mid + 1
    }
  }
  (first, Int32::max(first, low))
}

///|
fn XlsxPrintRegions::targets(
  self : XlsxPrintRegions,
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
) -> Array[XlsxPrintRegion] {
  let out : Array[XlsxPrintRegion] = []
  if !(x0 < x1 && y0 < y1) {
    return out
  }
  let p = self.plan
  let (tx0, tx1) = match p.names.title_columns {
    Some((a, b)) => (p.columns.pos(a), p.columns.pos(b + 1))
    None => (0.0, 0.0)
  }
  let (ty0, ty1) = match p.names.title_rows {
    Some((a, b)) => (p.rows.pos(a), p.rows.pos(b + 1))
    None => (0.0, 0.0)
  }
  let in_rows = p.names.title_rows is Some(_) && y0 < ty1 && y1 > ty0
  let in_columns = p.names.title_columns is Some(_) && x0 < tx1 && x1 > tx0
  let mut corner = false
  for a, area in p.areas {
    let row_titles = area.rows.iter().any(b => p.row_titles(b.0))
    let col_titles = match p.names.title_columns {
      Some((_, end)) => area.columns.last().unwrap().0 > end
      None => false
    }
    corner = corner || (row_titles && col_titles)
    let in_x = x0 < p.columns.pos(area.columns.last().unwrap().1) &&
      x1 > p.columns.pos(area.columns[0].0)
    let in_y = y0 < p.rows.pos(area.rows.last().unwrap().1) &&
      y1 > p.rows.pos(area.rows[0].0)
    if !((in_x && in_y) ||
      (in_x && in_rows && row_titles) ||
      (in_y && in_columns && col_titles)) {
      continue
    }
    let (i0, i1) = xlsx_print_bands_in(p.rows, area.rows, y0, y1)
    let (j0, j1) = xlsx_print_bands_in(p.columns, area.columns, x0, x1)
    for i in i0..<i1 {
      for j in j0..<j1 {
        let x = p.columns.pos(area.columns[j].0)
        let y = p.rows.pos(area.rows[i].0)
        let w = p.columns.pos(area.columns[j].1) - x
        let h = p.rows.pos(area.rows[i].1) - y
        if w > 0 && h > 0 {
          out.push(self.get("a\{a}:b:\{i}:\{j}", x, y, w, h))
        }
      }
    }
    if in_rows && row_titles {
      for j in j0..<j1 {
        let x = p.columns.pos(area.columns[j].0)
        let w = p.columns.pos(area.columns[j].1) - x
        if w > 0 && ty1 > ty0 {
          out.push(self.get("a\{a}:t:\{j}", x, ty0, w, ty1 - ty0))
        }
      }
    }
    if in_columns && col_titles {
      for i in i0..<i1 {
        let y = p.rows.pos(area.rows[i].0)
        let h = p.rows.pos(area.rows[i].1) - y
        if tx1 > tx0 && h > 0 {
          out.push(self.get("a\{a}:l:\{i}", tx0, y, tx1 - tx0, h))
        }
      }
    }
  }
  if in_rows && in_columns && corner && tx1 > tx0 && ty1 > ty0 {
    out.push(self.get("corner", tx0, ty0, tx1 - tx0, ty1 - ty0))
  }
  out
}

///|
// Borders on a region edge must remain whole; do not use a clipping rectangle
// around the border layer, which would discard half of its stroke.
fn xlsx_print_clip_segment(
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> (Double, Double, Double, Double)? {
  let dx = x1 - x0
  let dy = y1 - y0
  let mut t0 = 0.0
  let mut t1 = 1.0
  for
    (pk, qk) in [
      (-dx, x0 - x),
      (dx, x + w - x0),
      (-dy, y0 - y),
      (dy, y + h - y0),
    ] {
    if pk == 0 {
      if qk < 0 {
        return None
      }
    } else if pk < 0 {
      t0 = Double::max(t0, qk / pk)
    } else {
      t1 = Double::min(t1, qk / pk)
    }
  }
  if t0 > t1 {
    None
  } else {
    Some((x0 + t0 * dx, y0 + t0 * dy, x0 + t1 * dx, y0 + t1 * dy))
  }
}
