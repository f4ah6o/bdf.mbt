///|
priv struct Fingerprints {
  manifest : String
  parts : Array[String]
}

///|
fn bounded_manifest(input : BytesView) -> Bytes raise SignatureError {
  let decoder = @deflate.Decoder(until=EndOfMember)
  let chunk : FixedArray[Byte] = FixedArray::make(16384, 0)
  let output = @buffer.Buffer()
  let mut offset = 0
  while true {
    let status = decoder.step_into(input[offset:], chunk, end=true) catch {
      _ => raise InvalidDocument
    }
    let consumed = decoder.last_consumed()
    let produced = decoder.last_produced()
    if produced > ManifestLimit - output.length() {
      raise LimitExceeded("expanded manifest bytes")
    }
    output.write_bytes(Bytes::from_array(chunk[:produced]))
    offset += consumed
    if status is Done {
      if offset != input.length() {
        raise InvalidDocument
      }
      return output.to_bytes()
    }
    if consumed == 0 && produced == 0 {
      raise InvalidDocument
    }
  }
  raise InvalidDocument
}

///|
fn strict_json(data : Bytes) -> Json raise {
  @json.parse(
    @utf8.decode(data[:]),
    reject_duplicate_keys=true,
    max_nesting_depth=JsonDepth,
    preserve_number_repr=true,
  )
}

///|
fn canonical_payload(value : Json) -> Bytes raise SignatureError {
  // Use the canonicalizer's strict source path after an initial typed JSON
  // parse whenever source repr and duplicate handling matter.
  let raw = @utf8.encode(value.stringify())
  if raw.length() > PayloadLimit {
    raise LimitExceeded("payload JSON bytes")
  }
  let canonical = @jcs.canonical(raw[:]) catch { _ => raise InvalidClaim }
  if canonical.length() > PayloadLimit {
    raise LimitExceeded("canonical payload bytes")
  }
  canonical
}

///|
fn document_fingerprints(body : Bytes) -> Fingerprints raise SignatureError {
  let header = @core.parse_header(body) catch { _ => raise InvalidDocument }
  if header.flags != 0 {
    raise InvalidDocument
  }
  if header.manifest_length > ManifestLimit {
    raise LimitExceeded("stored manifest bytes")
  }
  let part_start = header.manifest_offset + header.manifest_length
  let raw = body[header.manifest_offset:part_start]
  let expanded = if header.manifest_encoding == 1 {
    bounded_manifest(raw)
  } else {
    raw.to_owned()
  }
  let value = strict_json(expanded) catch { _ => raise InvalidDocument }
  guard value is Object(fields) else { raise InvalidDocument }
  // The trusted core reader still validates the ordinary BDF structure.
  // Its inputs have already passed the tighter decode and JSON bounds.
  let declared = match fields.get("parts") {
    Some(Array(parts)) => parts
    // Go encodes a nil Parts slice as JSON null. Do not rewrite it: the
    // original null, rather than an array, is covered by the manifest digest.
    Some(Null) | None => []
    _ => raise InvalidDocument
  }
  if declared.length() > PartLimit {
    raise LimitExceeded("manifest part count")
  }
  let doc = @core.open_single(body) catch { _ => raise InvalidDocument }
  if doc.manifest.parts.length() != declared.length() {
    raise InvalidDocument
  }
  let ranges : Array[(Int32, Int32)] = []
  let hashes : Map[String, Bool] = Map([])
  for part in doc.manifest.parts {
    if hashes.contains(part.hash) {
      raise InvalidDocument
    }
    hashes[part.hash] = true
    // open_single has already validated each range against the unsigned body.
    if part.length > 0 {
      ranges.push((part.offset, part.offset + part.length))
    }
  }
  ranges.sort_by((a, b) => a.0.compare(b.0))
  let mut last = 0
  for (lo, hi) in ranges {
    if lo < last {
      raise InvalidDocument
    }
    last = hi
  }
  let spans : Array[String] = []
  for i, part in doc.manifest.parts {
    guard declared[i] is Object(entry) else { raise InvalidDocument }
    entry.remove("off")
    let lo = part_start + part.offset
    spans.push(@core.sha256_hex(body[lo:lo + part.length].to_owned()))
  }
  // Keep the original manifest structure except the documented offsets.
  // Stringification preserves untouched raw number representations.
  let raw_no_offsets = @utf8.encode(value.stringify())
  let canonical = @jcs.canonical(raw_no_offsets[:]) catch {
    _ => raise InvalidDocument
  }
  if canonical.length() > ManifestLimit {
    raise LimitExceeded("canonical manifest bytes")
  }
  { manifest: @core.sha256_hex(canonical), parts: spans, }
}

