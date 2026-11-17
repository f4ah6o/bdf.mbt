// Port of pinned shibukawa/bdf scan.go; see LICENSE.

///|
fn Reader::until_close(r : Reader) -> Unit {
  r.data_start = r.pos
  while true {
    let c = r.read_byte()
    if r.error != None {
      r.data_end = r.pos
      return
    }
    if c == b'>' {
      r.data_end = r.pos - 1
      return
    }
  }
}

///|
fn Reader::abrupt_comment_end(r : Reader) -> Int32 {
  if r.pos - r.start >= 4 {
    for suffix in [b"--!", b"--", b"-"] {
      if r.pos - r.start - 4 >= suffix.length() &&
        bytes_part(r.source, r.pos - suffix.length(), r.pos) == suffix {
        return r.pos - suffix.length()
      }
    }
  }
  r.pos
}

///|
fn Reader::read_comment(r : Reader) -> Unit {
  r.data_start = r.pos
  r.comment_data()
  if r.data_end < r.data_start {
    r.data_end = r.data_start
  }
}

///|
fn Reader::comment_data(r : Reader) -> Unit {
  let mut dashes = 0
  let mut beginning = true
  while true {
    let c = r.read_byte()
    if r.error != None {
      r.data_end = r.abrupt_comment_end()
      return
    }
    if c == b'-' {
      dashes += 1
      continue
    }
    if c == b'>' && (dashes >= 2 || beginning) {
      r.data_end = r.pos - 3
      return
    }
    if c == b'!' && dashes >= 2 {
      let c = r.read_byte()
      if r.error != None {
        r.data_end = r.abrupt_comment_end()
        return
      }
      if c == b'>' {
        r.data_end = r.pos - 4
        return
      }
      if c == b'-' {
        dashes = 1
        beginning = false
        continue
      }
    }
    dashes = 0
    beginning = false
  }
}

///|
fn Reader::read_doctype(r : Reader) -> Bool {
  for wanted in b"DOCTYPE" {
    let c = r.read_byte()
    if r.error != None {
      if r.error == Some(EndOfInput) {
        r.pos = r.data_start
        r.error = None
      } else {
        r.data_end = r.pos
      }
      return false
    }
    if ascii_lower(c) != ascii_lower(wanted) {
      r.pos = r.data_start
      return false
    }
  }
  r.skip_space()
  if r.error != None {
    r.data_start = r.pos
    r.data_end = r.pos
    return true
  }
  r.until_close()
  true
}

///|
fn Reader::read_cdata(r : Reader) -> Bool {
  for wanted in b"[CDATA[" {
    let c = r.read_byte()
    if r.error != None {
      if r.error == Some(EndOfInput) {
        r.pos = r.data_start
        r.error = None
      } else {
        r.data_end = r.pos
      }
      return false
    }
    if c != wanted {
      r.pos = r.data_start
      return false
    }
  }
  r.data_start = r.pos
  let mut brackets = 0
  while true {
    let c = r.read_byte()
    if r.error != None {
      r.data_end = r.pos
      return true
    }
    if c == b']' {
      brackets += 1
    } else if c == b'>' && brackets >= 2 {
      r.data_end = r.pos - 3
      return true
    } else {
      brackets = 0
    }
  } nobreak {
    false
  }
}

///|
fn Reader::read_markup(r : Reader) -> Kind {
  r.data_start = r.pos
  let first = r.read_byte()
  if r.error != None {
    r.data_end = r.pos
    return Comment
  }
  let second = r.read_byte()
  if r.error != None {
    r.data_end = r.pos
    if first == b'>' {
      r.data_end -= 1
    }
    return Comment
  }
  if first == b'-' && second == b'-' {
    r.read_comment()
    return Comment
  }
  r.pos -= 2
  if r.read_doctype() {
    return Doctype
  }
  if r.cdata && r.read_cdata() {
    r.convert_nul = true
    return Text
  }
  r.until_close()
  Comment
}
