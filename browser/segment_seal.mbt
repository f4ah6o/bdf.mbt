///|
/// Parse the JSON array of previously held, zero-based half-open segments.
fn browser_segment_have(input : String) -> Array[@core.Segment] raise {
  if input.length() > 65536 {
    raise BadFormat("segment have list exceeds limit")
  }
  let value = @json.parse(if input == "" { "[]" } else { input }) catch {
    _ => raise BadFormat("invalid segment have list")
  }
  let entries = match value {
    Array(value) => value
    _ => raise BadFormat("segment have list must be an array")
  }
  let ranges : Array[@core.Segment] = []
  for entry in entries {
    let wrapper = Json::object({ "segment": entry }).stringify()
    match @core.parse_segment(wrapper) {
      Some(range) => ranges.push(range)
      None => raise BadFormat("invalid segment have range")
    }
  }
  ranges
}

///|
/// Build a segment and seal it for a reader's 65-byte uncompressed P-256
/// public key using a fresh Web Crypto ECDH key and content key. `page` is
/// zero based; `pages` is the segment size, with nonpositive values using 10.
/// `have_json` is a JSON array of {view, from, to} half-open ranges (or an
/// empty string). The host remains responsible for access authorization.
#export_name("encrypt_bdf_segment_ecdh")
pub fn encrypt_bdf_segment_ecdh(
  data : Bytes,
  public_key : Bytes,
  view : String,
  page : Int32,
  pages : Int32,
  have_json : String,
) -> @js_async.Promise[Bytes] {
  @js_async.Promise::from_async(() => {
    if public_key.length() != 65 || public_key[0] != 4 {
      raise BadFormat("bdf: invalid P-256 public key")
    }
    let have = browser_segment_have(have_json)
    let doc = @core.open_single(data)
    let range = @segment.plan(doc.manifest, page, view~, pages~, have~)
    let plain = @segment.write_unsealed(data, range, have~)
    let plan = @core.prepare_sealing(plain)
    let key = new_ecdh_sealing_key(public_key).wait()
    seal_document(plan, key)
  })
}
