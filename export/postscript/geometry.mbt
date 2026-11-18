// Canvas path semantics ported from pinned vector/internal/export/pen.go (MIT).

///|
struct PsPen {
  out : StringBuilder
  mut x : Double
  mut y : Double
  mut sx : Double
  mut sy : Double
  mut has : Bool
  mut moved : Bool
}

///|
fn PsPen::new() -> PsPen {
  { out: StringBuilder(), x: 0, y: 0, sx: 0, sy: 0, has: false, moved: false, }
}

///|
fn PsPen::move(self : PsPen, x : Double, y : Double) -> Unit {
  self.x = x
  self.y = y
  self.sx = x
  self.sy = y
  self.has = true
  self.moved = false
}

///|
fn PsPen::begin(self : PsPen) -> Unit raise {
  if !self.moved {
    self.out.write_string(ps_numbers([self.sx, self.sy]) + " m\n")
    self.moved = true
  }
}

///|
fn PsPen::line(self : PsPen, x : Double, y : Double) -> Unit raise {
  if !self.has {
    self.move(x, y)
    return
  }
  self.begin()
  self.out.write_string(ps_numbers([x, y]) + " l\n")
  self.x = x
  self.y = y
}

///|
fn PsPen::cube(
  self : PsPen,
  a : Double,
  b : Double,
  c : Double,
  d : Double,
  x : Double,
  y : Double,
) -> Unit raise {
  if !self.has {
    self.move(a, b)
  }
  self.begin()
  self.out.write_string(ps_numbers([a, b, c, d, x, y]) + " c\n")
  self.x = x
  self.y = y
}

///|
fn PsPen::close(self : PsPen) -> Unit {
  if self.has {
    if self.moved {
      self.out.write_string("h\n")
    }
    self.x = self.sx
    self.y = self.sy
    self.moved = false
  }
}

