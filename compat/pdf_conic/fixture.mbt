///|
#export_name("conic_bdf")
pub fn conic_bdf(transformed : Bool) -> Bytes {
  let writer = @core.DocumentWriter::new()
  let object = @core.ObjectBuilder::new()
  let stops : Array[@core.ColorStop] = [
    { offset: 0.0, color: 0xff1400ffU.reinterpret_as_int(), },
    { offset: 0.5, color: 0x1450d8ffU.reinterpret_as_int(), },
    { offset: 1.0, color: 0x00fa4bffU.reinterpret_as_int(), },
  ]
  let paint = object.add_paint(
    @core.Gradient(
      2,
      if transformed {
        [0.75, 24.0, 24.0]
      } else {
        [0.0, 64.0, 64.0]
      },
      stops,
    ),
  )
  object.save()
  if transformed {
    // A quarter-turn and translation whose exact PDF CTM is known.
    object.transform(0.0F, 1.0F, -1.0F, 0.0F, 104.0F, 21.0F)
    let clip = object.add_path(
      @core.Inline({ verbs: b"\x05", coordinates: [4.0, 4.0, 40.0, 40.0], }),
    )
    try! object.clip_path(clip, 0)
  }
  try! object.fill_paint(paint)
  if transformed {
    let path = object.add_path(
      @core.Inline({
        verbs: b"\x00\x01\x02\x03\x04",
        coordinates: [
          0.0, 0.0, 48.0, 0.0, 50.0, 24.0, 48.0, 48.0, 32.0, 50.0, 16.0, 50.0, 0.0,
          48.0,
        ],
      }),
    )
    try! object.fill_path(path, 1)
  } else {
    object.fill_rect(4.0F, 4.0F, 120.0F, 120.0F)
  }
  object.restore()
  object.fill_color(0x010204ffU)
  object.fill_rect(0.0F, 0.0F, 3.0F, 3.0F)
  let hash = try! writer.add_part("obj", object.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("page"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(128.0),
          "h": Json::number(128.0),
          "layers": Json::array([
            Json::object({
              "role": Json::string("body"),
              "obj": Json::string(hash),
            }),
          ]),
        }),
      ]),
    }),
  )
  try! writer.write_single()
}

///|
#export_name("conic_pdf")
pub fn conic_pdf(input : Bytes) -> Bytes {
  (try! @pdf.write_bytes(input, @pdf.PdfOptions::new())).bytes
}
