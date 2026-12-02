///|
struct WriterPart {
  hash : String
  kind : String
  data : Bytes
}

///|
/// Builds an unencrypted BDF document. Views and metadata use the BDF
/// manifest's JSON representation so every view kind can be written.
pub struct DocumentWriter {
  parts : Array[WriterPart]
  views : Array[Json]
  tables : Array[Json]
  meta : Json
}

///|
pub fn DocumentWriter::new(
  meta~ : Json = Json::empty_object(),
) -> DocumentWriter {
  { parts: [], views: [], tables: [], meta, }
}

///|
/// Add a part, deduplicating by the first 128 bits of its SHA-256, as BDF does.
pub fn DocumentWriter::add_part(
  self : DocumentWriter,
  kind : String,
  data : Bytes,
) -> String raise {
  // The SHA-256 padding calculation and the in-memory writer use Int offsets.
  if data.length() > 2147483575 {
    raise BadFormat("part too large")
  }
  let hash = sha256(data).unsafe_substring(start=0, end=32)
  for part in self.parts {
    if part.hash == hash {
      return hash
    }
  }
  self.parts.push({ hash, kind, data, })
  hash
}

///|
pub fn DocumentWriter::add_view(self : DocumentWriter, view : Json) -> Unit {
  self.views.push(view)
}

///|
/// Add a table entry in the BDF manifest representation.
pub fn DocumentWriter::add_table(self : DocumentWriter, table : Json) -> Unit {
  self.tables.push(table)
}

///|
fn writer_image_uncompressed(data : Bytes) -> Bool {
  if data.length() >= 2 && data[0] == b'B' && data[1] == b'M' {
    return true
  }
  if data.length() >= 4 &&
    data[0] == 0 &&
    data[1] == 0 &&
    data[2] == 1 &&
    data[3] == 0 {
    return true
  }
  let mut i = 0
  if data.length() >= 3 && data[0] == 0xef && data[1] == 0xbb && data[2] == 0xbf {
    i = 3
  }
  while i < data.length() &&
        (
          data[i] == b' ' ||
          data[i] == b'\t' ||
          data[i] == b'\r' ||
          data[i] == b'\n'
        ) {
    i += 1
  }
  i < data.length() && data[i] == b'<'
}

///|
fn writer_should_compress(part : WriterPart) -> Bool {
  if part.data.length() < 512 || part.kind == "audio" {
    return false
  }
  if part.kind == "img" && !writer_image_uncompressed(part.data) {
    return false
  }
  if part.kind == "font" &&
    part.data.length() >= 4 &&
    (part.data[:4] == b"wOFF"[:] || part.data[:4] == b"wOF2"[:]) {
    return false
  }
  true
}

///|
fn writer_encode_part(part : WriterPart) -> (Bytes, String) {
  if writer_should_compress(part) {
    let compressed = @deflate.compress(part.data)
    if compressed.length() < part.data.length() {
      return (compressed, "deflate-raw")
    }
  }
  (part.data, "identity")
}

///|
fn DocumentWriter::manifest(
  self : DocumentWriter,
  entries : Array[Json],
) -> Json {
  let meta = if self.meta is Object(fields) {
    let copy : Map[String, Json] = Map([])
    for key, value in fields {
      copy[key] = value
    }
    match copy.get("generator") {
      None | Some(String("")) | Some(Null) =>
        copy["generator"] = Json::string("bdf-go/0.1")
      _ => ()
    }
    Json::object(copy)
  } else {
    self.meta
  }
  let root : Map[String, Json] = {
    "bdf": Json::number(1.0),
    "opset": Json::number(1.0),
    "unit": Json::string("pt"),
    "meta": meta,
    "views": Json::array(self.views),
    "tables": Json::array(self.tables),
    "parts": Json::array(entries),
  }
  if self.tables.is_empty() {
    root.remove("tables")
  }
  Json::object(root)
}

