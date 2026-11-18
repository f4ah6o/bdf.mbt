///|
fn make_png_document(data : Bytes, kind : Int32) -> @pdf.PdfResult {
  let writer = @core.DocumentWriter::new()
  let object = @core.ObjectBuilder::new()
  let hash = if kind == 9 { "0123456789abcdef0123456789abcdef" } else { try! writer.add_part("img", data) }
  let index = object.add_image(hash)
  object.smoothing(false, 0)
  if kind == 6 { object.fill_color(0xffff00ffU); object.fill_rect(20.0F, 20.0F, 40.0F, 40.0F) }
  object.save()
  if kind == 5 { object.transform(0.0F, 1.0F, -1.0F, 0.0F, 80.0F, 0.0F) }
  if kind == 6 { object.alpha(0.5F) }
  if kind == 1 {
    try! object.image_sub(index, 4.0F, 0.0F, 4.0F, 4.0F, 20.0F, 20.0F, 40.0F, 40.0F)
  } else if kind == 2 {
    try! object.image(index, 60.0F, 20.0F, -40.0F, 40.0F)
  } else if kind == 3 {
    try! object.image_sub(index, 8.0F, 0.0F, -8.0F, 8.0F, 20.0F, 20.0F, 40.0F, 40.0F)
  } else if kind == 4 {
    try! object.image_sub(index, -4.0F, -4.0F, 8.0F, 8.0F, 20.0F, 20.0F, 40.0F, 40.0F)
  } else if kind == 8 {
    try! object.image(index, 20.0F, 60.0F, 40.0F, -40.0F)
  } else if kind == 10 {
    try! object.image_sub(index, 0.0F, 0.0F, 8.0F, 0.0F, 20.0F, 20.0F, 40.0F, 40.0F)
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
#export_name("png_pdf")
pub fn png_pdf(data : Bytes, kind : Int32) -> Bytes { make_png_document(data, kind).bytes }
///|
#export_name("png_warnings")
pub fn png_warnings(data : Bytes, kind : Int32) -> String { make_png_document(data, kind).warnings.join("\n") }
