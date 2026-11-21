///|
fn supplied_glyph(ch : Char) -> @formula.Glyph? {
  let (x, y, width, height) = match ch {
    'x' => (0.0, -0.5, 0.5, 0.5)
    '2' => (0.0, -0.5, 0.5, 0.5)
    '+' => (0.125, -0.375, 0.25, 0.125)
    'y' => (0.0, -0.5, 0.5, 0.5)
    '1' => (0.0, -0.5, 0.25, 0.5)
    _ => return None
  }
  Some({
    advance: 0.625,
    outline: {
      verbs: b"\x00\x01\x01\x01\x04",
      coordinates: [x, y, x + width, y, x + width, y + height, x, y + height],
    },
  })
}

///|
fn page_of(hash : String) -> Json {
  Json::object({
    "w": Json::number(180.0),
    "h": Json::number(132.0),
    "layers": Json::array([
      Json::object({ "role": Json::string("body"), "obj": Json::string(hash) }),
    ]),
  })
}

///|
fn view_of(id : String, pages : Array[Json]) -> Json {
  Json::object({
    "id": Json::string(id),
    "kind": Json::string("fixed"),
    "pages": Json::array(pages),
  })
}

///|
// A fixed page clips negative page Y, so the standalone viewing page places
// the *unchanged* baseline-relative object inside the page with one USE_AT.
// The raw view also references the object directly, for independent readback.
#export_name("formula_fixture")
pub fn formula_fixture() -> Bytes {
  try! ({
    let formula = @formula.layout_object("x^2+y_1", 32.0, supplied_glyph)
    let writer = @core.DocumentWriter::new()
    let hash = writer.add_part("obj", formula.bytes)
    let (x, y, w, h) = @core.decode_object(formula.bytes).bbox
    let bounds = (
      Float::from_double(x),
      Float::from_double(y),
      Float::from_double(w),
      Float::from_double(h),
    )
    let first = @core.ObjectBuilder::new()
    let first_child = first.add_object(hash, bounds)
    first.use_object_at(first_child, 20.0F, 44.0F)
    let second = @core.ObjectBuilder::new()
    let second_child = second.add_object(hash, bounds)
    second.use_object_at(second_child, 50.0F, 100.0F)
    let pages = [
      page_of(writer.add_part("obj", first.encode())),
      page_of(writer.add_part("obj", second.encode())),
    ]
    writer.add_view(view_of("pages", pages))
    writer.add_view(view_of("raw", [page_of(hash)]))
    writer.write_single()
  })
}
