// Port of pinned shibukawa/bdf scan.go; see LICENSE.

///|
fn Reader::read_raw_end_tag(r : Reader) -> Bool {
  let name = @utf8.encode(r.raw_tag)
  for wanted in name {
    let c = r.read_byte()
    if r.error != None {
      return false
    }
    if ascii_lower(c) != wanted {
      r.pos -= 1
      return false
    }
  }
  let c = r.read_byte()
  if r.error != None {
    return false
  }
  if html_space(c) || c == b'/' || c == b'>' {
    r.pos -= 3 + name.length()
    return true
  }
  r.pos -= 1
  false
}

///|
fn Reader::read_raw(r : Reader) -> Unit {
  if r.raw_tag == "script" {
    r.script_data()
    r.data_end = r.pos
    r.text_is_raw = true
    r.raw_tag = ""
    return
  }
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
    if c != b'/' {
      r.pos -= 1
      continue
    }
    if r.read_raw_end_tag() || r.error != None {
      break
    }
  }
  r.data_end = r.pos
  r.text_is_raw = r.raw_tag != "textarea" && r.raw_tag != "title"
  r.raw_tag = ""
}

///|
priv enum ScriptState {
  Data
  Less
  EndOpen
  EscapeStart
  EscapeDash
  Escaped
  EscapedDash
  EscapedDashDash
  EscapedLess
  EscapedEnd
  DoubleStart
  Double
  DoubleDash
  DoubleDashDash
  DoubleLess
  DoubleEnd
}

///|
fn Reader::script_data(r : Reader) -> Unit {
  let mut state = Data
  while true {
    match state {
      Data => {
        let c = r.read_byte()
        if r.error != None {
          return
        }
        if c == b'<' {
          state = Less
        }
      }
      Less => {
        let c = r.read_byte()
        if r.error != None {
          return
        }
        if c == b'/' {
          state = EndOpen
        } else if c == b'!' {
          state = EscapeStart
        } else {
          r.pos -= 1
          state = Data
        }
      }
      EndOpen => {
        if r.read_raw_end_tag() || r.error != None {
          return
        }
        state = Data
      }
      EscapeStart => {
        let c = r.read_byte()
        if r.error != None {
          return
        }
        if c == b'-' {
          state = EscapeDash
        } else {
          r.pos -= 1
          state = Data
        }
      }
      EscapeDash => {
        let c = r.read_byte()
        if r.error != None {
          return
        }
        if c == b'-' {
          state = EscapedDashDash
        } else {
          r.pos -= 1
          state = Data
        }
      }
      Escaped => {
        let c = r.read_byte()
        if r.error != None {
          return
        }
        if c == b'-' {
          state = EscapedDash
        } else if c == b'<' {
          state = EscapedLess
        }
      }
      EscapedDash => {
        let c = r.read_byte()
        if r.error != None {
          return
        }
        if c == b'-' {
          state = EscapedDashDash
        } else if c == b'<' {
          state = EscapedLess
        } else {
          state = Escaped
        }
      }
      EscapedDashDash => {
        let c = r.read_byte()
        if r.error != None {
          return
        }
        if c == b'-' {
          state = EscapedDashDash
        } else if c == b'<' {
          state = EscapedLess
        } else if c == b'>' {
          state = Data
        } else {
          state = Escaped
        }
      }
      EscapedLess => {
        let c = r.read_byte()
        if r.error != None {
          return
        }
        if c == b'/' {
          state = EscapedEnd
        } else if ascii_letter(c) {
          state = DoubleStart
        } else {
          r.pos -= 1
          state = Data
        }
      }
      EscapedEnd => {
        if r.read_raw_end_tag() || r.error != None {
          return
        }
        state = Escaped
      }
      DoubleStart => {
        r.pos -= 1
        let mut matched = true
        for wanted in b"script" {
          let c = r.read_byte()
          if r.error != None {
            return
          }
          if ascii_lower(c) != wanted {
            r.pos -= 1
            matched = false
            break
          }
        }
        if !matched {
          state = Escaped
        } else {
          let c = r.read_byte()
          if r.error != None {
            return
          }
          if html_space(c) || c == b'/' || c == b'>' {
            state = Double
          } else {
            r.pos -= 1
            state = Escaped
          }
        }
      }
      Double => {
        let c = r.read_byte()
        if r.error != None {
          return
        }
        if c == b'-' {
          state = DoubleDash
        } else if c == b'<' {
          state = DoubleLess
        }
      }
      DoubleDash => {
        let c = r.read_byte()
        if r.error != None {
          return
        }
        if c == b'-' {
          state = DoubleDashDash
        } else if c == b'<' {
          state = DoubleLess
        } else {
          state = Double
        }
      }
      DoubleDashDash => {
        let c = r.read_byte()
        if r.error != None {
          return
        }
        if c == b'-' {
          state = DoubleDashDash
        } else if c == b'<' {
          state = DoubleLess
        } else if c == b'>' {
          state = Data
        } else {
          state = Double
        }
      }
      DoubleLess => {
        let c = r.read_byte()
        if r.error != None {
          return
        }
        if c == b'/' {
          state = DoubleEnd
        } else {
          r.pos -= 1
          state = Double
        }
      }
      DoubleEnd =>
        if r.read_raw_end_tag() {
          r.pos += 9
          state = Escaped
        } else if r.error != None {
          return
        } else {
          state = Double
        }
    }
  }
}
