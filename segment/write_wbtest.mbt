///|
fn segment_writer_fixture() -> (Bytes, Array[String]) raise {
  let writer = @core.DocumentWriter::new(
    meta=Json::object({ "source": Json::string("segment-test") }),
  )
  let image = writer.add_part("img", b"image bytes")
  let font = writer.add_part("font", b"font bytes")
  let path = writer.add_part("path", @core.encode_path_collection([]))
  let child = @core.ObjectBuilder::new()
  let child_hash = writer.add_part("obj", child.encode())
  let roots : Array[String] = []
  for n in 0..<3 {
    let obj : @core.ObjectResources = {
      object: {
        bbox: (0.0, 0.0, 10.0, 10.0),
        strings: [n.to_string()],
        images: [image],
        objects: [child_hash],
        ops: b"",
      },
      paths: [@core.External(path, 0)],
      paints: [],
      fonts: [{ hash: Some(font), family: "test", weight: 400, style: 0, }],
    }
    roots.push(writer.add_part("obj", @core.encode_object_resources(obj)))
  }
  let unused = writer.add_part("img", b"unused")
  let index = writer.add_part("idx", b"full document text")
  let pages = roots.map(fn(hash) {
    Json::object({
      "w": Json::number(100),
      "h": Json::number(100),
      "layers": Json::array([
        Json::object({ "role": Json::string("body"), "obj": Json::string(hash) }),
      ]),
    })
  })
  writer.add_view(
    Json::object({
      "id": Json::string("pages"),
      "kind": Json::string("fixed"),
      "textIndex": Json::string(index),
      "pages": Json::array(pages),
    }),
  )
  writer.add_view(
    Json::object({
      "id": Json::string("other"),
      "kind": Json::string("flow"),
      "pages": Json::array([pages[0]]),
    }),
  )
  (
    writer.write_single(),
    [image, font, path, child_hash, unused, index, ..roots],
  )
}

///|
test "segment writing retains only selected page dependencies" {
  let (data, hashes) = segment_writer_fixture()
  let output = write_unsealed(data, { view: "pages", from: 1, to: 2, })
  let document = @core.open_single(output)
  assert_eq(document.manifest.views.length(), 2)
  assert_eq(document.manifest.views[0].pages.length(), 3)
  assert_true(document.manifest.views[0].pages[0].layers.is_empty())
  assert_eq(document.manifest.views[0].pages[1].layers[0].object, hashes[7])
  assert_true(document.manifest.views[0].pages[2].layers.is_empty())
  assert_true(document.manifest.views[1].pages[0].layers.is_empty())
  assert_true(document.manifest.views[0].text_index is None)
  assert_eq(
    @core.parse_segment(@core.manifest_json(output).stringify()),
    Some({ view: "pages", from: 1, to: 2, }),
  )
  let present = document.manifest.parts.map(part => part.hash)
  for hash in [hashes[0], hashes[1], hashes[2], hashes[3], hashes[7]] {
    assert_true(present.contains(hash), msg=hash)
  }
  for hash in [hashes[4], hashes[5], hashes[6], hashes[8]] {
    assert_false(present.contains(hash), msg=hash)
  }
  assert_eq(document.part(hashes[0]), b"image bytes")
}

///|
test "segment writing omits dependencies already held" {
  let (data, hashes) = segment_writer_fixture()
  let output = write_unsealed(data, { view: "pages", from: 1, to: 2, }, have=[
    { view: "other", from: 0, to: 1, },
  ])
  let document = @core.open_single(output)
  let present = document.manifest.parts.map(part => part.hash)
  assert_eq(present, [hashes[7]])
  assert_eq(document.manifest.views[0].pages[1].layers[0].object, hashes[7])
  let sealing = @core.prepare_sealing(output)
  assert_eq(sealing.parts().length(), 1)
  assert_eq(sealing.parts()[0].hash, hashes[7])
}

///|
test "segment writing rejects invalid ranges and unsupported views" {
  let (data, _) = segment_writer_fixture()
  assert_true(
    segment_rejects(() => {
      ignore(write_unsealed(data, { view: "pages", from: 0, to: 4, }))
    }),
  )
  assert_true(
    segment_rejects(() => {
      ignore(write_unsealed(data, { view: "missing", from: 0, to: 1, }))
    }),
  )
  assert_true(
    segment_rejects(() => {
      ignore(
        write_unsealed(data, { view: "pages", from: 0, to: 1, }, have=[
          { view: "other", from: 0, to: 2, },
        ]),
      )
    }),
  )
  let writer = @core.DocumentWriter::new()
  writer.add_view(
    Json::object({ "id": Json::string("sheet"), "kind": Json::string("sheet") }),
  )
  assert_true(
    segment_rejects(() => {
      ignore(
        write_unsealed(writer.write_single(), { view: "sheet", from: 0, to: 1, }),
      )
    }),
  )
}

///|
test "segment writing rejects missing dependencies and corrupt stored data" {
  let writer = @core.DocumentWriter::new()
  let object : @core.ObjectResources = {
    object: {
      bbox: (0.0, 0.0, 1.0, 1.0),
      strings: [],
      images: ["00000000000000000000000000000000"],
      objects: [],
      ops: b"",
    },
    paths: [],
    paints: [],
    fonts: [],
  }
  let hash = writer.add_part("obj", @core.encode_object_resources(object))
  writer.add_view(
    Json::object({
      "id": Json::string("pages"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(100),
          "h": Json::number(100),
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
  let range : @core.Segment = { view: "pages", from: 0, to: 1, }
  assert_true(
    segment_rejects(() => ignore(write_unsealed(writer.write_single(), range))),
  )
  let (data, _) = segment_writer_fixture()
  let header = @core.parse_header(data)
  let corrupt = data.to_array()
  corrupt[header.manifest_offset + header.manifest_length] = b'Z'
  assert_true(
    segment_rejects(() => {
      ignore(write_unsealed(Bytes::from_array(corrupt), range))
    }),
  )
}
