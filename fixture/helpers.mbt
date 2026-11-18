///|
fn n(x : Double) -> Json {
  Json::number(x)
}

///|
fn s(x : String) -> Json {
  Json::string(x)
}

///|
fn f(x : Int32) -> Float {
  Float::from_double(x.to_double())
}

///|
fn add(writer : @core.DocumentWriter, b : @core.ObjectBuilder) -> String raise {
  writer.add_part("obj", b.encode())
}

///|
fn path(
  b : @core.ObjectBuilder,
  verbs : Bytes,
  coords : Array[Double],
) -> Int32 {
  b.add_path(@core.Inline({ verbs, coordinates: coords, }))
}

///|
fn circle(b : @core.ObjectBuilder, x : Double, y : Double, r : Double) -> Int32 {
  path(b, b"\x06", [x, y, r, r, 0, 0, 6.2831855, 0])
}

///|
fn layer(role : String, hash : String) -> Json {
  Json::object({ "role": s(role), "obj": s(hash) })
}

///|
fn page(w : Double, h : Double, layers : Array[Json]) -> Json {
  Json::object({ "w": n(w), "h": n(h), "layers": Json::array(layers) })
}

///|
fn checker_png() -> Bytes raise {
  let data : Array[Byte] = []
  for y in 0..<64 {
    for x in 0..<64 {
      let dark = (x / 8 + y / 8) % 2 == 0
      data.push((if dark { 255 * x / 64 / 2 } else { 255 * x / 64 }).to_byte())
      data.push((if dark { 255 * y / 64 / 2 } else { 255 * y / 64 }).to_byte())
      data.push((if dark { 90 } else { 160 }).to_byte())
      data.push(255)
    }
  }
  @raster.encode_png(64, 64, Bytes::from_array(data))
}

///|
fn icon(
  writer : @core.DocumentWriter,
) -> (String, (Float, Float, Float, Float)) raise {
  let b = @core.ObjectBuilder::new()
  let verbs : Array[Byte] = []
  let coords : Array[Double] = []
  for i in 0..<10 {
    let r : Float = if i % 2 == 1 { 5 } else { 12 }
    let a = i.to_double() * @math.PI / 5
    let x = 12.0F + r * Float::from_double(@math.sin(a))
    let y = 12.0F - r * Float::from_double(@math.cos(a))
    verbs.push(if i == 0 { 0 } else { 1 })
    coords.push(x.to_double())
    coords.push(y.to_double())
  }
  verbs.push(4)
  let p = path(b, Bytes::from_array(verbs), coords)
  b.fill_color(0xf5a623ff)
  b.fill_path(p, 0)
  b.stroke_color(0x7a4a00ff)
  b.line(1, 1, 1, 10)
  b.stroke_path(p)
  (add(writer, b), b.bbox())
}
