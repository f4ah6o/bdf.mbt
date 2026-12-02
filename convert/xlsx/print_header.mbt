// Header/footer syntax follows shibukawa/bdf a5e4d7a (MIT), headerfooter.go.

///|
priv struct XlsxPrintHeaderFooter {
  mut odd : (String, String)
  mut even : (String, String)
  mut first : (String, String)
  mut different_first : Bool
  mut different_odd_even : Bool
  mut scale_with_document : Bool
  mut align_with_margins : Bool
}

///|
fn xlsx_print_hf_new() -> XlsxPrintHeaderFooter {
  {
    odd: ("", ""),
    even: ("", ""),
    first: ("", ""),
    different_first: false,
    different_odd_even: false,
    scale_with_document: true,
    align_with_margins: true,
  }
}

///|
fn XlsxPrintHeaderFooter::codes(
  self : XlsxPrintHeaderFooter,
  page : Int32,
  first : Int32,
) -> (String, String) {
  if self.different_first && page == first {
    self.first
  } else if self.different_odd_even && page % 2 == 0 {
    self.even
  } else {
    self.odd
  }
}

///|
fn xlsx_read_print_hf(text : String) -> XlsxPrintHeaderFooter raise {
  if text.contains("<!ENTITY") {
    raise InvalidXlsxInput("xlsx: the part declares entities")
  }
  let result = xlsx_print_hf_new()
  let reader = @xml.NamespaceReader::from_string(text)
  let mut depth = 0
  let mut hf_depth = -1
  let mut text_depth = -1
  let mut name = ""
  let value = StringBuilder()
  let save = fn() {
    let text = xlsx_decode_string(value.to_string())
    match name {
      "oddHeader" => result.odd = (text, result.odd.1)
      "oddFooter" => result.odd = (result.odd.0, text)
      "evenHeader" => result.even = (text, result.even.1)
      "evenFooter" => result.even = (result.even.0, text)
      "firstHeader" => result.first = (text, result.first.1)
      "firstFooter" => result.first = (result.first.0, text)
      _ => ()
    }
  }
  while true {
    let event = reader.read_event()
    match event.kind {
      Start(e) | Empty(e) => {
        if depth == 1 && e.name.local_name == "headerFooter" {
          hf_depth = depth + 1
          result.different_first = xlsx_bool_or(e, "differentFirst", false)
          result.different_odd_even = xlsx_bool_or(e, "differentOddEven", false)
          result.scale_with_document = xlsx_bool_or(e, "scaleWithDoc", true)
          result.align_with_margins = xlsx_bool_or(e, "alignWithMargins", true)
        } else if depth == hf_depth {
          name = e.name.local_name
          value.reset()
          text_depth = depth + 1
          if event.kind is Empty(_) {
            save()
            text_depth = -1
          }
        }
        if event.kind is Start(_) {
          depth += 1
        }
      }
      Text(t) | CData(t) => if depth == text_depth { value.write_string(t) }
      End(_) => {
        if depth == text_depth {
          save()
          text_depth = -1
        }
        if depth == hf_depth {
          hf_depth = -1
        }
        depth -= 1
      }
      Eof => {
        if depth != 0 {
          raise InvalidXlsxInput("xlsx: unexpected EOF")
        }
        break
      }
      _ => ()
    }
  }
  result
}

///|
#derive(Eq, Debug)
struct XlsxPrintHfStyle {
  east_asian : String
  family : String
  size : Double
  bold : Bool
  italic : Bool
  underline : String
  strike : Bool
  vertical : String
  color : UInt32
}

///|
#derive(Eq, Debug)
struct XlsxPrintHfRun {
  text : String
  style : XlsxPrintHfStyle
}

