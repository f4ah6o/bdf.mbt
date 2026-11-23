// Single-file signature framing follows pinned shibukawa/bdf a5e4d7a6
// sign/sign.go. See licenses/Shibukawa-bdf.txt for upstream notices.

///|
const FileLimit : Int32 = 64 * 1024 * 1024

///|
const ManifestLimit : Int32 = 1024 * 1024

///|
const PartLimit : Int32 = 4096

///|
const SignatureLimit : Int32 = 16

///|
const DerLimit : Int32 = 1024 * 1024

///|
const BlockLimit : Int32 = 8 * 1024 * 1024

///|
const SplitSignaturesJsonLimit : Int32 = 12 * 1024 * 1024

///|
const MaxEncodedDerChars : Int32 = 1398104

///|
const PayloadLimit : Int32 = 1024 * 1024

///|
const ClaimsLimit : Int32 = 64 * 1024

///|
const JsonDepth : Int32 = 128

///|
const FooterLength : Int32 = 16

///|
const HeaderLength : Int32 = 32

///|
priv struct SignedInput {
  body : Bytes
  signatures : Array[Bytes]
  block_length : Int32
}

///|
fn read_u16(bytes : Bytes, off : Int32) -> Int32 {
  bytes[off].to_int() | (bytes[off + 1].to_int() << 8)
}

///|
fn read_bounded_u32(bytes : Bytes, off : Int32, max : Int32) -> Int32? {
  // All callers use bounds below 2^24. Check high byte before assembling.
  if bytes[off + 3] != 0 {
    return None
  }
  let value = read_u16(bytes, off) | (bytes[off + 2].to_int() << 16)
  if value <= max {
    Some(value)
  } else {
    None
  }
}

///|
fn parse_signature_trailer(input : Bytes) -> SignedInput raise SignatureError {
  if input.length() > FileLimit {
    raise LimitExceeded("signed document bytes")
  }
  if input.length() < HeaderLength {
    raise InvalidDocument
  }
  let end = input.length() - FooterLength
  if end < HeaderLength || input[end:end + 4] != b"bdfs"[:] {
    return { body: input, signatures: [], block_length: 0, }
  }
  if read_u16(input, end + 4) != 1 {
    raise InvalidTrailer
  }
  let count = read_u16(input, end + 6)
  if count == 0 {
    raise InvalidTrailer
  }
  if count > SignatureLimit {
    raise LimitExceeded("signature count")
  }
  let block_length = match read_bounded_u32(input, end + 8, BlockLimit) {
    Some(n) => n
    None => raise LimitExceeded("signature block bytes")
  }
  if input[end + 12:end + 16] != b"\x00\x00\x00\x00"[:] ||
    block_length > end - HeaderLength ||
    block_length < count * 5 {
    raise InvalidTrailer
  }
  let start = end - block_length
  let signatures : Array[Bytes] = []
  let mut pos = start
  for _ in 0..<count {
    if end - pos < 4 {
      raise InvalidTrailer
    }
    let size = match read_bounded_u32(input, pos, DerLimit) {
      Some(n) => n
      None => raise LimitExceeded("one CMS DER input")
    }
    pos += 4
    if size <= 0 || size > end - pos {
      raise InvalidTrailer
    }
    signatures.push(input[pos:pos + size].to_owned())
    pos += size
  }
  if pos != end {
    raise InvalidTrailer
  }
  { body: input[:start].to_owned(), signatures, block_length, }
}

///|
fn check_append_room(
  parsed : SignedInput,
  size : Int32,
) -> Unit raise SignatureError {
  if size < 1 || size > DerLimit {
    raise LimitExceeded("one CMS DER output")
  }
  if parsed.signatures.length() >= SignatureLimit {
    raise LimitExceeded("signature count")
  }
  let new_block = parsed.block_length + 4 + size
  if new_block > BlockLimit {
    raise LimitExceeded("signature block bytes")
  }
  if parsed.body.length() > FileLimit - FooterLength - new_block {
    raise LimitExceeded("signed document bytes")
  }
}

///|
fn encode_trailer(
  body : Bytes,
  signatures : Array[Bytes],
  block_length : Int32,
) -> Bytes {
  let output = @buffer.Buffer(
    capacity=body.length() + block_length + FooterLength,
  )
  output.write_bytes(body)
  for entry in signatures {
    output.write_uint_le(entry.length().reinterpret_as_uint())
    output.write_bytes(entry)
  }
  output.write_bytes(b"bdfs")
  output.write_uint16_le(1)
  output.write_uint16_le(signatures.length().to_uint16())
  output.write_uint_le(block_length.reinterpret_as_uint())
  output.write_uint_le(0)
  output.to_bytes()
}

