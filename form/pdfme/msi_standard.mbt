///|
const PDFME_MSI_STANDARD_MAX : Int = 256

///|
fn pdfme_msi_finite(n : Float) -> Bool {
  !n.is_nan() && !n.is_inf()
}

///|
fn FieldPainter::draw_msi_standard(
  self : FieldPainter,
  value : String,
  x : Float,
  y_top : Float,
  width : Float,
  height : Float,
) -> Unit raise PdfmeError {
  if value.is_empty() {
    return
  }
  if value.length() > PDFME_MSI_STANDARD_MAX {
    raise PdfmeError("pdfme: standard MSI takes at most 256 ASCII digits")
  }
  let symbol = @barcode.encode("msi", value, quiet=0) catch {
    _ => raise PdfmeError("pdfme: standard MSI takes ASCII digits only")
  }
  let invalid_geometry = "pdfme: standard MSI field cannot represent distinct modules"
  let y = y_top - height
  if !pdfme_msi_finite(x) ||
    !pdfme_msi_finite(y_top) ||
    !pdfme_msi_finite(y) ||
    !pdfme_msi_finite(width) ||
    !pdfme_msi_finite(height) ||
    width <= 0.0 ||
    height <= 0.0 ||
    y >= y_top ||
    y + height <= y ||
    !pdfme_msi_finite(y + height) {
    raise PdfmeError(invalid_geometry)
  }
  let modules = symbol.width()
  let origin = x.to_double()
  let span = width.to_double()
  let edges = Array::makei(modules + 1, i => {
    Float::from_double(origin + span * i.to_double() / modules.to_double())
  })
  for i in 1..=modules {
    if !pdfme_msi_finite(edges[i]) || edges[i] <= edges[i - 1] {
      raise PdfmeError(invalid_geometry)
    }
  }
  let right = origin + span
  // Validate the actual BDF origin and Float width operands, not a Float
  // width alone: the renderer adds them after decoding to Double.
  let bars : Array[(Float, Float)] = []
  let rows = symbol.rects()
  for i, (start, _, columns, _) in rows {
    let finish = start + columns
    let left = edges[start]
    let right_edge = edges[finish].to_double()
    let width = Float::from_double(right_edge - left.to_double())
    let drawn_right = left.to_double() + width.to_double()
    if width <= 0.0 ||
      !pdfme_msi_finite(width) ||
      drawn_right != right_edge ||
      (i == 0 && left.to_double() <= origin) ||
      (i + 1 == rows.length() && drawn_right >= right) {
      raise PdfmeError(invalid_geometry)
    }
    bars.push((left, width))
  }
  // The opt-in mode is intentionally black on opaque white with no border.
  // Styling that would compromise either quiet margin is not inherited.
  self.builder.save()
  self.builder.alpha(1.0)
  self.builder.fill_color(0xffffffff)
  self.builder.fill_rect(x, y, width, height)
  self.builder.fill_color(0x000000ff)
  for (left, width) in bars {
    self.builder.fill_rect(left, y, width, height)
  }
  self.builder.restore()
}
