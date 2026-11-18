///|
pub(all) struct ViewExpect {
  id : String
  kind : String
  pages : Int32
}

///|
pub(all) struct ReadExpect {
  hash : String
  read : String
  size : Int32?
}

///|
pub(all) struct Expect {
  open : String
  locked : Bool
  views : Array[ViewExpect]
  parts : Int32?
  reads : Array[ReadExpect]
  all_parts : Bool
  decode : String
  walk : String
  instructions : Int32?
  paths : Int32?
  message : String
}

///|
fn empty_expect() -> Expect {
  {
    open: "",
    locked: false,
    views: [],
    parts: None,
    reads: [],
    all_parts: false,
    decode: "",
    walk: "",
    instructions: None,
    paths: None,
    message: "",
  }
}

///|
pub fn Expect::verdict(self : Expect) -> String {
  if self.open != "" {
    self.open
  } else {
    self.decode
  }
}

///|
pub fn Expect::to_json(self : Expect) -> Json {
  let fields : Map[String, Json] = {}
  for
    (key, value) in [
      ("open", self.open),
      ("decode", self.decode),
      ("walk", self.walk),
      ("message", self.message),
    ] {
    if value != "" {
      fields[key] = Json::string(value)
    }
  }
  if self.locked {
    fields["locked"] = Json::boolean(true)
  }
  if self.all_parts {
    fields["allParts"] = Json::boolean(true)
  }
  for
    (key, value) in [
      ("parts", self.parts),
      ("instructions", self.instructions),
      ("paths", self.paths),
    ] {
    if value is Some(n) {
      fields[key] = Json::number(n.to_double())
    }
  }
  if !self.views.is_empty() {
    fields["views"] = Json::array(
      self.views.map(v => {
        Json::object({
          "id": Json::string(v.id),
          "kind": Json::string(v.kind),
          "pages": Json::number(v.pages.to_double()),
        })
      }),
    )
  }
  if !self.reads.is_empty() {
    fields["reads"] = Json::array(
      self.reads.map(fn(r) {
        let fields : Map[String, Json] = {
          "h": Json::string(r.hash),
          "read": Json::string(r.read),
        }
        if r.size is Some(n) {
          fields["size"] = Json::number(n.to_double())
        }
        Json::object(fields)
      }),
    )
  }
  Json::object(fields)
}

///|
// Read one instruction boundary, then ask the existing renderer to validate
// that exact instruction. This retains a partial count without changing render.
fn instruction_end(r : @core.Reader) -> Unit raise {
  match r.u8() {
    0x01 | 0x02 | 0x53 | 0x55 => ()
    0x03 => r.skip(24)
    0x04 | 0x05 => r.skip(8)
    0x06 | 0x22 => {
      ignore(r.varuint())
      r.skip(1)
    }
    0x07 | 0x18 | 0x20 | 0x21 | 0x26 => r.skip(16)
    0x10 | 0x12 | 0x16 => r.skip(4)
    0x11 | 0x13 | 0x19 | 0x23 | 0x50 => ignore(r.varuint())
    0x14 => r.skip(10)
    0x15 => {
      let count = r.varuint()
      if r.remaining() < 4 || count > (r.remaining() - 4) / 4 {
        fail("dash count out of range")
      }
      r.skip(count * 4 + 4)
    }
    0x17 => r.skip(1)
    0x1a => {
      ignore(r.varuint())
      r.skip(4)
    }
    0x1b => r.skip(7)
    0x24 => {
      ignore(r.varuint())
      r.skip(9)
    }
    0x25 => {
      r.skip(1)
      let count = r.varuint()
      if count > r.remaining() / 9 {
        fail("path run count out of range")
      }
      for _ in 0..<count {
        ignore(r.varuint())
        r.skip(8)
      }
    }
    0x30 | 0x31 => {
      ignore(r.varuint())
      r.skip(12)
    }
    0x40 => {
      ignore(r.varuint())
      r.skip(16)
    }
    0x41 => {
      ignore(r.varuint())
      r.skip(32)
    }
    0x42 => r.skip(2)
    0x51 => {
      ignore(r.varuint())
      r.skip(8)
    }
    0x52 => r.skip(21)
    0x54 => {
      r.skip(5)
      r.skip(r.varuint())
    }
    0x70 => {
      r.skip(16)
      ignore(r.varuint())
    }
    0x71 => {
      r.skip(1)
      ignore(r.varuint())
    }
    0xff => r.skip(r.u32())
    _ => fail("unsupported opcode")
  }
}

///|
pub fn observe(kind : String, data : Bytes) -> Expect raise {
  let empty = empty_expect()
  match kind {
    "single" => {
      let header = @core.parse_header(data) catch {
        e => return { ..empty, open: "error", message: e.to_string(), }
      }
      let doc = try {
        if header.flags == 1 {
          @core.open_encrypted_single(data).document
        } else {
          @core.open_single(data)
        }
      } catch {
        e => return { ..empty, open: "error", message: e.to_string(), }
      }
      let reads : Array[ReadExpect] = []
      let list_all = doc.manifest.parts.length() <= 8
      let mut all = true
      for part in doc.manifest.parts {
        let value = Some(doc.part(part.hash)) catch { _ => None }
        match value {
          Some(bytes) =>
            if list_all {
              reads.push({
                hash: part.hash,
                read: "ok",
                size: Some(bytes.length()),
              })
            }
          None => {
            all = false
            reads.push({ hash: part.hash, read: "error", size: None, })
          }
        }
      }
      {
        ..empty,
        open: "ok",
        locked: header.flags == 1,
        views: doc.manifest.views.map(v => {
          id: v.id,
          kind: v.kind,
          pages: v.pages.length(),
        }),
        parts: Some(doc.manifest.parts.length()),
        reads,
        all_parts: all && !list_all,
      }
    }
    "object" => {
      let object = @core.decode_object(data) catch {
        e => return { ..empty, decode: "error", message: e.to_string(), }
      }
      let r = @core.Reader::new(object.ops)
      let mut count = 0
      while r.remaining() > 0 {
        let start = r.pos
        try {
          instruction_end(r)
          let one = { ..object, ops: object.ops[start:r.pos].to_owned(), }
          ignore(@render.compile_object(one))
        } catch {
          e =>
            return {
              ..empty,
              decode: "ok",
              walk: "error",
              instructions: Some(count),
              message: e.to_string(),
            }
        }
        count += 1
      }
      { ..empty, decode: "ok", walk: "ok", instructions: Some(count), }
    }
    "paths" => {
      let paths = @core.decode_path_collection(data) catch {
        e => return { ..empty, decode: "error", message: e.to_string(), }
      }
      { ..empty, decode: "ok", paths: Some(paths.length()), }
    }
    _ => fail("conformance: unknown input kind")
  }
}
