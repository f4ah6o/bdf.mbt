// JPEG DCT passthrough follows pinned shibukawa/bdf vector/pdfbdf/image.go.
// Structural/metadata checks are deliberately stricter than upstream jpegInfo.

///|
priv struct JpegInfo {
  width : Int32
  height : Int32
  components : Int32
  color_transform : Int32?
}

///|
fn jpeg_info(data : Bytes) -> Result[JpegInfo, String] {
  if data.length() < 4 || data[0] != b'\xff' || data[1] != b'\xd8' {
    return Err("only JPEG images are supported")
  }
  let mut pos = 2
  let mut width = 0
  let mut height = 0
  let mut frame = 0
  let ids : Array[Int32] = []
  let quant_ids : Array[Int32] = []
  let quant : Map[Int32, Bool] = Map([])
  let dc : Map[Int32, Bool] = Map([])
  let ac : Map[Int32, Bool] = Map([])
  let scanned : Map[Int32, Bool] = Map([])
  let mut scans = 0
  let mut adobe : Int32? = None
  let mut jfif = false
  let mut entropy = false
  let mut entropy_bytes = 0
  while pos < data.length() {
    if entropy {
      while pos < data.length() && data[pos] != b'\xff' {
        pos += 1
        entropy_bytes += 1
      }
      if pos >= data.length() {
        return Err("JPEG scan has no EOI marker")
      }
      let mut next = pos + 1
      while next < data.length() && data[next] == b'\xff' {
        next += 1
      }
      if next >= data.length() {
        return Err("truncated JPEG marker")
      }
      let marker = data[next].to_int()
      if marker == 0 {
        pos = next + 1
        entropy_bytes += 1
        continue
      }
      if marker >= 0xd0 && marker <= 0xd7 {
        pos = next + 1
        continue
      }
      entropy = false
    }
    if pos + 1 >= data.length() || data[pos] != b'\xff' {
      return Err("malformed JPEG marker")
    }
    while pos < data.length() && data[pos] == b'\xff' {
      pos += 1
    }
    if pos >= data.length() {
      return Err("truncated JPEG marker")
    }
    let marker = data[pos].to_int()
    pos += 1
    if marker == 0xd9 {
      if frame == 0 ||
        scans == 0 ||
        entropy_bytes == 0 ||
        scanned.length() != ids.length() {
        return Err("incomplete JPEG image")
      }
      if pos != data.length() {
        return Err("trailing bytes after JPEG EOI")
      }
      if ids.length() == 3 && jfif && adobe == Some(0) {
        return Err("conflicting JFIF and Adobe JPEG color metadata")
      }
      if adobe == Some(2) {
        return Err("YCCK JPEG is unsupported")
      }
      let color_transform = if ids.length() == 1 {
        None
      } else if adobe is Some(value) {
        Some(value)
      } else if jfif {
        Some(1)
      } else if ids == [82, 71, 66] {
        Some(0)
      } else {
        None
      }
      return Ok({ width, height, components: ids.length(), color_transform, })
    }
    if marker == 0 ||
      marker == 0xd8 ||
      (marker >= 0xd0 && marker <= 0xd7) ||
      marker == 1 {
      return Err("unexpected JPEG standalone marker")
    }
    if data.length() - pos < 2 {
      return Err("truncated JPEG segment")
    }
    let length = jpeg_u16(data, pos)
    if length < 2 || length > data.length() - pos {
      return Err("out-of-bounds JPEG segment")
    }
    let start = pos + 2
    let end = pos + length
    pos = end
    match marker {
      0xc0 | 0xc1 | 0xc2 => {
        if frame != 0 || end - start < 6 {
          return Err("invalid JPEG frame")
        }
        if data[start] != b'\x08' {
          return Err("JPEG precision is not 8 bit")
        }
        height = jpeg_u16(data, start + 1)
        width = jpeg_u16(data, start + 3)
        let components = data[start + 5].to_int()
        if components != 1 && components != 3 {
          return Err("JPEG is not RGB or Gray")
        }
        if width == 0 || height == 0 || end - start != 6 + 3 * components {
          return Err("invalid JPEG frame dimensions or components")
        }
        for i in 0..<components {
          let p = start + 6 + 3 * i
          let id = data[p].to_int()
          let sample = data[p + 1].to_int()
          let q = data[p + 2].to_int()
          if ids.contains(id) ||
            sample >> 4 == 0 ||
            sample >> 4 > 4 ||
            (sample & 15) == 0 ||
            (sample & 15) > 4 ||
            q > 3 {
            return Err("invalid JPEG component metadata")
          }
          ids.push(id)
          quant_ids.push(q)
        }
        frame = marker
      }
      0xc3
      | 0xc5
      | 0xc6
      | 0xc7
      | 0xc8
      | 0xc9
      | 0xca
      | 0xcb
      | 0xcc
      | 0xcd
      | 0xce
      | 0xcf
      | 0xdc
      | 0xde
      | 0xdf => return Err("unsupported JPEG coding mode")
      0xdb => {
        let mut p = start
        while p < end {
          let selector = data[p].to_int()
          p += 1
          let precision = selector >> 4
          let id = selector & 15
          if precision > 1 || id > 3 {
            return Err("invalid JPEG quantization table")
          }
          let size = 64 * (precision + 1)
          if size > end - p {
            return Err("truncated JPEG quantization table")
          }
          for i in 0..<64 {
            if (if precision == 0 {
                data[p + i].to_int()
              } else {
                jpeg_u16(data, p + i * 2)
              }) ==
              0 {
              return Err("zero JPEG quantization value")
            }
          }
          p += size
          quant[id] = true
        }
      }
      0xc4 => {
        let mut p = start
        while p < end {
          if end - p < 17 {
            return Err("truncated JPEG Huffman table")
          }
          let selector = data[p].to_int()
          let kind = selector >> 4
          let id = selector & 15
          p += 1
          if kind > 1 || id > 3 {
            return Err("invalid JPEG Huffman table selector")
          }
          let mut count = 0
          let mut slots = 1
          for i in 0..<16 {
            let n = data[p + i].to_int()
            count += n
            slots = slots * 2 - n
            if slots < 0 {
              return Err("oversubscribed JPEG Huffman table")
            }
          }
          p += 16
          if count == 0 || count > 256 || count > end - p {
            return Err("invalid JPEG Huffman symbols")
          }
          p += count
          if kind == 0 {
            dc[id] = true
          } else {
            ac[id] = true
          }
        }
      }
      0xda => {
        if frame == 0 || end - start < 4 {
          return Err("JPEG scan precedes frame")
        }
        let n = data[start].to_int()
        if n == 0 || n > ids.length() || end - start != 4 + 2 * n {
          return Err("invalid JPEG scan components")
        }
        let ss = data[end - 3].to_int()
        let se = data[end - 2].to_int()
        let approx = data[end - 1].to_int()
        if ss > se || se > 63 || approx >> 4 > 13 || (approx & 15) > 13 {
          return Err("invalid JPEG spectral selection")
        }
        if frame != 0xc2 && (ss != 0 || se != 63 || approx != 0) {
          return Err("invalid sequential JPEG scan")
        }
        if frame == 0xc2 && ((ss == 0 && se != 0) || (ss > 0 && n != 1)) {
          return Err("invalid progressive JPEG scan")
        }
        let scan_ids : Array[Int32] = []
        for i in 0..<n {
          let id = data[start + 1 + 2 * i].to_int()
          let selector = data[start + 2 + 2 * i].to_int()
          let d = selector >> 4
          let a = selector & 15
          if !ids.contains(id) || scan_ids.contains(id) || d > 3 || a > 3 {
            return Err("invalid JPEG scan selector")
          }
          let mut q = -1
          for j in 0..<ids.length() {
            if ids[j] == id {
              q = quant_ids[j]
            }
          }
          if !quant.get(q).unwrap_or(false) ||
            (ss == 0 && approx >> 4 == 0 && !dc.get(d).unwrap_or(false)) ||
            (se > 0 && !ac.get(a).unwrap_or(false)) {
            return Err("JPEG scan references missing tables")
          }
          scan_ids.push(id)
          scanned[id] = true
        }
        scans += 1
        entropy = true
      }
      0xdd =>
        if end - start != 2 {
          return Err("invalid JPEG restart interval")
        }
      0xe0 => if jpeg_prefix(data, start, end, b"JFIF\x00") { jfif = true }
      0xe1 =>
        if jpeg_exif_orientation(data, start, end) is Some(error) {
          return Err(error)
        }
      0xee =>
        if jpeg_prefix(data, start, end, b"Adobe") {
          if end - start < 12 {
            return Err("invalid Adobe JPEG metadata")
          }
          let transform = data[start + 11].to_int()
          if transform > 2 || (adobe != None && adobe != Some(transform)) {
            return Err("conflicting Adobe JPEG color transform")
          }
          adobe = Some(transform)
        }
      _ =>
        if !(marker >= 0xe0 && marker <= 0xef) && marker != 0xfe {
          return Err("unsupported JPEG segment")
        }
    }
  }
  Err("JPEG image has no EOI marker")
}
