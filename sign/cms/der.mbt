///|
#derive(Eq, Debug)
pub(all) suberror CmsError {
  InvalidDer(String)
  InvalidCertificate(String)
  CertificateExpired
  CertificateNotYetValid
  CertificateRevoked
  InvalidChain(String)
  InvalidPrivateKey
  KeyCertificateMismatch
  InvalidCms(String)
  UnsupportedAlgorithm(String)
  UntrustedSigner
  SignatureInvalid
}

///|
fn cms_error_message(err : CmsError) -> String {
  match err {
    InvalidDer(msg)
    | InvalidCertificate(msg)
    | InvalidChain(msg)
    | InvalidCms(msg)
    | UnsupportedAlgorithm(msg) => msg
    CertificateExpired => "certificate expired"
    CertificateNotYetValid => "certificate is not yet valid"
    CertificateRevoked => "certificate revoked"
    InvalidPrivateKey => "invalid private key"
    KeyCertificateMismatch => "private key does not match certificate"
    UntrustedSigner => "untrusted signer"
    SignatureInvalid => "invalid signature"
  }
}

///|
const DerMaxDepth : Int32 = 32

///|
const DerMaxBytes : Int32 = 1024 * 1024

///|
let oid_signed_data : Bytes = b"\x2a\x86\x48\x86\xf7\x0d\x01\x07\x02"

///|
let oid_data : Bytes = b"\x2a\x86\x48\x86\xf7\x0d\x01\x07\x01"

///|
let oid_sha1 : Bytes = b"\x2b\x0e\x03\x02\x1a"

///|
pub let oid_digest_sha256 : Bytes = b"\x60\x86\x48\x01\x65\x03\x04\x02\x01"

///|
pub let oid_digest_sha512 : Bytes = b"\x60\x86\x48\x01\x65\x03\x04\x02\x03"

///|
let oid_sha256 : Bytes = oid_digest_sha256

///|
let oid_sha512 : Bytes = oid_digest_sha512

///|
let oid_rsa_encryption : Bytes = b"\x2a\x86\x48\x86\xf7\x0d\x01\x01\x01"

///|
let oid_sha256_with_rsa : Bytes = b"\x2a\x86\x48\x86\xf7\x0d\x01\x01\x0b"

///|
let oid_ed25519 : Bytes = b"\x2b\x65\x70"

///|
let oid_content_type : Bytes = b"\x2a\x86\x48\x86\xf7\x0d\x01\x09\x03"

///|
let oid_message_digest : Bytes = b"\x2a\x86\x48\x86\xf7\x0d\x01\x09\x04"

///|
let oid_ec_public_key : Bytes = b"\x2a\x86\x48\xce\x3d\x02\x01"

///|
let oid_prime256v1 : Bytes = b"\x2a\x86\x48\xce\x3d\x03\x01\x07"

///|
let oid_ecdsa_sha256 : Bytes = b"\x2a\x86\x48\xce\x3d\x04\x03\x02"

///|
let oid_basic_constraints : Bytes = b"\x55\x1d\x13"

///|
let oid_subject_alt_name : Bytes = b"\x55\x1d\x11"

///|
let oid_key_usage : Bytes = b"\x55\x1d\x0f"

///|
let oid_ext_key_usage : Bytes = b"\x55\x1d\x25"

///|
let oid_eku_any : Bytes = b"\x55\x1d\x25\x00"

///|
let oid_crl_number : Bytes = b"\x55\x1d\x14"

///|
let oid_crl_reason : Bytes = b"\x55\x1d\x15"

///|
let oid_invalidity_date : Bytes = b"\x55\x1d\x18"

///|
let oid_delta_crl_indicator : Bytes = b"\x55\x1d\x1b"

///|
let oid_issuing_distribution_point : Bytes = b"\x55\x1d\x1c"

///|
let oid_certificate_issuer : Bytes = b"\x55\x1d\x1d"

///|
let oid_authority_key_identifier : Bytes = b"\x55\x1d\x23"

///|
let oid_ocsp_basic : Bytes = b"\x2b\x06\x01\x05\x05\x07\x30\x01\x01"

