// Go Authors BSD; port of pinned htmlro/doctype.go. See LICENSE.

///|
fn parse_doctype(input : String) -> (Node, Bool) {
  let mut s = @utf8.encode(input)
  let mut pos = 0
  while pos < s.length() && !html_space(s[pos]) {
    pos += 1
  }
  let name = @utf8.decode_lossy(bytes_part(s, 0, pos), ignore_bom=false)
  let n = new_node(DoctypeNode, data=unicode_lower(name))
  let mut quirks = name != "html"
  s = trim_left_space(bytes_part(s, pos, s.length()))
  if s.length() < 6 {
    return (n, quirks || s.length() > 0)
  }
  let mut key = unicode_lower(
    @utf8.decode_lossy(bytes_part(s, 0, 6), ignore_bom=false),
  )
  s = bytes_part(s, 6, s.length())
  while key == "public" || key == "system" {
    s = trim_left_space(s)
    if s.length() == 0 {
      break
    }
    let quote = s[0]
    if quote != b'"' && quote != b'\'' {
      break
    }
    s = bytes_part(s, 1, s.length())
    let mut i = 0
    while i < s.length() && s[i] != quote {
      i += 1
    }
    let value = @utf8.decode_lossy(bytes_part(s, 0, i), ignore_bom=false)
    s = if i < s.length() { bytes_part(s, i + 1, s.length()) } else { b"" }
    n.attrs.push({ namespace_uri: "", key, value, })
    key = if key == "public" { "system" } else { "" }
  }
  if key != "" || s.length() > 0 {
    quirks = true
  } else if !n.attrs.is_empty() {
    if n.attrs[0].key == "public" {
      let public = unicode_lower(n.attrs[0].value)
      if [
          "-//w3o//dtd w3 html strict 3.0//en//", "-/w3d/dtd html 4.0 transitional/en",
          "html",
        ].contains(public) ||
        quirky_ids.any(q => public.has_prefix(q)) {
        quirks = true
      }
      if n.attrs.length() == 1 &&
        (
          public.has_prefix("-//w3c//dtd html 4.01 frameset//") ||
          public.has_prefix("-//w3c//dtd html 4.01 transitional//")
        ) {
        quirks = true
      }
    }
    let last = n.attrs[n.attrs.length() - 1]
    if last.key == "system" &&
      unicode_equal_fold(
        last.value,
        "http://www.ibm.com/data/dtd/v11/ibmxhtml1-transitional.dtd",
      ) {
      quirks = true
    }
  }
  (n, quirks)
}
