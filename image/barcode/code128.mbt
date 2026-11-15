// Code 128 encoding adapted from shibukawa/bdf at
// a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22 (MIT).

///|
fn code128_patterns() -> Array[String] {
  [
    "212222", "222122", "222221", "121223", "121322", "131222", "122213", "122312",
    "132212", "221213", "221312", "231212", "112232", "122132", "122231", "113222",
    "123122", "123221", "223211", "221132", "221231", "213212", "223112", "312131",
    "311222", "321122", "321221", "312212", "322112", "322211", "212123", "212321",
    "232121", "111323", "131123", "131321", "112313", "132113", "132311", "211313",
    "231113", "231311", "112133", "112331", "132131", "113123", "113321", "133121",
    "313121", "211331", "231131", "213113", "213311", "213131", "311123", "311321",
    "331121", "312113", "312311", "332111", "314111", "221411", "431111", "111224",
    "111422", "121124", "121421", "141122", "141221", "112214", "112412", "122114",
    "122411", "142112", "142211", "241211", "221114", "413111", "241112", "134111",
    "111242", "121142", "121241", "114212", "124112", "124211", "411212", "421112",
    "421211", "212141", "214121", "412121", "111143", "111341", "131141", "114113",
    "114311", "411113", "411311", "113141", "114131", "311141", "411131", "211412",
    "211214", "211232", "2331112",
  ]
}

///|
fn c128_digit(c : Int32) -> Bool {
  c >= 48 && c <= 57
}

///|
fn c128_run(data : Array[Int32], start : Int32) -> Int32 {
  let mut n = 0
  while start + n < data.length() && c128_digit(data[start + n]) {
    n += 1
  }
  n
}

///|
fn c128_ab(data : Array[Int32], start : Int32) -> Int32 {
  for i in start..<data.length() {
    if data[i] < 32 {
      return 101
    }
    if data[i] >= 96 && data[i] != 128 {
      return 100
    }
  }
  100
}

///|
fn c128_fixed(a : Int32, b : Int32) -> Bool {
  let prefix = (a - 48) * 10 + b - 48
  prefix <= 4 ||
  (prefix >= 11 && prefix <= 20) ||
  (prefix >= 31 && prefix <= 36) ||
  prefix == 41
}

///|
fn c128_data(text : String, gs1 : Bool) -> Array[Int32] raise BarcodeError {
  let chars : Array[Int32] = []
  for ch in text {
    let c = ch.to_int()
    if c > 127 {
      raise BarcodeError("barcode: Code 128 accepts ASCII only")
    }
    chars.push(c)
  }
  if chars.length() == 0 {
    raise BarcodeError("barcode: empty Code 128 payload")
  }
  if !gs1 {
    return chars
  }
  let out : Array[Int32] = [128]
  if chars[0] != 40 {
    for c in chars {
      out.push(if c == 29 { 128 } else { c })
    }
    return out
  }
  let mut i = 0
  while i < chars.length() {
    if chars[i] != 40 {
      raise BarcodeError("barcode: invalid GS1 application identifier")
    }
    let first = i + 1
    i = first
    while i < chars.length() && chars[i] != 41 {
      i += 1
    }
    let count = i - first
    if i >= chars.length() || count < 2 || count > 4 {
      raise BarcodeError("barcode: invalid GS1 application identifier")
    }
    for j in first..<i {
      if !c128_digit(chars[j]) {
        raise BarcodeError("barcode: invalid GS1 application identifier")
      }
      out.push(chars[j])
    }
    let fixed = c128_fixed(chars[first], chars[first + 1])
    i += 1
    let start = i
    while i < chars.length() && chars[i] != 40 {
      out.push(chars[i])
      i += 1
    }
    if i == start {
      raise BarcodeError("barcode: GS1 application identifier has no data")
    }
    if i < chars.length() && !fixed {
      out.push(128)
    }
  }
  out
}

///|
fn encode_code128(
  text : String,
  gs1 : Bool,
  quiet : Int32,
) -> Symbol raise BarcodeError {
  let data = c128_data(text, gs1)
  let vals : Array[Int32] = []
  let mut set = 0
  let mut i = 0
  while i < data.length() {
    let c = data[i]
    let n = c128_run(data, i)
    let mut target = set
    if set != 99 &&
      (
        n >= 6 ||
        (n >= 4 && (i == 0 || i + n == data.length())) ||
        (n == data.length() && n % 2 == 0)
      ) {
      if n % 2 == 1 && i + n == data.length() && set != 0 {
        vals.push(c - 32)
        i += 1
      }
      target = 99
    } else if set == 99 && n >= 2 {
      vals.push((c - 48) * 10 + data[i + 1] - 48)
      i += 2
      continue
    } else if c == 128 {
      if set == 0 {
        let k = c128_run(data, i + 1)
        target = if k >= 4 || (k >= 2 && i + 1 + k == data.length()) {
          99
        } else {
          c128_ab(data, i)
        }
      }
    } else if c < 32 {
      target = 101
    } else if c >= 96 {
      target = 100
    } else if set == 0 || set == 99 {
      target = c128_ab(data, i)
    }
    if target != set {
      vals.push(
        if set == 0 {
          if target == 101 {
            103
          } else if target == 100 {
            104
          } else {
            105
          }
        } else {
          target
        },
      )
      set = target
      // Switching to C must re-evaluate the same digit pair.
      if target == 99 && c != 128 {
        continue
      }
    }
    if c == 128 {
      vals.push(102)
    } else if c < 32 {
      vals.push(c + 64)
    } else {
      vals.push(c - 32)
    }
    i += 1
  }
  let mut checksum = vals[0]
  for j in 1..<vals.length() {
    checksum = (checksum + j % 103 * vals[j]) % 103
  }
  vals.push(checksum % 103)
  vals.push(106)
  let margin = if quiet < 0 {
    0
  } else if quiet == 0 {
    10
  } else {
    Int32::min(quiet, 64)
  }
  let modules : Array[Byte] = []
  for _ in 0..<margin {
    modules.push(b'\x00')
  }
  let patterns = code128_patterns()
  for value in vals {
    let mut dark = true
    for width in patterns[value] {
      for _ in 0..<(width.to_int() - 48) {
        modules.push(if dark { b'\x01' } else { b'\x00' })
      }
      dark = !dark
    }
  }
  for _ in 0..<margin {
    modules.push(b'\x00')
  }
  {
    text,
    modules: Bytes::from_array(modules),
    format: if gs1 {
      "gs1-128"
    } else {
      "code128"
    },
    quiet,
    no_text: false,
    level: "",
  }
}