///|
let oid_ocsp_nonce : Bytes = b"\x2b\x06\x01\x05\x05\x07\x30\x01\x02"

///|
let oid_ocsp_nocheck : Bytes = b"\x2b\x06\x01\x05\x05\x07\x30\x01\x05"

///|
let oid_ocsp_archive_cutoff : Bytes = b"\x2b\x06\x01\x05\x05\x07\x30\x01\x06"

///|
let oid_ocsp_extended_revoke : Bytes = b"\x2b\x06\x01\x05\x05\x07\x30\x01\x09"

///|
let oid_ri_ocsp_response : Bytes = b"\x2b\x06\x01\x05\x05\x07\x10\x02"

///|
let oid_ct_tst_info : Bytes = b"\x2a\x86\x48\x86\xf7\x0d\x01\x09\x10\x01\x04"

///|
let oid_aa_signing_certificate : Bytes = b"\x2a\x86\x48\x86\xf7\x0d\x01\x09\x10\x02\x0c"

///|
let oid_aa_signature_timestamp_token : Bytes = b"\x2a\x86\x48\x86\xf7\x0d\x01\x09\x10\x02\x0e"

///|
let oid_aa_signing_certificate_v2 : Bytes = b"\x2a\x86\x48\x86\xf7\x0d\x01\x09\x10\x02\x2f"

///|
pub let oid_eku_server_auth : Bytes = b"\x2b\x06\x01\x05\x05\x07\x03\x01"

///|
pub let oid_eku_client_auth : Bytes = b"\x2b\x06\x01\x05\x05\x07\x03\x02"

///|
pub let oid_eku_code_signing : Bytes = b"\x2b\x06\x01\x05\x05\x07\x03\x03"

///|
pub let oid_eku_email_protection : Bytes = b"\x2b\x06\x01\x05\x05\x07\x03\x04"

///|
pub let oid_eku_time_stamping : Bytes = b"\x2b\x06\x01\x05\x05\x07\x03\x08"

///|
pub let oid_eku_ocsp_signing : Bytes = b"\x2b\x06\x01\x05\x05\x07\x03\x09"

///|
pub let oid_eku_document_signing : Bytes = b"\x2b\x06\x01\x05\x05\x07\x03\x24"

///|
priv struct DerElement {
  tag : Byte
  raw : BytesView
  value : BytesView
}

///|
fn der_read_one(
  data : BytesView,
  pos : Int32,
) -> (DerElement, Int32) raise CmsError {
  if pos < 0 || pos + 2 > data.length() {
    raise InvalidDer("truncated tag or length")
  }
  let tag = data[pos]
  if (tag.to_int() & 0x1f) == 0x1f {
    raise InvalidDer("high-tag form is unsupported")
  }
  let first_len = data[pos + 1].to_int()
  let (len, header) = if first_len < 0x80 {
    (first_len, 2)
  } else if first_len == 0x80 {
    raise InvalidDer("indefinite length is forbidden")
  } else {
    let count = first_len & 0x7f
    if count == 0 || count > 4 || pos + 2 + count > data.length() {
      raise InvalidDer("invalid DER length header")
    }
    if data[pos + 2] == b'\x00' {
      raise InvalidDer("non-minimal DER length")
    }
    let mut acc = 0L
    for i in 0..<count {
      acc = (acc << 8) | data[pos + 2 + i].to_int64()
    }
    if acc < 128L {
      raise InvalidDer("non-minimal DER length")
    }
    if acc > DerMaxBytes.to_int64() {
      raise InvalidDer("DER element exceeds limit")
    }
    (acc.to_int(), 2 + count)
  }
  let start = pos + header
  if len < 0 || len > data.length() - start {
    raise InvalidDer("truncated DER element value")
  }
  let end = start + len
  ({ tag, raw: data[pos:end], value: data[start:end], }, end)
}

///|
fn der_validate_tree(
  elem : DerElement,
  depth : Int32,
) -> Unit raise CmsError {
  if depth > DerMaxDepth {
    raise InvalidDer("DER container depth exceeds limit")
  }
  if (elem.tag.to_int() & 0x20) != 0 {
    let mut pos = 0
    while pos < elem.value.length() {
      let (child, next) = der_read_one(elem.value, pos)
      der_validate_tree(child, depth + 1)
      pos = next
    }
  }
}

