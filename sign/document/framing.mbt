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
fn encode_appended(
  parsed : SignedInput,
  der : Bytes,
) -> Bytes raise SignatureError {
  check_append_room(parsed, der.length())
  let new_block = parsed.block_length + 4 + der.length()
  let output = @buffer.Buffer(
    capacity=parsed.body.length() + new_block + FooterLength,
  )
  output.write_bytes(parsed.body)
  for entry in parsed.signatures {
    output.write_uint_le(entry.length().reinterpret_as_uint())
    output.write_bytes(entry)
  }
  output.write_uint_le(der.length().reinterpret_as_uint())
  output.write_bytes(der)
  output.write_bytes(b"bdfs")
  output.write_uint16_le(1)
  output.write_uint16_le((parsed.signatures.length() + 1).to_uint16())
  output.write_uint_le(new_block.reinterpret_as_uint())
  output.write_uint_le(0)
  output.to_bytes()
}
