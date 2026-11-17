///|
fn make_jpeg_document(data : Bytes, kind : Int32) -> @pdf.PdfResult {
  let writer = @core.DocumentWriter::new()
  let object = @core.ObjectBuilder::new()
  let hash = if kind == 9 { "0123456789abcdef0123456789abcdef" } else { try! writer.add_part("img", data) }
  let index = object.add_image(hash)
  object.smoothing(false, 0)
  object.save()
  if kind == 5 { object.transform(0.0F, 1.0F, -1.0F, 0.0F, 80.0F, 0.0F) }
  if kind == 6 { object.alpha(0.5F) }
  if kind == 1 {
    try! object.image_sub(index, 8.0F, 0.0F, 8.0F, 8.0F, 20.0F, 20.0F, 40.0F, 40.0F)
  } else if kind == 2 {
    try! object.image(index, 60.0F, 20.0F, -40.0F, 40.0F)
  } else if kind == 3 {
    try! object.image_sub(index, 16.0F, 0.0F, -16.0F, 16.0F, 20.0F, 20.0F, 40.0F, 40.0F)
  } else if kind == 4 {
    try! object.image_sub(index, -8.0F, -8.0F, 16.0F, 16.0F, 20.0F, 20.0F, 40.0F, 40.0F)
  } else if kind == 8 {
    try! object.image(index, 20.0F, 60.0F, 40.0F, -40.0F)
  } else if kind == 10 {
    try! object.image_sub(index, 0.0F, 0.0F, 16.0F, 0.0F, 20.0F, 20.0F, 40.0F, 40.0F)
  } else {
    try! object.image(index, 20.0F, 20.0F, 40.0F, 40.0F)
  }
  object.restore()
  object.fill_color(0x00ff00ffU)
  object.fill_rect(0.0F, 0.0F, 10.0F, 10.0F)
  if kind == 7 { object.smoothing(true, 0); try! object.image(index, 70.0F, 70.0F, 20.0F, 20.0F) }
  let obj_hash = try! writer.add_part("obj", object.encode())
  let page = Json::object({"w": Json::number(100.0), "h": Json::number(100.0), "layers": Json::array([Json::object({"role": Json::string("body"), "obj": Json::string(obj_hash)})])})
  writer.add_view(Json::object({"id": Json::string("page"), "kind": Json::string("fixed"), "pages": Json::array(if kind == 7 { [page, page] } else { [page] })}))
  try! @pdf.write_bytes(writer.write_single(), @pdf.PdfOptions::new())
}
///|
#export_name("jpeg_pdf")
pub fn jpeg_pdf(data : Bytes, kind : Int32) -> Bytes { make_jpeg_document(data, kind).bytes }
///|
#export_name("jpeg_warnings")
pub fn jpeg_warnings(data : Bytes, kind : Int32) -> String { make_jpeg_document(data, kind).warnings.join("\n") }
///|
fn make_jpeg_extra(a : Bytes, b : Bytes, kind : Int32) -> @pdf.PdfResult {
  let writer = @core.DocumentWriter::new()
  let object = @core.ObjectBuilder::new()
  let ah = try! writer.add_part("img", a)
  let bh = try! writer.add_part("img", b)
  let ai = object.add_image(ah)
  let bi = object.add_image(bh)
  if kind == 20 {
    try! object.image(ai, 20.0F, 20.0F, 40.0F, 40.0F)
  } else if kind == 21 {
    object.save()
    object.smoothing(false, 0)
    try! object.image(ai, 20.0F, 20.0F, 40.0F, 40.0F)
    object.restore()
    try! object.image(bi, 70.0F, 20.0F, 20.0F, 40.0F)
  } else {
    let child = @core.ObjectBuilder::new()
    child.smoothing(false, 0)
    child.alpha(0.5F)
    let ci = child.add_image(ah)
    try! child.image(ci, if kind == 22 { 20.0F } else { 0.0F }, 20.0F, 40.0F, 40.0F)
    let ch = try! writer.add_part("obj", child.encode())
    let oi = object.add_object(ch, (0.0F, 20.0F, 60.0F, 40.0F))
    if kind == 22 { try! object.use_object(oi) } else { try! object.use_object_at(oi, 20.0F, 0.0F) }
    try! object.image(bi, 70.0F, 20.0F, 20.0F, 40.0F)
  }
  object.fill_color(0x00ff00ffU)
  object.fill_rect(0.0F, 0.0F, 10.0F, 10.0F)
  let oh = try! writer.add_part("obj", object.encode())
  writer.add_view(Json::object({"id": Json::string("page"), "kind": Json::string("fixed"), "pages": Json::array([Json::object({"w": Json::number(100.0), "h": Json::number(100.0), "layers": Json::array([Json::object({"role": Json::string("body"), "obj": Json::string(oh)})])})])}))
  try! @pdf.write_bytes(writer.write_single(), @pdf.PdfOptions::new())
}
///|
#export_name("jpeg_extra_pdf")
pub fn jpeg_extra_pdf(a : Bytes, b : Bytes, kind : Int32) -> Bytes { make_jpeg_extra(a,b,kind).bytes }
///|
#export_name("jpeg_extra_warnings")
pub fn jpeg_extra_warnings(a : Bytes, b : Bytes, kind : Int32) -> String { make_jpeg_extra(a,b,kind).warnings.join("\n") }