///|
fn der_parse_exact(data : Bytes) -> DerElement raise CmsError {
  if data.length() > DerMaxBytes {
    raise InvalidDer("DER input exceeds limit")
  }
  let (elem, next) = der_read_one(data[:], 0)
  if next != data.length() {
    raise InvalidDer("trailing bytes after DER element")
  }
  der_validate_tree(elem, 1)
  elem
}

///|
fn der_read_children(
  value : BytesView,
  depth : Int32,
) -> Array[DerElement] raise CmsError {
  if depth > DerMaxDepth {
    raise InvalidDer("DER container depth exceeds limit")
  }
  let items : Array[DerElement] = []
  let mut pos = 0
  while pos < value.length() {
    let (child, next) = der_read_one(value, pos)
    items.push(child)
    pos = next
  }
  items
}

///|
fn der_expect_sequence(
  elem : DerElement,
  depth : Int32,
  label : String,
) -> Array[DerElement] raise CmsError {
  if elem.tag != b'\x30' {
    raise InvalidDer("expected SEQUENCE for " + label)
  }
  der_read_children(elem.value, depth)
}

///|
fn der_expect_set(
  elem : DerElement,
  depth : Int32,
  label : String,
) -> Array[DerElement] raise CmsError {
  if elem.tag != b'\x31' {
    raise InvalidDer("expected SET for " + label)
  }
  der_read_children(elem.value, depth)
}

///|
fn der_read_nonneg_mag(
  elem : DerElement,
  expected_tag : Byte,
  label : String,
) -> BytesView raise CmsError {
  if elem.tag != expected_tag || elem.value.length() == 0 {
    raise InvalidDer("expected DER " + label)
  }
  let first = elem.value[0].to_int()
  if (first & 0x80) != 0 {
    raise InvalidDer("expected non-negative " + label)
  }
  if elem.value.length() > 1 && first == 0 {
    if (elem.value[1].to_int() & 0x80) == 0 {
      raise InvalidDer("non-minimal DER " + label)
    }
    return elem.value[1:]
  }
  elem.value
}

///|
fn der_mag_to_small_int(mag : BytesView, label : String) -> Int32 raise CmsError {
  if mag.length() > 3 {
    raise InvalidDer("DER " + label + " exceeds small int range")
  }
  let mut value = 0
  for b in mag {
    value = (value << 8) | b.to_int()
  }
  value
}

///|
fn der_read_nonneg_integer(elem : DerElement) -> BytesView raise CmsError {
  der_read_nonneg_mag(elem, b'\x02', "INTEGER")
}

///|
fn der_read_small_int(elem : DerElement) -> Int32 raise CmsError {
  der_mag_to_small_int(der_read_nonneg_integer(elem), "INTEGER")
}

///|
fn der_read_enumerated(elem : DerElement) -> Int32 raise CmsError {
  der_mag_to_small_int(
    der_read_nonneg_mag(elem, b'\x0a', "ENUMERATED"),
    "ENUMERATED",
  )
}

///|
fn der_read_oid(elem : DerElement) -> BytesView raise CmsError {
  if elem.tag != b'\x06' || elem.value.length() == 0 {
    raise InvalidDer("expected DER OBJECT IDENTIFIER")
  }
  elem.value
}

///|
fn der_read_octet_string(elem : DerElement) -> BytesView raise CmsError {
  if elem.tag != b'\x04' {
    raise InvalidDer("expected DER OCTET STRING")
  }
  elem.value
}

///|
fn der_read_bit_string_zero_unused(
  elem : DerElement,
) -> BytesView raise CmsError {
  if elem.tag != b'\x03' || elem.value.length() == 0 || elem.value[0] != b'\x00' {
    raise InvalidDer("expected DER BIT STRING with zero unused bits")
  }
  elem.value[1:]
}

///|
fn der_read_boolean(elem : DerElement) -> Bool raise CmsError {
  if elem.tag != b'\x01' || elem.value.length() != 1 {
    raise InvalidDer("expected DER BOOLEAN")
  }
  match elem.value[0] {
    b'\x00' => false
    b'\xff' => true
    _ => raise InvalidDer("non-canonical DER BOOLEAN")
  }
}