///|
fn encode_appended(
  parsed : SignedInput,
  der : Bytes,
) -> Bytes raise SignatureError {
  check_append_room(parsed, der.length())
  let new_block = parsed.block_length + 4 + der.length()
  let all : Array[Bytes] = []
  for entry in parsed.signatures {
    all.push(entry)
  }
  all.push(der)
  encode_trailer(parsed.body, all, new_block)
}

///|
fn validate_signature_list(
  signatures : Array[Bytes],
) -> Int32 raise SignatureError {
  if signatures.is_empty() {
    raise UnsignedDocument
  }
  if signatures.length() > SignatureLimit {
    raise LimitExceeded("signature count")
  }
  let mut block_length = 0
  for der in signatures {
    if der.length() == 0 {
      raise InvalidTrailer
    }
    if der.length() > DerLimit {
      raise LimitExceeded("one CMS DER output")
    }
    if 4 + der.length() > BlockLimit - block_length {
      raise LimitExceeded("signature block bytes")
    }
    block_length += 4 + der.length()
  }
  block_length
}

///|
/// Extract attached CMS signature DER records from a single-file BDF trailer,
/// returning an empty array when unsigned.
pub fn extract_signatures(input : Bytes) -> Array[Bytes] raise SignatureError {
  parse_signature_trailer(input).signatures
}

///|
/// Frame `signatures` onto an unsigned single-file BDF body (unencrypted or
/// encrypted) using the `bdfs` v1 trailer without re-signing.
pub fn frame_single_signatures(
  single_bdf : Bytes,
  signatures : Array[Bytes],
) -> Bytes raise SignatureError {
  let parsed = parse_signature_trailer(single_bdf)
  if !parsed.signatures.is_empty() {
    raise InvalidTrailer
  }
  let header = @core.parse_header(single_bdf) catch {
    _ => raise InvalidDocument
  }
  if header.flags != 0 && header.flags != 1 {
    raise InvalidDocument
  }
  let block_length = validate_signature_list(signatures)
  if single_bdf.length() > FileLimit - FooterLength - block_length {
    raise LimitExceeded("signed document bytes")
  }
  encode_trailer(single_bdf, signatures, block_length)
}

///|
/// Decode an upstream `signatures.json` split-BDF signature envelope into raw
/// CMS DER byte records.
pub fn decode_split_signatures(
  signatures_json : Bytes,
) -> Array[Bytes] raise SignatureError {
  if signatures_json.length() > SplitSignaturesJsonLimit {
    raise LimitExceeded("split signatures JSON bytes")
  }
  let value = strict_json(signatures_json) catch { _ => raise InvalidTrailer }
  guard value is Object(fields) else { raise InvalidTrailer }
  for key, _ in fields {
    if key != "version" && key != "signatures" {
      raise InvalidTrailer
    }
  }
  match fields.get("version") {
    Some(Number(1.0, repr=Some("1") | None)) => ()
    _ => raise InvalidTrailer
  }
  match fields.get("signatures") {
    Some(Null) => []
    Some(Array(items)) => {
      if items.length() > SignatureLimit {
        raise LimitExceeded("signature count")
      }
      let out : Array[Bytes] = []
      let mut block_length = 0
      for item in items {
        guard item is String(b64) else { raise InvalidTrailer }
        if b64.length() > MaxEncodedDerChars {
          raise LimitExceeded("one CMS DER input")
        }
        let der = @base64.decode(b64[:], ignore_whitespace=false) catch {
          _ => raise InvalidTrailer
        }
        if der.length() == 0 {
          raise InvalidTrailer
        }
        if der.length() > DerLimit {
          raise LimitExceeded("one CMS DER input")
        }
        if 4 + der.length() > BlockLimit - block_length {
          raise LimitExceeded("signature block bytes")
        }
        block_length += 4 + der.length()
        out.push(der)
      }
      out
    }
    _ => raise InvalidTrailer
  }
}

///|
/// Encode validated CMS DER signature records into an upstream `signatures.json`
/// UTF-8 document.
pub fn encode_split_signatures(
  signatures : Array[Bytes],
) -> Bytes raise SignatureError {
  ignore(validate_signature_list(signatures))
  let sb = StringBuilder()
  sb.write_string("{\n \"signatures\": [\n")
  for i, der in signatures {
    sb.write_string("  \"")
    sb.write_string(@base64.encode(der[:]))
    sb.write_char('"')
    if i + 1 < signatures.length() {
      sb.write_char(',')
    }
    sb.write_char('\n')
  }
  sb.write_string(" ],\n \"version\": 1\n}\n")
  let out = @utf8.encode(sb.to_string())
  if out.length() > SplitSignaturesJsonLimit {
    raise LimitExceeded("split signatures JSON bytes")
  }
  out
}
