///|
/// Bitmap-less BITBLT/STRETCHBLT uses a raster operation, not a GDI
/// Rectangle: it must never stroke with the current pen. Supported ROPs
/// follow the pinned ezpzxdw pattern_rect contract; other ROPs are explicit.
fn Gdi::emf_pattern_rect(
  self : Gdi,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  rop : Int,
) -> Unit {
  let color = match rop {
    0x000042 => 0x000000ffU
    0xff0062 => 0xffffffffU
    0xf00021 | 0xa000c9 | 0xfa0089 | 0x5a0049 => {
      if self.state.brush_null { return }
      if self.state.brush_hatch >= 0 {
        self.warn("metafile hatch brushes are approximated")
      }
      self.state.brush_color
    }
    _ => {
      self.warn("metafile bitmap-less raster operation is not supported: " + rop.to_string())
      return
    }
  }
  if rop == 0xa000c9 && color == 0xffffffffU { return }
  let m = self.matrix()
  let (ax, ay) = m.apply(x, y)
  let (bx, by) = m.apply(x + width, y)
  let (cx, cy) = m.apply(x + width, y + height)
  let (dx, dy) = m.apply(x, y + height)
  let index = self.object.add_path(@core.Inline({
    verbs: b"\x00\x01\x01\x01\x04",
    coordinates: [ax, ay, bx, by, cx, cy, dx, dy],
  }))
  self.object.fill_color(color)
  self.object.fill_path(index, 1) catch {
    error => self.warn("a metafile raster rectangle could not be filled: " + error.to_string())
  }
}