///|
fn parse_ascii_digits(
  bytes : BytesView,
  start : Int32,
  count : Int32,
) -> Int32? {
  let mut acc = 0
  for i in 0..<count {
    let b = bytes[start + i].to_int()
    if b < 48 || b > 57 {
      return None
    }
    acc = acc * 10 + (b - 48)
  }
  Some(acc)
}

///|
fn days_in_gregorian_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 =>
      if (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 {
        29
      } else {
        28
      }
    _ => 0
  }
}

///|
fn civil_to_unix_utc(
  year : Int32,
  month : Int32,
  day : Int32,
  hour : Int32,
  minute : Int32,
  second : Int32,
) -> Int64 {
  let y = (if month <= 2 { year - 1 } else { year }).to_int64()
  let m = month.to_int64()
  let d = day.to_int64()
  let era = (if y >= 0L { y } else { y - 399L }) / 400L
  let yoe = y - era * 400L
  let doy = (153L * (if m > 2L { m - 3L } else { m + 9L }) + 2L) / 5L + d - 1L
  let doe = yoe * 365L + yoe / 4L - yoe / 100L + doy
  let days = era * 146097L + doe - 719468L
  days * 86400L +
  hour.to_int64() * 3600L +
  minute.to_int64() * 60L +
  second.to_int64()
}

///|
fn parse_utc_calendar_unix(
  bytes : BytesView,
  year : Int32,
  offset : Int32,
) -> Int64 raise CmsError {
  guard parse_ascii_digits(bytes, offset, 2) is Some(month) &&
    parse_ascii_digits(bytes, offset + 2, 2) is Some(day) &&
    parse_ascii_digits(bytes, offset + 4, 2) is Some(hour) &&
    parse_ascii_digits(bytes, offset + 6, 2) is Some(minute) &&
    parse_ascii_digits(bytes, offset + 8, 2) is Some(second) else {
    raise InvalidCertificate("non-digit characters in X.509 certificate time")
  }
  let max_day = days_in_gregorian_month(year, month)
  if max_day == 0 ||
    day < 1 ||
    day > max_day ||
    hour < 0 ||
    hour > 23 ||
    minute < 0 ||
    minute > 59 ||
    second < 0 ||
    second > 59 {
    raise InvalidCertificate("out-of-range X.509 certificate validity time")
  }
  civil_to_unix_utc(year, month, day, hour, minute, second)
}

///|
fn der_read_x509_time_utc(elem : DerElement) -> Int64 raise CmsError {
  let (year, offset) = if elem.tag == b'\x17' {
    if elem.value.length() != 13 || elem.value[12] != b'Z' {
      raise InvalidCertificate("invalid X.509 UTCTime validity")
    }
    guard parse_ascii_digits(elem.value, 0, 2) is Some(yy) else {
      raise InvalidCertificate("invalid X.509 UTCTime year")
    }
    let full_year = if yy >= 50 { 1900 + yy } else { 2000 + yy }
    (full_year, 2)
  } else if elem.tag == b'\x18' {
    if elem.value.length() != 15 || elem.value[14] != b'Z' {
      raise InvalidCertificate("invalid X.509 GeneralizedTime validity")
    }
    guard parse_ascii_digits(elem.value, 0, 4) is Some(yyyy) else {
      raise InvalidCertificate("invalid X.509 GeneralizedTime year")
    }
    (yyyy, 4)
  } else {
    raise InvalidCertificate("expected UTCTime or GeneralizedTime in validity")
  }
  parse_utc_calendar_unix(elem.value, year, offset)
}

///|
fn der_read_generalized_time_utc(elem : DerElement) -> Int64 raise CmsError {
  if elem.tag != b'\x18' {
    raise InvalidChain("expected GeneralizedTime")
  }
  der_read_x509_time_utc(elem) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
}

