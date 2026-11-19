///|
fn group_clear_document(mode : String, clear~ : Bool = true) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let body = @core.ObjectBuilder::new()
  body.fill_color(0x0000ffffU)
  body.fill_rect(0.0F, 0.0F, 100.0F, 100.0F)
  let grouped = mode != "plain" && mode != "save" && mode != "mask"
  if grouped {
    body.group_begin(1.0F, 0, 0.0F, 0.0F, 100.0F, 100.0F)
  }
  if mode == "nested" || mode == "nested-restored" {
    body.group_begin(1.0F, 0, 0.0F, 0.0F, 100.0F, 100.0F)
  }
  if mode == "nested-restored" {
    body.group_end()
  }
  if mode == "save" || mode == "group-save" {
    body.save()
  }
  if mode == "mask" || mode == "group-mask" {
    body.mask_begin(0, 0, b"")
  }
  if mode == "child" || mode == "childat" {
    let child = @core.ObjectBuilder::new()
    if clear {
      child.clear_rect(10.0F, 10.0F, 20.0F, 20.0F)
    }
    child.fill_color(0xff0000ffU)
    child.fill_rect(40.0F, 40.0F, 10.0F, 10.0F)
    let hash = writer.add_part("obj", child.encode())
    let index = body.add_object(hash, (0.0F, 0.0F, 100.0F, 100.0F))
    if mode == "childat" {
      body.use_object_at(index, 3.0F, 4.0F)
    } else {
      body.use_object(index)
    }
  } else if clear {
    body.clear_rect(10.0F, 10.0F, 20.0F, 20.0F)
  }
  if mode == "mask" || mode == "group-mask" {
    body.mask_end()
  }
  if mode == "save" || mode == "group-save" {
    body.restore()
  }
  if mode == "nested" {
    body.group_end()
  }
  if grouped {
    body.group_end()
  }
  // The clear after all scoped groups must still paint white.
  body.clear_rect(70.0F, 70.0F, 10.0F, 10.0F)
  body.fill_color(0x00ff00ffU)
  body.fill_rect(80.0F, 10.0F, 10.0F, 10.0F)
  let hash = writer.add_part("obj", body.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("page"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(100.0),
          "h": Json::number(100.0),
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
  writer.write_single()
}

///|
test "PDF grouped clear rect is omitted with warning and preserves postgroup clear" {
  for
    mode in [
      "group", "nested", "nested-restored", "group-save", "child", "childat",
    ] {
    let result = write_bytes(group_clear_document(mode), PdfOptions::new())
    let control = write_bytes(
      group_clear_document(mode, clear=false),
      PdfOptions::new(),
    )
    assert_eq(result.bytes, control.bytes)
    assert_eq(result.warnings, ["CLEAR_RECT in a group is not applied"])
    assert_eq(control.warnings, [])
    assert_true(result.bytes.to_string().contains("70 70 10 10 re f"))
  }
}

///|
test "PDF ordinary save and existing mask skipping are not groups" {
  for mode in ["plain", "save"] {
    let result = write_bytes(group_clear_document(mode), PdfOptions::new())
    assert_eq(result.warnings, [])
    assert_true(result.bytes.to_string().contains("10 10 20 20 re f"))
    assert_true(result.bytes.to_string().contains("70 70 10 10 re f"))
  }
  let masked = write_bytes(group_clear_document("mask"), PdfOptions::new())
  let control = write_bytes(
    group_clear_document("mask", clear=false),
    PdfOptions::new(),
  )
  assert_eq(masked.bytes, control.bytes)
  assert_eq(masked.warnings, control.warnings)
  assert_eq(masked.warnings, [
    "a mask is omitted; its mask content is not drawn",
  ])
}

///|
test "PDF mask within group does not corrupt group depth or postgroup clear" {
  let result = write_bytes(
    group_clear_document("group-mask"),
    PdfOptions::new(),
  )
  let control = write_bytes(
    group_clear_document("group-mask", clear=false),
    PdfOptions::new(),
  )
  assert_eq(result.bytes, control.bytes)
  assert_eq(result.warnings, [
    "a mask is omitted; its mask content is not drawn",
  ])
  assert_true(result.bytes.to_string().contains("70 70 10 10 re f"))
}