///|
fn PsPen::rect(
  self : PsPen,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit raise {
  self.move(x, y)
  self.line(x + w, y)
  self.line(x + w, y + h)
  self.line(x, y + h)
  self.close()
  self.move(x, y)
}

///|
fn PsPen::ellipse(
  self : PsPen,
  cx : Double,
  cy : Double,
  rx : Double,
  ry : Double,
  rot : Double,
  a0 : Double,
  a1 : Double,
  ccw : Bool,
) -> Unit raise {
  if rx < 0 || ry < 0 {
    raise Invalid("negative ellipse radius")
  }
  let tau = 6.283185307179586
  let mut sweep = 0.0
  if !ccw {
    if a1 - a0 >= tau {
      sweep = tau
    } else {
      sweep = (a1 - a0) % tau
      if sweep < 0 {
        sweep += tau
      }
    }
  } else if a0 - a1 >= tau {
    sweep = -tau
  } else {
    sweep = -((a0 - a1) % tau)
    if sweep > 0 {
      sweep -= tau
    }
  }
  let sin = @math.sin(rot)
  let cos = @math.cos(rot)
  let tr = fn(x : Double, y : Double) {
    (cx + rx * x * cos - ry * y * sin, cy + rx * x * sin + ry * y * cos)
  }
  let (sx, sy) = tr(@math.cos(a0), @math.sin(a0))
  if self.has {
    self.line(sx, sy)
  } else {
    self.move(sx, sy)
  }
  if sweep == 0 || rx == 0 || ry == 0 {
    let (x, y) = tr(@math.cos(a0 + sweep), @math.sin(a0 + sweep))
    self.line(x, y)
    return
  }
  let n = (sweep.abs() / 1.5707963267948966).ceil().to_int()
  let step = sweep / n.to_double()
  let k = 4.0 / 3.0 * @math.tan(step / 4.0)
  for i in 0..<n {
    let a = a0 + i.to_double() * step
    let b = a + step
    let sa = @math.sin(a)
    let ca = @math.cos(a)
    let sb = @math.sin(b)
    let cb = @math.cos(b)
    let (a, b) = tr(ca - k * sa, sa + k * ca)
    let (c, d) = tr(cb + k * sb, sb - k * cb)
    let (x, y) = tr(cb, sb)
    self.cube(a, b, c, d, x, y)
  }
}

///|
fn PsPen::arc_to(
  self : PsPen,
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  r : Double,
) -> Unit raise {
  if r < 0 {
    raise Invalid("negative arc radius")
  }
  if !self.has {
    self.move(x1, y1)
  }
  let ax = self.x - x1
  let ay = self.y - y1
  let bx = x2 - x1
  let by = y2 - y1
  let la = (ax * ax + ay * ay).sqrt()
  let lb = (bx * bx + by * by).sqrt()
  let cross = ax * by - ay * bx
  if la == 0 || lb == 0 || r == 0 || cross.abs() < 1.0e-12 * la * lb {
    self.line(x1, y1)
    return
  }
  let theta = @math.acos(
    ps_max(-1.0, ps_min(1.0, (ax * bx + ay * by) / (la * lb))),
  )
  let d = r / @math.tan(theta / 2)
  let tx = x1 + ax / la * d
  let ty = y1 + ay / la * d
  let ux = x1 + bx / lb * d
  let uy = y1 + by / lb * d
  let bix = ax / la + bx / lb
  let biy = ay / la + by / lb
  let bl = (bix * bix + biy * biy).sqrt()
  let h = r / @math.sin(theta / 2)
  let cx = x1 + bix / bl * h
  let cy = y1 + biy / bl * h
  self.line(tx, ty)
  self.ellipse(
    cx,
    cy,
    r,
    r,
    0,
    @math.atan2(ty - cy, tx - cx),
    @math.atan2(uy - cy, ux - cx),
    cross > 0,
  )
}

///|
fn PsPen::round_rect(
  self : PsPen,
  x0 : Double,
  y0 : Double,
  w0 : Double,
  h0 : Double,
  r0 : Double,
) -> Unit raise {
  let x = if w0 < 0 { x0 + w0 } else { x0 }
  let y = if h0 < 0 { y0 + h0 } else { y0 }
  let w = w0.abs()
  let h = h0.abs()
  let r = ps_max(0.0, ps_min(r0, ps_min(w, h) / 2))
  let pi = 3.141592653589793
  if r == 0 {
    self.rect(x, y, w, h)
    return
  }
  self.move(x + r, y)
  self.line(x + w - r, y)
  self.ellipse(x + w - r, y + r, r, r, 0, -pi / 2, 0, false)
  self.line(x + w, y + h - r)
  self.ellipse(x + w - r, y + h - r, r, r, 0, 0, pi / 2, false)
  self.line(x + r, y + h)
  self.ellipse(x + r, y + h - r, r, r, 0, pi / 2, pi, false)
  self.line(x, y + r)
  self.ellipse(x + r, y + r, r, r, 0, pi, 3 * pi / 2, false)
  self.close()
  self.move(x, y)
}

///|
fn ps_path(path : @core.Path) -> String raise {
  if path.verbs.length() > 65536 || path.coordinates.length() > 524288 {
    raise Limit("path size")
  }
  for x in path.coordinates {
    ignore(ps_num(x))
  }
  let p = PsPen::new()
  let a = path.coordinates
  let mut i = 0
  let sizes = [2, 2, 4, 6, 0, 4, 8, 5, 5]
  for byte in path.verbs {
    let v = byte.to_int()
    if v >= sizes.length() || sizes[v] > a.length() - i {
      raise Invalid("path coordinates")
    }
    match v {
      0 => p.move(a[i], a[i + 1])
      1 => p.line(a[i], a[i + 1])
      2 => {
        if !p.has {
          p.move(a[i], a[i + 1])
        }
        p.cube(
          p.x + 2.0 / 3 * (a[i] - p.x),
          p.y + 2.0 / 3 * (a[i + 1] - p.y),
          a[i + 2] + 2.0 / 3 * (a[i] - a[i + 2]),
          a[i + 3] + 2.0 / 3 * (a[i + 1] - a[i + 3]),
          a[i + 2],
          a[i + 3],
        )
      }
      3 => p.cube(a[i], a[i + 1], a[i + 2], a[i + 3], a[i + 4], a[i + 5])
      4 => p.close()
      5 => p.rect(a[i], a[i + 1], a[i + 2], a[i + 3])
      6 =>
        p.ellipse(
          a[i],
          a[i + 1],
          a[i + 2],
          a[i + 3],
          a[i + 4],
          a[i + 5],
          a[i + 6],
          a[i + 7] != 0,
        )
      7 => p.arc_to(a[i], a[i + 1], a[i + 2], a[i + 3], a[i + 4])
      8 => p.round_rect(a[i], a[i + 1], a[i + 2], a[i + 3], a[i + 4])
      _ => raise Invalid("path verb")
    }
    i += sizes[v]
  }
  if i != a.length() {
    raise Invalid("extra path coordinates")
  }
  p.out.to_string()
}

///|
fn ps_max(a : Double, b : Double) -> Double {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn ps_min(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}