///|
fn xlsx_print_hf_sections(
  code : String,
  base : XlsxPrintHfStyle,
  scale : Double,
  page : Int32,
  last_page : Int32,
  sheet_name : String,
  file_name : String,
  date : String,
  time : String,
) -> (Array[Array[Array[XlsxPrintHfRun]]], Bool) {
  let base = { ..base, size: base.size * scale, }
  let sections : Array[Array[Array[XlsxPrintHfRun]]] = [[], [], []]
  let mut section = 1
  let mut style = base
  let text = StringBuilder()
  let flush = fn() {
    if text.to_string() != "" {
      if sections[section].is_empty() {
        sections[section].push([])
      }
      sections[section][sections[section].length() - 1].push({
        text: text.to_string(),
        style,
      })
      text.reset()
    }
  }
  let chars : Array[Char] = code.iter().take(4096).collect()
  let mut picture = false
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    if c == '\n' {
      flush()
      if sections[section].is_empty() {
        sections[section].push([])
      }
      sections[section].push([])
    } else if c == '\r' {
      ()
    } else if c != '&' || i + 1 >= chars.length() {
      text.write_char(c)
    } else {
      i += 1
      match chars[i] {
        '&' => text.write_char('&')
        'L' | 'C' | 'R' => {
          flush()
          section = if chars[i] == 'L' {
            0
          } else if chars[i] == 'C' {
            1
          } else {
            2
          }
          style = base
        }
        'P' => {
          let mut number = page
          if i + 2 < chars.length() &&
            (chars[i + 1] == '+' || chars[i + 1] == '-') &&
            chars[i + 2] >= '0' &&
            chars[i + 2] <= '9' {
            let negative = chars[i + 1] == '-'
            let mut j = i + 2
            let mut delta = 0
            while j < chars.length() &&
                  chars[j] >= '0' &&
                  chars[j] <= '9' &&
                  delta < 1048576 {
              delta = delta * 10 + chars[j].to_int() - 48
              j += 1
            }
            number += if negative { -delta } else { delta }
            i = j - 1
          }
          text.write_string(number.to_string())
        }
        'N' => text.write_string(last_page.to_string())
        'D' => text.write_string(date)
        'T' => text.write_string(time)
        'F' => text.write_string(file_name)
        'A' => text.write_string(sheet_name)
        'Z' | 'O' | 'H' => ()
        'G' => picture = true
        'B' => {
          flush()
          style = { ..style, bold: !style.bold, }
        }
        'I' => {
          flush()
          style = { ..style, italic: !style.italic, }
        }
        'S' => {
          flush()
          style = { ..style, strike: !style.strike, }
        }
        'U' | 'E' => {
          flush()
          let want = if chars[i] == 'U' { "single" } else { "double" }
          style = {
            ..style,
            underline: if style.underline == want {
              ""
            } else {
              want
            },
          }
        }
        'X' | 'Y' => {
          flush()
          let want = if chars[i] == 'X' { "superscript" } else { "subscript" }
          style = {
            ..style,
            vertical: if style.vertical == want {
              ""
            } else {
              want
            },
          }
        }
        '"' => {
          let mut j = i + 1
          let name = StringBuilder()
          while j < chars.length() && chars[j] != '"' {
            name.write_char(chars[j])
            j += 1
          }
          if j < chars.length() {
            flush()
            let parts = name.to_string().split(",").collect()
            let family = xlsx_trim(parts[0].to_owned())
            let style_parts : Array[String] = []
            for index in 1..<parts.length() {
              style_parts.push(parts[index].to_owned())
            }
            let desc = style_parts.join(",").to_lower()
            style = {
              ..style,
              family: if family == "" || family == "-" {
                base.family
              } else {
                family
              },
              east_asian: if family == "" || family == "-" {
                base.east_asian
              } else {
                family
              },
              bold: desc.contains("bold") || desc.contains("太字"),
              italic: desc.contains("italic") || desc.contains("斜体"),
            }
            i = j
          }
        }
        'K' => {
          let mut color = 0U
          let mut valid = i + 6 < chars.length()
          if valid {
            for k in (i + 1)..<(i + 7) {
              let c = chars[k].to_int()
              let digit = if c >= 48 && c <= 57 {
                c - 48
              } else if c >= 65 && c <= 70 {
                c - 55
              } else if c >= 97 && c <= 102 {
                c - 87
              } else {
                -1
              }
              if digit < 0 {
                valid = false
              } else {
                color = color * 16U + digit.reinterpret_as_uint()
              }
            }
          }
          if valid {
            flush()
            style = { ..style, color: (color << 8) | 255U, }
            i += 6
          } else if i + 6 < chars.length() &&
            (chars[i + 3] == '+' || chars[i + 3] == '-') {
            i += 6
          }
        }
        c =>
          if c >= '0' && c <= '9' {
            let mut j = i
            let mut size = 0
            while j < chars.length() &&
                  chars[j] >= '0' &&
                  chars[j] <= '9' &&
                  size < 1000 {
              size = size * 10 + chars[j].to_int() - 48
              j += 1
            }
            if size >= 1 && size <= 409 {
              flush()
              style = { ..style, size: size.to_double() * scale, }
            }
            i = j - 1
          }
      }
    }
    i += 1
  }
  flush()
  (sections, picture)
}
