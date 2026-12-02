///|
const DOCX_INLINE_PNG_MAX_ENCODED : Int = 128 * 1024

///|
const DOCX_INLINE_PNG_MAX_DECODED : Int = 256 * 1024

///|
const DOCX_IMAGE_ONLY_PNG_MAX_ENCODED : Int = 256 * 1024

///|
const DOCX_IMAGE_ONLY_PNG_MAX_DECODED : Int = 384 * 1024

///|
// Deliberately handle only small, 8-bit RGB, noninterlaced PNGs with one
// IDAT and no extra chunks. The guarded zlib decoder validates the stream
// and Adler-32. Every scanline filter is defined for RGB, so no pixel
// reconstruction is needed to establish layout eligibility.
fn docx_inline_png_eligible(
  bytes : Bytes,
  max_encoded~ : Int = DOCX_INLINE_PNG_MAX_ENCODED,
  max_decoded~ : Int = DOCX_INLINE_PNG_MAX_DECODED,
) -> Bool {
  let length = bytes.length()
  guard length >= 65 && length <= max_encoded &&
    bytes[:8] == b"\x89PNG\r\n\x1a\n"[:] &&
    bytes[8:16] == b"\x00\x00\x00\x0dIHDR"[:] &&
    bytes[24:29] == b"\x08\x02\x00\x00\x00"[:] &&
    bytes[37:41] == b"IDAT"[:] &&
    bytes[length - 12:length - 4] == b"\x00\x00\x00\x00IEND"[:] else { return false }
  let width = docx_png_u32(bytes, 16)
  let height = docx_png_u32(bytes, 20)
  guard width > 0U && width <= 1024U && height > 0U && height <= 1024U else {
    return false
  }
  let row = 1 + width.reinterpret_as_int() * 3
  let expected = row * height.reinterpret_as_int()
  guard expected <= max_decoded else { return false }
  let end = length - 16 // IDAT CRC begins here.
  guard docx_png_u32(bytes, 33) == (end - 41).reinterpret_as_uint() &&
    docx_png_crc(bytes[12:29]) == docx_png_u32(bytes, 29) &&
    docx_png_crc(bytes[37:end]) == docx_png_u32(bytes, end) &&
    docx_png_crc(bytes[length - 8:length - 4]) == docx_png_u32(bytes, length - 4) else {
    return false
  }
  let scanlines = @zlib.decompress(bytes[41:end], max_output=expected) catch {
    _ => return false
  }
  guard scanlines.length() == expected else { return false }
  for y in 0..<height.reinterpret_as_int() {
    if scanlines[y * row].to_int() > 4 { return false }
  }
  true
}

///|
fn docx_png_u32(bytes : Bytes, offset : Int) -> UInt {
  (bytes[offset].to_uint() << 24) | (bytes[offset + 1].to_uint() << 16) |
  (bytes[offset + 2].to_uint() << 8) | bytes[offset + 3].to_uint()
}

///|
let docx_png_crc_table : FixedArray[UInt] = FixedArray::makei(256, i => {
  let mut v = i.reinterpret_as_uint()
  for _ in 0..<8 {
    v = if (v & 1U) != 0U { (v >> 1) ^ 0xedb88320U } else { v >> 1 }
  }
  v
})

///|
fn docx_png_crc(bytes : BytesView) -> UInt {
  let mut crc = 0xffffffffU
  for byte in bytes {
    crc = (crc >> 8) ^ docx_png_crc_table[((crc ^ byte.to_uint()) & 255U).reinterpret_as_int()]
  }
  crc ^ 0xffffffffU
}
