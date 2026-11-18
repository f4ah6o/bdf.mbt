// Port of pinned shibukawa/bdf scan.go; see LICENSE.

///|
fn Reader::scan_next(r : Reader) -> Kind {
  r.start = r.pos
  r.data_start = r.pos
  r.data_end = r.pos
  if r.error != None {
    return NoToken
  }
  if r.raw_tag != "" {
    if r.raw_tag == "plaintext" {
      while r.error == None {
        ignore(r.read_byte())
      }
      r.data_end = r.pos
      r.text_is_raw = true
    } else {
      r.read_raw()
    }
    if r.data_end > r.data_start {
      r.convert_nul = true
      return Text
    }
  }
  r.text_is_raw = false
  r.convert_nul = false
  while true {
    let c = r.read_byte()
    if r.error != None {
      break
    }
    if c != b'<' {
      continue
    }
    let c = r.read_byte()
    if r.error != None {
      break
    }
    let kind = if ascii_letter(c) {
      StartTag
    } else if c == b'/' {
      EndTag
    } else if c == b'!' || c == b'?' {
      Comment
    } else {
      r.pos -= 1
      continue
    }
    let x = r.pos - 2
    if r.start < x {
      r.pos = x
      r.data_end = x
      return Text
    }
    match kind {
      StartTag => return r.read_start_tag()
      EndTag => {
        let c = r.read_byte()
        if r.error != None {
          break
        }
        if c == b'>' {
          return Comment
        }
        if ascii_letter(c) {
          r.read_tag(false)
          if r.error != None {
            return NoToken
          }
          return EndTag
        }
        r.pos -= 1
        r.until_close()
        return Comment
      }
      Comment => {
        if c == b'!' {
          return r.read_markup()
        }
        r.pos -= 1
        r.until_close()
        return Comment
      }
      _ => ()
    }
  }
  if r.start < r.pos {
    r.data_end = r.pos
    return Text
  }
  NoToken
}
