///|
/// Dark runs as `(x, y, width, height)` in module coordinates.
pub fn Symbol::rects(self : Symbol) -> Array[(Int32, Int32, Int32, Int32)] {
  let out : Array[(Int32, Int32, Int32, Int32)] = []
  let mut x = 0
  while x < self.width() {
    if !self.at(x, 0) {
      x += 1
      continue
    }
    let start = x
    while x < self.width() && self.at(x, 0) {
      x += 1
    }
    out.push((start, 0, x - start, 1))
  }
  out
}

///|
fn Symbol::module_width(
  self : Symbol,
  x : Float,
  y : Float,
  width : Float,
  height : Float,
) -> Float raise BarcodeError {
  if x.is_nan() ||
    x.is_inf() ||
    y.is_nan() ||
    y.is_inf() ||
    width.is_nan() ||
    width.is_inf() ||
    height.is_nan() ||
    height.is_inf() ||
    (x + width).is_nan() ||
    (x + width).is_inf() ||
    (y + height).is_nan() ||
    (y + height).is_inf() ||
    width < 0.0F ||
    height < 0.0F {
    raise BarcodeError("barcode: invalid drawing box")
  }
  let unit = width / Float::from_double(self.width().to_double())
  if width > 0.0F && unit == 0.0F {
    raise BarcodeError("barcode: module width underflows")
  }
  unit
}

///|
/// Convert dark modules to a BDF path within the requested finite box.
pub fn Symbol::path(
  self : Symbol,
  x : Float,
  y : Float,
  width : Float,
  height : Float,
) -> @core.Path raise BarcodeError {
  let unit = self.module_width(x, y, width, height)
  let verbs : Array[Byte] = []
  let coords : Array[Double] = []
  let has_text = !self.no_text &&
    (self.format == "ean13" || self.format == "ean8" || self.format == "upca" || self.format == "upce") &&
    width > 0.0F &&
    height > 0.0F
  let mut bar_height = height
  let mut digit_scale = 0.0F
  if has_text {
    let by_height = height * 0.22F / 750.0F
    let by_width = width /
      Float::from_double((self.text.length() * 620).to_double())
    digit_scale = Float::min(by_height, by_width)
    if digit_scale == 0.0F {
      raise BarcodeError("barcode: digit scale underflows")
    }
    bar_height -= digit_scale * 750.0F * 1.25F
  }
  for rect in self.rects() {
    verbs.push(5)
    let (left, _, span, _) = rect
    let px = x + Float::from_double(left.to_double()) * unit
    let w = Float::from_double(span.to_double()) * unit
    coords.push(px.to_double())
    coords.push(y.to_double())
    coords.push(w.to_double())
    coords.push(bar_height.to_double())
  }
  if digit_scale > 0.0F {
    let mut left = x +
      (
        width -
        Float::from_double((self.text.length() * 620).to_double()) * digit_scale
      ) /
      2.0F
    let baseline = y + height - 10.0F * digit_scale
    for ch in self.text {
      append_digit(
        verbs,
        coords,
        ch.to_int() - '0'.to_int(),
        left,
        baseline,
        digit_scale,
      )
      left += 620.0F * digit_scale
    }
  }
  { verbs: Bytes::from_array(verbs), coordinates: coords, }
}

///|
/// Build a black-on-transparent BDF object. The bounding box includes the
/// quiet zones. EAN/UPC include outlined digits unless `no_text` was set;
/// no font resource is needed. The bars encode the payload.
pub fn Symbol::object(
  self : Symbol,
  width : Float,
  height : Float,
) -> @core.ObjectBuilder raise {
  let path = self.path(0.0F, 0.0F, width, height)
  let object = @core.ObjectBuilder::new()
  object.fill_color(0x000000ffU)
  let index = object.add_path(@core.Inline(path))
  object.fill_path(index, 0)
  object.set_bbox(0.0F, 0.0F, width, height)
  object
}
