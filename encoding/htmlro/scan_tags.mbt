// Port of pinned shibukawa/bdf scan.go; see LICENSE.

///|
fn Reader::skip_space(r : Reader) -> Unit {
  if r.error != None {
    return
  }
  while true {
    let c = r.read_byte()
    if r.error != None {
      return
    }
    if !html_space(c) {
      r.pos -= 1
      return
    }
  }
}

///|
fn Reader::read_tag_name(r : Reader) -> Unit {
  r.data_start = r.pos - 1
  while true {
    let c = r.read_byte()
    if r.error != None {
      r.data_end = r.pos
      return
    }
    if html_space(c) {
      r.data_end = r.pos - 1
      return
    }
    if c == b'/' || c == b'>' {
      r.pos -= 1
      r.data_end = r.pos
      return
    }
  }
}

///|
fn Reader::read_attr_key(r : Reader) -> (Int32, Int32) {
  let start = r.pos
  while true {
    let c = r.read_byte()
    if r.error != None {
      return (start, r.pos)
    }
    if c == b'=' && start + 1 == r.pos {
      continue
    }
    if c == b'=' || html_space(c) || c == b'/' || c == b'>' {
      r.pos -= 1
      return (start, r.pos)
    }
  } nobreak {
    (start, r.pos)
  }
}

///|
fn Reader::read_attr_value(r : Reader) -> (Int32, Int32) {
  let initial = r.pos
  r.skip_space()
  if r.error != None {
    return (initial, initial)
  }
  let c = r.read_byte()
  if r.error != None || c == b'/' {
    return (initial, initial)
  }
  if c != b'=' {
    r.pos -= 1
    return (initial, initial)
  }
  r.skip_space()
  if r.error != None {
    return (initial, initial)
  }
  let quote = r.read_byte()
  if r.error != None {
    return (initial, initial)
  }
  if quote == b'>' {
    r.pos -= 1
    return (initial, initial)
  }
  if quote == b'\'' || quote == b'"' {
    let start = r.pos
    while true {
      let c = r.read_byte()
      if r.error != None {
        return (start, r.pos)
      }
      if c == quote {
        return (start, r.pos - 1)
      }
    } nobreak {
      (start, r.pos)
    }
  } else {
    let start = r.pos - 1
    while true {
      let c = r.read_byte()
      if r.error != None {
        return (start, r.pos)
      }
      if html_space(c) {
        return (start, r.pos - 1)
      }
      if c == b'>' {
        r.pos -= 1
        return (start, r.pos)
      }
    } nobreak {
      (start, r.pos)
    }
  }
}

///|
fn Reader::read_tag(r : Reader, save : Bool) -> Unit {
  r.attrs.clear()
  r.attr_index = 0
  r.read_tag_name()
  r.skip_space()
  if r.error != None {
    return
  }
  while true {
    let c = r.read_byte()
    if r.error != None || c == b'>' {
      break
    }
    r.pos -= 1
    let (start, end) = r.read_attr_key()
    let (value_start, value_end) = r.read_attr_value()
    if save && start != end {
      let key = bytes_part(r.source, start, end)
      let mut seen = false
      for a in r.attrs {
        if equal_fold(bytes_part(r.source, a.start, a.end), key) {
          seen = true
          break
        }
      }
      if !seen {
        r.attrs.push({ start, end, value_start, value_end, })
      }
    }
    r.skip_space()
    if r.error != None {
      break
    }
  }
}

///|
fn Reader::read_start_tag(r : Reader) -> Kind {
  r.read_tag(true)
  if r.error != None {
    return NoToken
  }
  r.raw_tag = raw_kind(
    @utf8.decode_lossy(
      fold_name(bytes_part(r.source, r.data_start, r.data_end)),
      ignore_bom=false,
    ),
  )
  let n = r.attrs.length()
  if r.source[r.pos - 2] == b'/' &&
    (n == 0 || r.pos - 2 != r.attrs[n - 1].value_end - 1) {
    SelfClosingTag
  } else {
    StartTag
  }
}