///|
/// Write a provisional view containing the supplied layer objects and their
/// transitive resources, without changing the accumulated document.
pub fn DocumentWriter::write_preview(
  self : DocumentWriter,
  view : Json,
  objects : Array[String],
  table_refs~ : (ObjectPart) -> Array[String] raise = _ => [],
) -> Bytes raise {
  let preview = DocumentWriter::new(meta=self.meta)
  preview.add_view(view)
  let single_page_view = match view {
    { "id": String(id), "pages": Array(pages), .. } if pages.length() == 1 => Some(id)
    _ => None
  }
  let pending = objects.copy()
  let parts : Map[String, WriterPart] = Map([])
  for part in self.parts { parts[part.hash] = part }
  let seen : Map[String, Bool] = Map([])
  let tables : Map[String, Json] = Map([])
  for table in self.tables { tables[table_string(table, "id")] = table }
  let used_tables : Map[String, Bool] = Map([])
  if view is { "kind": String("sheet"), "id": String(id), .. } {
    for table in self.tables {
      if table_string(table, "view") == id {
        preview.add_table(table)
        used_tables[table_string(table, "id")] = true
        pending.push(table_string(table, "part"))
      }
    }
  }
  while pending.pop() is Some(hash) {
    if seen.contains(hash) {
      continue
    }
    guard parts.get(hash) is Some(part) else {
      raise BadFormat("missing preview part " + hash)
    }
    seen[hash] = true
    preview.parts.push(part)
    if part.kind == "obj" {
      let resource = decode_object_resources(part.data)
      if !tables.is_empty() {
        for id in table_refs(resource.object) {
          if tables.get(id) is Some(table) && !used_tables.contains(id) {
            // Keep the canonical manifest intact when projecting one slide.
            if single_page_view is Some(id) && table is Object(fields) &&
              table_string(table, "view") == id && table_integer(table, "page") > 0L {
              let page_fields = fields.copy()
              page_fields["page"] = Json::number(1)
              preview.add_table(Json::object(page_fields))
            } else {
              preview.add_table(table)
            }
            pending.push(table_string(table, "part"))
            used_tables[id] = true
          }
        }
      }
      for font in resource.fonts {
        if font.hash is Some(value) {
          pending.push(value)
        }
      }
      for path in resource.paths {
        if path is External(value, _) {
          pending.push(value)
        }
      }
      for image in resource.object.images {
        pending.push(image)
      }
      for child in resource.object.objects {
        pending.push(child)
      }
    }
  }
  preview.write_single()
}

///|
/// Encode the accumulated document using identity or raw DEFLATE parts.
pub fn DocumentWriter::write_single(self : DocumentWriter) -> Bytes raise {
  let entries : Array[Json] = []
  let stored : Array[Bytes] = []
  let mut offset = 0
  for part in self.parts {
    let (encoded, encoding) = writer_encode_part(part)
    if encoded.length() > 2147483647 - offset {
      raise BadFormat("document too large")
    }
    entries.push(
      Json::object({
        "h": Json::string(part.hash),
        "t": Json::string(part.kind),
        "enc": Json::string(encoding),
        "len": Json::number(encoded.length().to_double()),
        "size": Json::number(part.data.length().to_double()),
        "off": Json::number(offset.to_double()),
      }),
    )
    stored.push(encoded)
    offset += encoded.length()
  }
  let manifest = self.manifest(entries)
  let plain = @utf8.encode(manifest.stringify())
  if plain.length() > 268435456 {
    raise BadFormat("manifest exceeds 256 MiB")
  }
  let mut encoded_manifest = plain
  let mut manifest_encoding = 0
  if plain.length() >= 512 {
    let compressed = @deflate.compress(plain)
    if compressed.length() < plain.length() {
      encoded_manifest = compressed
      manifest_encoding = 1
    }
  }
  if encoded_manifest.length() > 2147483615 - offset {
    raise BadFormat("document too large")
  }
  let out = @buffer.Buffer()
  out.write_bytesview(b"bdf\x00")
  out.write_uint16_le(1)
  out.write_uint16_le(0)
  out.write_uint64_le(32)
  out.write_uint64_le(encoded_manifest.length().to_uint64())
  out.write_byte(manifest_encoding.to_byte())
  out.write_bytesview(b"\x00\x00\x00\x00\x00\x00\x00")
  out.write_bytesview(encoded_manifest)
  for part in stored {
    out.write_bytesview(part)
  }
  out.to_bytes()
}
