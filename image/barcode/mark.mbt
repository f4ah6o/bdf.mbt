///|
// The drawing only contains bars for EAN/UPC, so its mark must say that
// human-readable digits are absent even though upstream normally includes them.
fn Symbol::mark_payload(
  self : Symbol,
  x : Float,
  y : Float,
  width : Float,
  height : Float,
) -> String {
  let fields : Map[String, Json] = Map([])
  fields["kind"] = Json::string(self.format)
  fields["text"] = Json::string(self.text)
  if self.level != "" {
    fields["level"] = Json::string(self.level)
  }
  if self.quiet != 0 {
    fields["quiet"] = Json::number(
      (if self.quiet < 0 { -1 } else { self.quiet }).to_double(),
    )
  }
  if self.no_text {
    fields["noText"] = Json::boolean(true)
  }
  fields["box"] = Json::array([
    Json::number(x.to_double()),
    Json::number(y.to_double()),
    Json::number(width.to_double()),
    Json::number(height.to_double()),
  ])
  Json::object(fields).stringify()
}

///|
/// Create a BARCODE mark payload for a nonempty finite drawing box. Its text
/// is encoded in plain JSON; it may contain sensitive data.
pub fn Symbol::mark(
  self : Symbol,
  x : Float,
  y : Float,
  width : Float,
  height : Float,
) -> String raise BarcodeError {
  if width <= 0.0F || height <= 0.0F {
    raise BarcodeError("barcode: mark requires a nonempty drawing box")
  }
  ignore(self.module_width(x, y, width, height))
  let payload = self.mark_payload(x, y, width, height)
  mark_check_size(payload)
  payload
}

///|
/// Add the BARCODE mark followed by the filled bar path, using the object's
/// current fill color. Reject an invalid box before changing the object.
pub fn Symbol::fill(
  self : Symbol,
  object : @core.ObjectBuilder,
  x : Float,
  y : Float,
  width : Float,
  height : Float,
) -> Unit raise {
  if width <= 0.0F || height <= 0.0F {
    raise BarcodeError("barcode: mark requires a nonempty drawing box")
  }
  ignore(self.module_width(x, y, width, height))
  let payload = self.mark_payload(x, y, width, height)
  mark_check_size(payload)
  let path = self.path(x, y, width, height)
  object.mark(@core.MARK_BARCODE, payload)
  let index = object.add_path(@core.Inline(path))
  object.fill_path(index, 0)
}
