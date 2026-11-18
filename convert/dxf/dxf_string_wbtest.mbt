///|
test "DXF Unicode escapes are single pass and preserve malformed input" {
  for (source, expected) in [
    ("  \\U+65E5\\u+672c\\U+8A9E\t ", "  日本語\t "),
    ("A\\U+00b0B", "A°B"),
    ("\\U+123", "\\U+123"),
    ("\\U+12X4", "\\U+12X4"),
    ("\\u+abcd", "\u{ABCD}"),
    ("\\U+0000", "\u{0}"),
    ("\\U+D83D\\U+DE00", "��"),
    ("\\U+D800", "�"),
    ("\\U+FFFF", "\u{FFFF}"),
    ("\\U+005CU+65E5", "\\U+65E5"),
    ("\\\\U+65E5", "\\日"),
    ("😀\\U+65E5𠀀", "😀日𠀀"),
    ("\\M+18E9A", "\\M+18E9A"),
  ] {
    assert_eq(dxf_unescape_unicode(source), expected)
  }
}

///|
test "DXF ASCII CRLF removes one terminator without trimming string spaces" {
  for value in ["  日本語\t ", "A\rB", "日本\\U+8A9E"] {
    let lf = encoding_fixture("", @utf8.encode(value))
    let crlf = @utf8.encode(@utf8.decode_lossy(lf).replace(old="\n", new="\r\n"))
    for data in [lf, crlf] {
      let tags = read_tags(data)
      assert_eq(tags.filter(t => t.code == 1)[0].s, dxf_unescape_unicode(value))
    }
  }
  let trailing = encoding_fixture("", b"two\r\r")
  assert_eq(read_tags(trailing).filter(t => t.code == 1)[0].s, "two\r")
}

///|
test "DXF CP932 string spaces survive LF and CRLF with explicit or inferred encoding" {
  let bytes = b"  \x93\xfa\x96\x7b\x8c\xea\\U+00B0\t "
  for header in ["", "9\n$DWGCODEPAGE\n3\nANSI_932\n"] {
    let lf = encoding_fixture(header, bytes)
    let lines : Array[Byte] = []
    for b in lf {
      if b == (10).to_byte() { lines.push((13).to_byte()) }
      lines.push(b)
    }
    for data in [lf, Bytes::from_array(lines)] {
      assert_eq(read_tags(data).filter(t => t.code == 1)[0].s, "  日本語°\t ")
    }
  }
}
