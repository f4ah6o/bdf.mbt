///|
fn supplied_glyph(ch : Char) -> @formula_layout.Glyph? {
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
    let formula = @formula_layout.layout_object("x^2+y_1", 32.0, supplied_glyph)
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

///|
fn extended_glyph(ch : Char) -> @formula_layout.Glyph? {
  let (advance, x0, y0, x1, y1) = match ch {
    '+' | '-' | '=' | '\u2264' => (0.65, 0.05, -0.45, 0.55, -0.15)
    '(' | ')' | '[' | ']' | '|' | '\u2211' | '\u220f' | '\u222b' =>
      (0.70, 0.05, -0.75, 0.60, 0.20)
    'a'
    | 'b'
    | 'c'
    | 'd'
    | 'i'
    | 'n'
    | 'x'
    | 'y'
    | '0'
    | '1'
    | '3'
    | 'α'
    | 'β' => (0.625, 0.05, -0.60, 0.55, 0.0)
    _ => return None
  }
  // A point along the top edge records the code point without changing the ink.
  let marker_x = x0 + (x1 - x0) * (0.1 + ch.to_int().to_double() / 16384.0)
  Some({
    advance,
    outline: {
      verbs: b"\x00\x01\x01\x01\x01\x04",
      coordinates: [x0, y0, marker_x, y0, x1, y0, x1, y1, x0, y1],
    },
  })
}

///|
fn extended_page_of(hash : String) -> Json {
  Json::object({
    "w": Json::number(220.0),
    "h": Json::number(140.0),
    "layers": Json::array([
      Json::object({ "role": Json::string("body"), "obj": Json::string(hash) }),
    ]),
  })
}

///|
#export_name("formula_extended_fixture")
pub fn formula_extended_fixture() -> Bytes {
  try! ({
    let expressions = [
      ("\\frac{a+b}{c-d}", 32.0),
      ("\\sqrt[3]{x+1}", 32.0),
      ("\\sum_{i=1}^{n} i", 32.0),
      ("\\int_0^1 x", 32.0),
      ("\\left(\\frac{x}{y}\\right)", 32.0),
      ("-\\alpha \\le \\beta", 32.0),
      ("\\frac{a+b}{c-d}", 64.0),
      ("(x)", 32.0),
    ]
    let writer = @core.DocumentWriter::new()
    let pages : Array[Json] = []
    let raw_pages : Array[Json] = []
    for idx, spec in expressions {
      let (tex, size) = spec
      let formula = @formula_layout.layout_object(tex, size, extended_glyph)
      let hash = writer.add_part("obj", formula.bytes)
      raw_pages.push(extended_page_of(hash))
      if idx < 6 {
        let (x, y, w, h) = @core.decode_object(formula.bytes).bbox
        let page = @core.ObjectBuilder::new()
        let child = page.add_object(
          hash,
          (
            Float::from_double(x),
            Float::from_double(y),
            Float::from_double(w),
            Float::from_double(h),
          ),
        )
        page.use_object_at(child, 20.0F, 76.0F)
        pages.push(extended_page_of(writer.add_part("obj", page.encode())))
      }
    }
    writer.add_view(view_of("pages", pages))
    writer.add_view(view_of("raw", raw_pages))
    writer.write_single()
  })
}