///|
fn normalize_claims(claims : Json?) -> Json? raise SignatureError {
  guard claims is Some(value) else { return None }
  guard value is Object(_) else { raise InvalidClaim }
  // Programmatically supplied JSON must not be stringified before a depth
  // check, and a caller-controlled Number repr is not an authored token.
  let stable = @jcs.canonical_value(value) catch { _ => raise InvalidClaim }
  if stable.length() > ClaimsLimit {
    raise LimitExceeded("canonical claims bytes")
  }
  Some(strict_json(stable) catch { _ => raise InvalidClaim })
}

///|
fn make_payload(
  doc : Fingerprints,
  previous : Array[String],
  claims : Json?,
) -> Bytes raise SignatureError {
  let items : Map[String, Json] = {
    "bdf-signature": Json::number(1.0),
    "manifest": Json::string(doc.manifest),
    "parts": if doc.parts.is_empty() {
      Json::null()
    } else {
      Json::array(doc.parts.map(Json::string))
    },
    "previous": Json::array(previous.map(Json::string)),
  }
  if claims is Some(value) {
    items["claims"] = value
  }
  let output = canonical_payload(Json::object(items))
  ignore(strict_json(output)) catch {
    _ => raise InvalidClaim
  }
  output
}

///|
fn digest_list_matches(
  node : Json?,
  expected : Array[String],
  allow_null~ : Bool = false,
) -> Bool {
  if node is Some(Null) {
    return allow_null && expected.is_empty()
  }
  guard node is Some(Array(values)) && values.length() == expected.length() else {
    return false
  }
  for i, value in values {
    if value != Json::string(expected[i]) {
      return false
    }
  }
  true
}

///|
fn verify_payload(
  bytes : Bytes,
  index : Int32,
  doc : Fingerprints,
  previous : Array[String],
) -> Json? raise SignatureError {
  if bytes.length() == 0 || bytes.length() > PayloadLimit {
    raise LimitExceeded("CMS authenticated payload bytes")
  }
  // Version one's wire contract writes JCS, so do not accept ambiguous
  // alternate spellings from other providers.
  let canonical = @jcs.canonical(bytes[:]) catch {
    _ => raise InvalidPayload(index)
  }
  if canonical != bytes {
    raise InvalidPayload(index)
  }
  let value = strict_json(bytes) catch { _ => raise InvalidPayload(index) }
  guard value is Object(items) else { raise InvalidPayload(index) }
  for key, _ in items {
    if key != "bdf-signature" &&
      key != "manifest" &&
      key != "parts" &&
      key != "previous" &&
      key != "claims" {
      raise InvalidPayload(index)
    }
  }
  guard items.get("bdf-signature") is Some(Number(1.0, ..)) else {
    raise InvalidPayload(index)
  }
  if items.get("manifest") != Some(Json::string(doc.manifest)) ||
    !digest_list_matches(items.get("parts"), doc.parts, allow_null=true) ||
    !digest_list_matches(items.get("previous"), previous) {
    raise DocumentMismatch(index)
  }
  normalize_claims(items.get("claims"))
}
