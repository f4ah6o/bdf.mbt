///|
// Below this length a significand cannot cancel an exponent large enough to
// saturate MoonBit's decimal fast paths into the binary64 range.
const LongNumberLength : Int32 = 1024

///|
// The JSON parser has already validated the entire token. Move its decimal
// point next to the first nonzero digit before converting, so the parser
// never sees a large exponent that can mask cancellation by the significand.
fn parse_long_number(token : String) -> Double raise CanonicalError {
  let units = token.code_units()
  let negative = units[0] == '-'
  let start = if negative { 1 } else { 0 }
  let mut first = -1
  let mut last = -1
  let mut point = -1
  let end = for i in start..<units.length() {
    match units[i] {
      '.' => point = i
      'e' | 'E' => break i
      '1'..<='9' => {
        if first < 0 {
          first = i
        }
        last = i
      }
      _ => ()
    }
  } nobreak {
    units.length()
  }
  guard first >= 0 else { return 0.0 }
  if point < 0 {
    point = end
  }
  let shift = if first < point { point - first - 1 } else { point - first }
  let exponent = shift + read_exponent(units, end)
  // At -324 rounding can still produce the smallest subnormal. At 308
  // rounding can still produce either a finite value or an overflow.
  guard exponent >= -324 else { return 0.0 }
  guard exponent <= 308 else { raise NonFiniteNumber }

  let normalized = StringBuilder()
  if negative {
    normalized.write_char('-')
  }
  normalized.write_view(token.exact_view(start=first, end=first + 1))
  if last > first {
    normalized.write_char('.')
    // Keep every significant digit so conversion can distinguish exact ties
    // from values just above them, even with a distant nonzero digit.
    if first < point && point < last {
      normalized.write_view(token.exact_view(start=first + 1, end=point))
      normalized.write_view(token.exact_view(start=point + 1, end=last + 1))
    } else {
      normalized.write_view(token.exact_view(start=first + 1, end=last + 1))
    }
  }
  normalized.write_char('e')
  normalized.write_string(exponent.to_string())
  @string.parse_double(normalized.to_string()) catch {
    _ => raise NonFiniteNumber
  }
}

///|
fn read_exponent(units : ArrayView[UInt16], end : Int32) -> Int32 {
  guard end < units.length() else { return 0 }
  let (start, sign) = match units[end + 1] {
    '-' => (end + 2, -1)
    '+' => (end + 2, 1)
    _ => (end + 1, 1)
  }
  // The byte limit bounds the decimal-point shift by MaxBytes. Beyond this
  // magnitude no significand can cancel the exponent into [-324, 308].
  let limit = MaxBytes + 325
  let magnitude = for i = start, magnitude = 0; i < units.length(); {
    let next = magnitude * 10 + units[i].to_int() - '0'.to_int()
    if next >= limit {
      break limit
    }
    continue i + 1, next
  } nobreak {
    magnitude
  }
  sign * magnitude
}
