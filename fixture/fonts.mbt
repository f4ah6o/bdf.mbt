// Adapted from shibukawa/bdf fixture at a5e4d7a6 (MIT).
// Embedded subset fonts: see testdata/fonts/LICENSE.txt.

///|
pub suberror FixtureError {
  InvalidMeasurement(String)
}

///|
pub struct Measurer {
  font : @sfnt.Font
}

///|
pub fn Measurer::new(data : Bytes) -> Measurer raise {
  { font: @sfnt.parse(data), }
}

///|
/// No kerning. Matches sfnt's rounded 26.6 ppem and per-glyph scaling.
pub fn Measurer::advance(
  self : Measurer,
  text : String,
  size : Float,
) -> Float raise FixtureError {
  if size.is_nan() ||
    size.is_inf() ||
    size >= 33554432.0F ||
    size <= -33554432.0F {
    raise InvalidMeasurement("fixture: size outside finite 26.6 range")
  }
  let ppem = (size.to_double() * 64.0).round().to_int64()
  let upem = self.font.metrics.units_per_em.to_int64()
  let mut total = 0L
  for ch in text {
    let glyph = self.font.glyph(ch.to_int()).unwrap_or(0)
    let x = self.font.advance_units(glyph).to_int64() * ppem
    let advance = (x + upem / 2) / upem
    if (advance > 0 && total > 9223372036854775807L - advance) ||
      (advance < 0 && total < -9223372036854775807L - 1L - advance) {
      raise InvalidMeasurement("fixture: advance overflow")
    }
    total += advance
  }
  Float::from_double(total.to_double() / 64.0)
}

///|
pub struct Fonts {
  regular : @core.Font
  bold : @core.Font
  regular_m : Measurer
  bold_m : Measurer
}

///|
pub fn load_fonts(writer : @core.DocumentWriter) -> Fonts raise {
  let regular = writer.add_part("font", regular_data)
  let bold = writer.add_part("font", bold_data)
  {
    regular: {
      hash: Some(regular),
      family: "sans-serif",
      weight: 400,
      style: 0,
    },
    bold: { hash: Some(bold), family: "sans-serif", weight: 700, style: 0, },
    regular_m: Measurer::new(regular_data),
    bold_m: Measurer::new(bold_data),
  }
}