///|
fn der_read_tst_generalized_time_utc(
  elem : DerElement,
) -> (Int64, Int32) raise CmsError {
  if elem.tag != b'\x18' ||
    elem.value.length() < 15 ||
    elem.value[elem.value.length() - 1] != b'Z' {
    raise InvalidChain("invalid TSTInfo GeneralizedTime")
  }
  guard parse_ascii_digits(elem.value, 0, 4) is Some(year) else {
    raise InvalidChain("invalid TSTInfo GeneralizedTime year")
  }
  let unix_secs = parse_utc_calendar_unix(elem.value, year, 4) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if elem.value.length() == 15 {
    return (unix_secs, 0)
  }
  if elem.value[14] != b'.' {
    raise InvalidChain("invalid TSTInfo GeneralizedTime fractional separator")
  }
  let frac = elem.value[15:elem.value.length() - 1]
  if frac.is_empty() || frac.length() > 9 {
    raise InvalidChain("invalid TSTInfo GeneralizedTime fractional digits")
  }
  if frac[frac.length() - 1] == b'0' {
    raise InvalidChain("non-minimal DER GeneralizedTime trailing zero")
  }
  let mut nanos = 0
  let mut scale = 100_000_000
  for b in frac {
    let d = b.to_int()
    if d < 48 || d > 57 {
      raise InvalidChain("non-digit in TSTInfo GeneralizedTime fraction")
    }
    nanos += (d - 48) * scale
    scale /= 10
  }
  (unix_secs, nanos)
}

///|
fn der_bytes_compare(left : Bytes, right : Bytes) -> Int32 {
  let min_len = Int32::min(left.length(), right.length())
  for i in 0..<min_len {
    let a = left[i].to_int()
    let b = right[i].to_int()
    if a != b {
      return a.compare(b)
    }
  }
  left.length().compare(right.length())
}

///|
fn der_concat(items : Array[Bytes]) -> Bytes {
  let out : Array[Byte] = []
  for item in items {
    for b in item {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
fn der_tlv(tag : Byte, content : Bytes) -> Bytes {
  let out : Array[Byte] = [tag]
  let len = content.length()
  if len < 0x80 {
    out.push(len.to_byte())
  } else if len <= 0xff {
    out.push(b'\x81')
    out.push(len.to_byte())
  } else if len <= 0xffff {
    out.push(b'\x82')
    out.push(((len >> 8) & 0xff).to_byte())
    out.push((len & 0xff).to_byte())
  } else {
    out.push(b'\x83')
    out.push(((len >> 16) & 0xff).to_byte())
    out.push(((len >> 8) & 0xff).to_byte())
    out.push((len & 0xff).to_byte())
  }
  for b in content {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
fn der_sequence(items : Array[Bytes]) -> Bytes {
  der_tlv(b'\x30', der_concat(items))
}

///|
fn der_set_body_sorted(items : Array[Bytes]) -> Bytes {
  let sorted = items.copy()
  sorted.sort_by(der_bytes_compare)
  der_concat(sorted)
}

///|
fn der_set_sorted(items : Array[Bytes]) -> Bytes {
  der_tlv(b'\x31', der_set_body_sorted(items))
}

///|
fn der_integer_uint(value : Int32) -> Bytes {
  if value < 128 {
    der_tlv(b'\x02', Bytes::from_array([value.to_byte()]))
  } else {
    der_integer_unsigned_bytes(
      Bytes::from_array([
        ((value >> 24) & 0xff).to_byte(),
        ((value >> 16) & 0xff).to_byte(),
        ((value >> 8) & 0xff).to_byte(),
        (value & 0xff).to_byte(),
      ]),
    )
  }
}

///|
fn der_integer_unsigned_bytes(mag : Bytes) -> Bytes {
  let mut start = 0
  while start < mag.length() - 1 && mag[start] == b'\x00' {
    start += 1
  }
  let out : Array[Byte] = []
  if (mag[start].to_int() & 0x80) != 0 {
    out.push(b'\x00')
  }
  for i in start..<mag.length() {
    out.push(mag[i])
  }
  der_tlv(b'\x02', Bytes::from_array(out))
}

///|
fn der_octet_string(value : Bytes) -> Bytes {
  der_tlv(b'\x04', value)
}

///|
fn der_oid(value : Bytes) -> Bytes {
  der_tlv(b'\x06', value)
}
